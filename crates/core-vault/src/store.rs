use std::path::Path;
use std::sync::Arc;

use base64::{engine::general_purpose::STANDARD as B64, Engine as _};
use chrono::Utc;
use core_crypto::{
    cipher::{build_record_aad, decrypt_aead, encrypt_aead, unwrap_dek, wrap_dek, NONCE_LEN},
    kdf::{derive_keys, generate_salt, KdfParams, SecretKey},
    keychain::{self, SecretStore},
};
use rusqlite::{params, Connection, OptionalExtension};
use serde::{de::DeserializeOwned, Serialize};
use uuid::Uuid;

use crate::{
    models::{
        CommandRecord, CredentialRecord, CredentialSummary, EncryptedItemEnvelope, EntityType,
        GroupRecord, HostRecord, KnownHostRecord, SyncApplyResult, VaultSnapshot, VaultStatus,
        CURRENT_SCHEMA_VERSION,
    },
    VaultError, VaultResult,
};

pub struct VaultStore {
    conn: Connection,
    dek: Option<SecretKey>,
    vault_key: Option<SecretKey>,
    kdf_params: KdfParams,
    secret_store: Arc<dyn SecretStore>,
}

impl VaultStore {
    pub fn open(path: &Path) -> VaultResult<Self> {
        Self::open_with_secret_store(path, keychain::default_secret_store())
    }

    pub fn open_with_secret_store(
        path: &Path,
        secret_store: Arc<dyn SecretStore>,
    ) -> VaultResult<Self> {
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent)?;
        }
        let conn = Connection::open(path)?;
        let store = Self {
            conn,
            dek: None,
            vault_key: None,
            kdf_params: KdfParams::default(),
            secret_store,
        };
        store.migrate()?;
        Ok(store)
    }

    pub fn open_in_memory() -> VaultResult<Self> {
        let conn = Connection::open_in_memory()?;
        let store = Self {
            conn,
            dek: None,
            vault_key: None,
            kdf_params: KdfParams::fast_for_tests(),
            secret_store: keychain::default_secret_store(),
        };
        store.migrate()?;
        Ok(store)
    }

    pub fn with_secret_store(mut self, secret_store: Arc<dyn SecretStore>) -> Self {
        self.secret_store = secret_store;
        self
    }

    pub fn with_kdf_params(mut self, params: KdfParams) -> Self {
        self.kdf_params = params;
        self
    }

    fn migrate(&self) -> VaultResult<()> {
        self.conn.execute_batch(
            "
            PRAGMA journal_mode = WAL;
            PRAGMA foreign_keys = ON;

            CREATE TABLE IF NOT EXISTS vault_meta (
                key TEXT PRIMARY KEY,
                value BLOB NOT NULL
            );

            CREATE TABLE IF NOT EXISTS vault_items (
                id TEXT PRIMARY KEY,
                entity_type TEXT NOT NULL,
                ciphertext BLOB NOT NULL,
                nonce BLOB NOT NULL,
                schema_version INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                deleted_at INTEGER,
                sync_revision INTEGER NOT NULL DEFAULT 0,
                dirty INTEGER NOT NULL DEFAULT 1
            );

            CREATE INDEX IF NOT EXISTS idx_vault_items_type
                ON vault_items(entity_type, deleted_at);
            CREATE INDEX IF NOT EXISTS idx_vault_items_dirty
                ON vault_items(dirty);
            ",
        )?;
        Ok(())
    }

    fn get_meta(&self, key: &str) -> VaultResult<Option<Vec<u8>>> {
        let val = self
            .conn
            .query_row(
                "SELECT value FROM vault_meta WHERE key = ?1",
                params![key],
                |row| row.get::<_, Vec<u8>>(0),
            )
            .optional()?;
        Ok(val)
    }

    fn set_meta(&self, key: &str, value: &[u8]) -> VaultResult<()> {
        self.conn.execute(
            "INSERT INTO vault_meta(key, value) VALUES (?1, ?2)
             ON CONFLICT(key) DO UPDATE SET value = excluded.value",
            params![key, value],
        )?;
        Ok(())
    }

    pub fn is_initialized(&self) -> VaultResult<bool> {
        Ok(self.get_meta("wrapped_dek")?.is_some())
    }

    pub fn is_unlocked(&self) -> bool {
        self.dek.is_some()
    }

    pub fn status(&self) -> VaultResult<VaultStatus> {
        let initialized = self.is_initialized()?;
        let vault_id = self
            .get_meta("vault_id")?
            .and_then(|b| String::from_utf8(b).ok());
        let keychain_enabled = self
            .get_meta("keychain_enabled")?
            .map(|b| b == b"1")
            .unwrap_or(false);

        Ok(VaultStatus {
            initialized,
            unlocked: self.dek.is_some(),
            keychain_enabled,
            vault_id,
        })
    }

    pub fn initialize_vault(
        &mut self,
        master_password: &str,
        enable_os_keychain: bool,
    ) -> VaultResult<VaultStatus> {
        if self.is_initialized()? {
            return Err(VaultError::AlreadyInitialized);
        }

        let salt = generate_salt();
        let derived = derive_keys(master_password, &salt, &self.kdf_params)?;
        let dek = SecretKey::generate();
        let wrapped_dek = wrap_dek(&derived.vault_key, &dek)?;
        let vault_id = Uuid::now_v7().to_string();

        self.set_meta("vault_id", vault_id.as_bytes())?;
        self.set_meta("kdf_salt", &salt)?;
        self.set_meta("kdf_params", &serde_json::to_vec(&self.kdf_params)?)?;
        self.set_meta("wrapped_dek", &wrapped_dek)?;
        self.set_meta("sync_cursor", b"0")?;

        if enable_os_keychain {
            keychain::store_vault_key_in_store(self.secret_store.as_ref(), &derived.vault_key)?;
            self.set_meta("keychain_enabled", b"1")?;
        } else {
            self.set_meta("keychain_enabled", b"0")?;
        }

        self.dek = Some(dek);
        self.vault_key = Some(derived.vault_key);
        self.status()
    }

    /// Clears all cached local vault items and metadata (used when switching accounts or deleting an account).
    pub fn reset_local_vault(&mut self) -> VaultResult<()> {
        self.dek = None;
        self.vault_key = None;
        self.conn.execute_batch(
            "
            DELETE FROM vault_items;
            DELETE FROM vault_meta;
            ",
        )?;
        Ok(())
    }

    /// Detaches an encrypted vault from a deleted account so it can work offline or join another relay.
    pub fn detach_sync_account(&self) -> VaultResult<()> {
        let tx = self.conn.unchecked_transaction()?;
        tx.execute("DELETE FROM vault_meta WHERE key IN ('account_id','account_email','server_url','sync_cursor')",[])?;
        tx.execute("UPDATE vault_items SET sync_revision=0,dirty=1", [])?;
        tx.commit()?;
        Ok(())
    }

    pub fn get_meta_string(&self, key: &str) -> VaultResult<Option<String>> {
        Ok(self
            .get_meta(key)?
            .and_then(|b| String::from_utf8(b).ok()))
    }

    pub fn set_meta_string(&self, key: &str, value: &str) -> VaultResult<()> {
        self.set_meta(key, value.as_bytes())
    }

    /// Reads encrypted settings specific to this installation.
    pub fn get_local_setting<T: DeserializeOwned>(&self, key: &str) -> VaultResult<Option<T>> {
        let dek = self.require_dek()?;
        let storage_key = format!("local_setting:{key}");
        let Some(data) = self.get_meta(&storage_key)? else {
            return Ok(None);
        };
        let (nonce, ciphertext) = data.split_at(data.len().min(NONCE_LEN));
        let plaintext = decrypt_aead(dek, nonce, ciphertext, storage_key.as_bytes())?;
        Ok(Some(serde_json::from_slice(&plaintext)?))
    }

    /// Stores encrypted settings outside the synced vault records.
    pub fn set_local_setting<T: Serialize>(&self, key: &str, value: &T) -> VaultResult<()> {
        let dek = self.require_dek()?;
        let storage_key = format!("local_setting:{key}");
        let blob = encrypt_aead(dek, &serde_json::to_vec(value)?, storage_key.as_bytes())?;
        let mut data = blob.nonce.to_vec();
        data.extend_from_slice(&blob.ciphertext);
        self.set_meta(&storage_key, &data)
    }

    /// Re-wraps the DEK with a newly derived vault key (e.g. after a server-confirmed password change).
    pub fn apply_rekeyed_envelope(
        &mut self,
        new_salt: &[u8],
        new_kdf_params: &KdfParams,
        new_wrapped_dek: &[u8],
        new_vault_key: &SecretKey,
    ) -> VaultResult<()> {
        let dek = unwrap_dek(new_vault_key, new_wrapped_dek)
            .map_err(|_| VaultError::InvalidPassword)?;
        self.set_meta("kdf_salt", new_salt)?;
        self.set_meta("kdf_params", &serde_json::to_vec(new_kdf_params)?)?;
        self.set_meta("wrapped_dek", new_wrapped_dek)?;
        if self
            .get_meta("keychain_enabled")?
            .map(|b| b == b"1")
            .unwrap_or(false)
        {
            let _ = keychain::store_vault_key_in_store(self.secret_store.as_ref(), new_vault_key);
        }
        self.dek = Some(dek);
        self.vault_key = Some(new_vault_key.clone());
        Ok(())
    }

    /// Initializes or replaces the local vault's cryptographic envelope using salt/params/DEK
    /// downloaded from an existing E2EE synced account on another platform (macOS/Windows).
    pub fn adopt_remote_vault_envelope(
        &mut self,
        salt: &[u8],
        kdf_params: &KdfParams,
        wrapped_dek: &[u8],
        master_password: &str,
        enable_os_keychain: bool,
    ) -> VaultResult<VaultStatus> {
        let derived = derive_keys(master_password, salt, kdf_params)?;
        let dek =
            unwrap_dek(&derived.vault_key, wrapped_dek).map_err(|_| VaultError::InvalidPassword)?;

        let tx = self.conn.unchecked_transaction()?;
        if let Some(previous) = self
            .dek
            .as_ref()
            .filter(|key| key.as_bytes() != dek.as_bytes())
        {
            // Re-encrypt offline records under the account key before publishing the new envelope.
            let mut records=tx.prepare("SELECT id,entity_type,schema_version,nonce,ciphertext FROM vault_items ORDER BY id")?;
            let mut rows = records.query([])?;
            while let Some(row) = rows.next()? {
                let id: String = row.get(0)?;
                let aad = build_record_aad(&id, &row.get::<_, String>(1)?, row.get(2)?);
                let plain = decrypt_aead(
                    previous,
                    &row.get::<_, Vec<u8>>(3)?,
                    &row.get::<_, Vec<u8>>(4)?,
                    &aad,
                )?;
                let blob = encrypt_aead(&dek, &plain, &aad)?;
                tx.execute("UPDATE vault_items SET nonce=?2,ciphertext=?3,sync_revision=0,dirty=1 WHERE id=?1",params![id,blob.nonce.as_slice(),blob.ciphertext])?;
            }
            let mut settings = tx.prepare(
                "SELECT key,value FROM vault_meta WHERE key GLOB 'local_setting:*' ORDER BY key",
            )?;
            let mut rows = settings.query([])?;
            while let Some(row) = rows.next()? {
                let key: String = row.get(0)?;
                let data: Vec<u8> = row.get(1)?;
                let (nonce, ciphertext) = data.split_at(data.len().min(NONCE_LEN));
                let plain = decrypt_aead(previous, nonce, ciphertext, key.as_bytes())?;
                let blob = encrypt_aead(&dek, &plain, key.as_bytes())?;
                self.set_meta(&key, &[blob.nonce.as_slice(), &blob.ciphertext].concat())?;
            }
        }
        if self.get_meta("vault_id")?.is_none() {
            let vault_id = Uuid::now_v7().to_string();
            self.set_meta("vault_id", vault_id.as_bytes())?;
        }
        self.set_meta("kdf_salt", salt)?;
        self.set_meta("kdf_params", &serde_json::to_vec(kdf_params)?)?;
        self.set_meta("wrapped_dek", wrapped_dek)?;
        self.set_meta("sync_cursor", b"0")?;

        self.set_meta(
            "keychain_enabled",
            if enable_os_keychain { b"1" } else { b"0" },
        )?;
        if enable_os_keychain {
            keychain::store_vault_key_in_store(self.secret_store.as_ref(), &derived.vault_key)?;
        }
        tx.commit()?;

        self.dek = Some(dek);
        self.vault_key = Some(derived.vault_key);
        self.status()
    }

    pub fn get_crypto_envelope(&self) -> VaultResult<(Vec<u8>, KdfParams, Vec<u8>)> {
        let salt = self.get_meta("kdf_salt")?.ok_or(VaultError::NotInitialized)?;
        let params_bytes = self
            .get_meta("kdf_params")?
            .ok_or(VaultError::NotInitialized)?;
        let params: KdfParams = serde_json::from_slice(&params_bytes)?;
        let wrapped_dek = self
            .get_meta("wrapped_dek")?
            .ok_or(VaultError::NotInitialized)?;
        Ok((salt, params, wrapped_dek))
    }

    pub fn unlock_with_password(
        &mut self,
        master_password: &str,
        store_in_keychain: Option<bool>,
    ) -> VaultResult<VaultStatus> {
        let (salt, params, wrapped_dek) = self.get_crypto_envelope()?;
        let derived = derive_keys(master_password, &salt, &params)?;
        let dek = unwrap_dek(&derived.vault_key, &wrapped_dek)
            .map_err(|_| VaultError::InvalidPassword)?;

        if let Some(enable) = store_in_keychain {
            if enable {
                keychain::store_vault_key_in_store(self.secret_store.as_ref(), &derived.vault_key)?;
                self.set_meta("keychain_enabled", b"1")?;
            } else {
                keychain::clear_vault_key_from_store(self.secret_store.as_ref())?;
                self.set_meta("keychain_enabled", b"0")?;
            }
        }

        self.dek = Some(dek);
        self.vault_key = Some(derived.vault_key);
        self.status()
    }

    /// Unlocks the vault directly with a hardware-protected `SecretKey` (used for mobile biometric unlock).
    pub fn unlock_with_vault_key(&mut self, vault_key: SecretKey) -> VaultResult<VaultStatus> {
        let wrapped_dek = self
            .get_meta("wrapped_dek")?
            .ok_or(VaultError::NotInitialized)?;
        let dek = unwrap_dek(&vault_key, &wrapped_dek).map_err(|_| VaultError::InvalidPassword)?;
        self.dek = Some(dek);
        self.vault_key = Some(vault_key);
        self.status()
    }

    /// Exports the currently unlocked vault key so mobile can seal it inside `flutter_secure_storage`.
    pub fn export_unlocked_vault_key(&self) -> Option<SecretKey> {
        self.vault_key.clone()
    }

    pub fn try_unlock_from_os_keychain(&mut self) -> VaultResult<bool> {
        if !self.is_initialized()? {
            return Ok(false);
        }
        let enabled = self
            .get_meta("keychain_enabled")?
            .map(|b| b == b"1")
            .unwrap_or(false);
        if !enabled {
            return Ok(false);
        }
        let Some(vault_key) = keychain::load_vault_key_from_store(self.secret_store.as_ref())? else {
            return Ok(false);
        };
        let wrapped_dek = self
            .get_meta("wrapped_dek")?
            .ok_or(VaultError::NotInitialized)?;
        match unwrap_dek(&vault_key, &wrapped_dek) {
            Ok(dek) => {
                self.dek = Some(dek);
                self.vault_key = Some(vault_key);
                Ok(true)
            }
            Err(_) => Ok(false),
        }
    }

    /// Enables or disables storing the unlocked vault key in the OS Keychain from Settings.
    pub fn set_keychain_unlock_enabled(&self, enabled: bool) -> VaultResult<VaultStatus> {
        if enabled {
            let vk = self.vault_key.as_ref().ok_or(VaultError::Locked)?;
            keychain::store_vault_key_in_store(self.secret_store.as_ref(), vk)?;
            self.set_meta("keychain_enabled", b"1")?;
        } else {
            keychain::clear_vault_key_from_store(self.secret_store.as_ref())?;
            self.set_meta("keychain_enabled", b"0")?;
        }
        self.status()
    }

    pub fn lock(&mut self) {
        self.dek = None;
        self.vault_key = None;
    }

    pub fn change_master_password(
        &mut self,
        current_password: &str,
        new_password: &str,
    ) -> VaultResult<()> {
        let (salt, params, wrapped_dek) = self.get_crypto_envelope()?;
        let old_derived = derive_keys(current_password, &salt, &params)?;
        let dek = unwrap_dek(&old_derived.vault_key, &wrapped_dek)
            .map_err(|_| VaultError::InvalidPassword)?;

        let new_salt = generate_salt();
        let new_derived = derive_keys(new_password, &new_salt, &self.kdf_params)?;
        let new_wrapped_dek = wrap_dek(&new_derived.vault_key, &dek)?;

        self.set_meta("kdf_salt", &new_salt)?;
        self.set_meta("kdf_params", &serde_json::to_vec(&self.kdf_params)?)?;
        self.set_meta("wrapped_dek", &new_wrapped_dek)?;

        if self
            .get_meta("keychain_enabled")?
            .map(|b| b == b"1")
            .unwrap_or(false)
        {
            keychain::store_vault_key_in_store(self.secret_store.as_ref(), &new_derived.vault_key)?;
        }

        self.dek = Some(dek);
        self.vault_key = Some(new_derived.vault_key);
        Ok(())
    }

    fn require_dek(&self) -> VaultResult<&SecretKey> {
        self.dek.as_ref().ok_or(VaultError::Locked)
    }

    fn put_item<T: Serialize>(
        &self,
        id: &str,
        entity_type: EntityType,
        item: &T,
        updated_at: i64,
    ) -> VaultResult<()> {
        let dek = self.require_dek()?;
        let plaintext = serde_json::to_vec(item)?;
        let aad = build_record_aad(id, entity_type.as_str(), CURRENT_SCHEMA_VERSION);
        let blob = encrypt_aead(dek, &plaintext, &aad)?;

        self.conn.execute(
            "INSERT INTO vault_items
                (id, entity_type, ciphertext, nonce, schema_version, updated_at, deleted_at, sync_revision, dirty)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, NULL, 0, 1)
             ON CONFLICT(id) DO UPDATE SET
                ciphertext = excluded.ciphertext,
                nonce = excluded.nonce,
                schema_version = excluded.schema_version,
                updated_at = excluded.updated_at,
                deleted_at = NULL,
                dirty = 1",
            params![
                id,
                entity_type.as_str(),
                blob.ciphertext,
                blob.nonce.as_slice(),
                CURRENT_SCHEMA_VERSION,
                updated_at
            ],
        )?;
        Ok(())
    }

    fn list_items<T: DeserializeOwned>(&self, entity_type: EntityType) -> VaultResult<Vec<T>> {
        let dek = self.require_dek()?;
        let mut stmt = self.conn.prepare(
            "SELECT id, ciphertext, nonce, schema_version
             FROM vault_items
             WHERE entity_type = ?1 AND deleted_at IS NULL
             ORDER BY updated_at DESC",
        )?;

        let rows = stmt.query_map(params![entity_type.as_str()], |row| {
            Ok((
                row.get::<_, String>(0)?,
                row.get::<_, Vec<u8>>(1)?,
                row.get::<_, Vec<u8>>(2)?,
                row.get::<_, u32>(3)?,
            ))
        })?;

        let mut out = Vec::new();
        for row in rows {
            let (id, ciphertext, nonce, schema_version) = row?;
            let aad = build_record_aad(&id, entity_type.as_str(), schema_version);
            let Ok(plain) = decrypt_aead(dek, &nonce, &ciphertext, &aad) else {
                // Skip undecryptable rows (e.g. from a mismatched DEK) so valid records stay visible.
                continue;
            };
            if let Ok(parsed) = serde_json::from_slice::<T>(&plain) {
                out.push(parsed);
            }
        }
        Ok(out)
    }

    fn get_item<T: DeserializeOwned>(&self, id: &str, entity_type: EntityType) -> VaultResult<T> {
        let dek = self.require_dek()?;
        let row = self
            .conn
            .query_row(
                "SELECT ciphertext, nonce, schema_version
                 FROM vault_items
                 WHERE id = ?1 AND entity_type = ?2 AND deleted_at IS NULL",
                params![id, entity_type.as_str()],
                |row| {
                    Ok((
                        row.get::<_, Vec<u8>>(0)?,
                        row.get::<_, Vec<u8>>(1)?,
                        row.get::<_, u32>(2)?,
                    ))
                },
            )
            .optional()?
            .ok_or_else(|| VaultError::NotFound(id.to_string()))?;

        let (ciphertext, nonce, schema_version) = row;
        let aad = build_record_aad(id, entity_type.as_str(), schema_version);
        let plain = decrypt_aead(dek, &nonce, &ciphertext, &aad)?;
        Ok(serde_json::from_slice(&plain)?)
    }

    pub fn soft_delete_item(&self, id: &str) -> VaultResult<()> {
        let _ = self.require_dek()?;
        let now = Utc::now().timestamp_millis();
        let changed = self.conn.execute(
            "UPDATE vault_items
             SET deleted_at = ?2, updated_at = ?2, dirty = 1
             WHERE id = ?1 AND deleted_at IS NULL",
            params![id, now],
        )?;
        if changed == 0 {
            return Err(VaultError::NotFound(id.to_string()));
        }
        Ok(())
    }

    // --- Hosts ---
    pub fn upsert_host(&self, mut host: HostRecord) -> VaultResult<HostRecord> {
        if host.id.is_empty() {
            host.id = Uuid::now_v7().to_string();
        }
        host.updated_at = Utc::now().timestamp_millis();
        self.put_item(&host.id, EntityType::Host, &host, host.updated_at)?;
        Ok(host)
    }

    pub fn list_hosts(&self) -> VaultResult<Vec<HostRecord>> {
        self.list_items(EntityType::Host)
    }

    pub fn get_host(&self, id: &str) -> VaultResult<HostRecord> {
        self.get_item(id, EntityType::Host)
    }

    pub fn mark_host_connected(&self, id: &str) -> VaultResult<()> {
        let mut host = self.get_host(id)?;
        host.last_connected_at = Some(Utc::now().timestamp_millis());
        self.upsert_host(host)?;
        Ok(())
    }

    // --- Groups ---
    pub fn upsert_group(&self, mut group: GroupRecord) -> VaultResult<GroupRecord> {
        if group.id.is_empty() {
            group.id = Uuid::now_v7().to_string();
        }
        group.updated_at = Utc::now().timestamp_millis();
        self.put_item(&group.id, EntityType::Group, &group, group.updated_at)?;
        Ok(group)
    }

    pub fn list_groups(&self) -> VaultResult<Vec<GroupRecord>> {
        self.list_items(EntityType::Group)
    }

    // --- Credentials ---
    pub fn upsert_credential(&self, mut cred: CredentialRecord) -> VaultResult<CredentialSummary> {
        if cred.id.is_empty() {
            cred.id = Uuid::now_v7().to_string();
        }
        cred.updated_at = Utc::now().timestamp_millis();
        self.put_item(&cred.id, EntityType::Credential, &cred, cred.updated_at)?;
        Ok(CredentialSummary::from(&cred))
    }

    pub fn list_credentials_summary(&self) -> VaultResult<Vec<CredentialSummary>> {
        let all: Vec<CredentialRecord> = self.list_items(EntityType::Credential)?;
        Ok(all.iter().map(CredentialSummary::from).collect())
    }

    pub fn list_credentials_full(&self) -> VaultResult<Vec<CredentialRecord>> {
        self.list_items(EntityType::Credential)
    }

    pub fn get_credential(&self, id: &str) -> VaultResult<CredentialRecord> {
        self.get_item(id, EntityType::Credential)
    }

    // --- Known Hosts ---
    pub fn upsert_known_host(&self, mut kh: KnownHostRecord) -> VaultResult<KnownHostRecord> {
        if kh.id.is_empty() {
            kh.id = Uuid::now_v7().to_string();
        }
        if kh.trusted_at == 0 {
            kh.trusted_at = Utc::now().timestamp_millis();
        }
        self.put_item(&kh.id, EntityType::KnownHost, &kh, kh.trusted_at)?;
        Ok(kh)
    }

    pub fn list_known_hosts(&self) -> VaultResult<Vec<KnownHostRecord>> {
        self.list_items(EntityType::KnownHost)
    }

    pub fn find_known_host(
        &self,
        hostname: &str,
        port: u16,
    ) -> VaultResult<Option<KnownHostRecord>> {
        let all = self.list_known_hosts()?;
        Ok(all
            .into_iter()
            .find(|k| k.hostname.eq_ignore_ascii_case(hostname) && k.port == port))
    }

    // --- Stored Commands & Snippets ---
    pub fn upsert_command(&self, mut cmd: CommandRecord) -> VaultResult<CommandRecord> {
        let now = Utc::now().timestamp_millis();
        if cmd.id.is_empty() {
            cmd.id = Uuid::now_v7().to_string();
        }
        if cmd.last_used_at == 0 {
            cmd.last_used_at = now;
        }
        cmd.updated_at = now;
        self.put_item(&cmd.id, EntityType::Snippet, &cmd, cmd.updated_at)?;
        Ok(cmd)
    }

    pub fn rename_snippet_group(&self, from: Option<&str>, to: Option<&str>) -> VaultResult<()> {
        let tx = self.conn.unchecked_transaction()?;
        for mut command in self.list_commands()? {
            if command.group.as_deref() == from && (command.pinned || from.is_some()) {
                command.group = to.map(str::to_owned);
                self.upsert_command(command)?;
            }
        }
        tx.commit()?;
        Ok(())
    }

    pub fn vacuum_and_reindex(&self) -> VaultResult<()> {
        self.require_dek()?;
        self.conn.execute_batch("REINDEX; VACUUM;")?;
        Ok(())
    }

    pub fn list_commands(&self) -> VaultResult<Vec<CommandRecord>> {
        self.list_items(EntityType::Snippet)
    }

    /// Records a command executed in a terminal, deduplicating against existing entries
    /// by exact command text (and host scope) and incrementing its frecency counter.
    pub fn record_command_usage(
        &self,
        command: &str,
        host_id: Option<String>,
    ) -> VaultResult<CommandRecord> {
        let trimmed = command.trim();
        let existing = self.list_commands()?;
        let now = Utc::now().timestamp_millis();

        if let Some(mut found) = existing
            .into_iter()
            .find(|c| c.command == trimmed && (c.host_id == host_id || c.host_id.is_none()))
        {
            found.use_count = found.use_count.saturating_add(1);
            found.last_used_at = now;
            found.updated_at = now;
            self.put_item(&found.id, EntityType::Snippet, &found, found.updated_at)?;
            return Ok(found);
        }

        self.upsert_command(CommandRecord {
            group: None,
            id: String::new(),
            command: trimmed.to_string(),
            label: None,
            host_id,
            pinned: false,
            use_count: 1,
            last_used_at: now,
            updated_at: now,
        })
    }

    // --- SSH Port Forwards (-L / -R / -D SOCKS5) ---
    pub fn upsert_port_forward(&self, mut pf: crate::models::PortForwardRecord) -> VaultResult<crate::models::PortForwardRecord> {
        if pf.id.is_empty() {
            pf.id = Uuid::now_v7().to_string();
        }
        pf.updated_at = Utc::now().timestamp_millis();
        self.put_item(&pf.id, EntityType::PortForward, &pf, pf.updated_at)?;
        Ok(pf)
    }

    pub fn list_port_forwards(&self) -> VaultResult<Vec<crate::models::PortForwardRecord>> {
        self.list_items(EntityType::PortForward)
    }

    pub fn get_port_forward(&self, id: &str) -> VaultResult<crate::models::PortForwardRecord> {
        self.get_item(id, EntityType::PortForward)
    }

    pub fn snapshot(&self) -> VaultResult<VaultSnapshot> {
        Ok(VaultSnapshot {
            hosts: self.list_hosts()?,
            groups: self.list_groups()?,
            credentials: self.list_credentials_summary()?,
            known_hosts: self.list_known_hosts()?,
            commands: self.list_commands()?,
            port_forwards: self.list_port_forwards()?,
        })
    }

    // --- Sync primitives (zero-knowledge encrypted envelopes) ---
    pub fn get_sync_cursor(&self) -> VaultResult<i64> {
        let raw = self.get_meta("sync_cursor")?;
        Ok(raw
            .and_then(|b| String::from_utf8(b).ok())
            .and_then(|s| s.parse::<i64>().ok())
            .unwrap_or(0))
    }

    pub fn set_sync_cursor(&self, cursor: i64) -> VaultResult<()> {
        self.set_meta("sync_cursor", cursor.to_string().as_bytes())
    }

    pub fn list_dirty_envelopes(&self) -> VaultResult<Vec<EncryptedItemEnvelope>> {
        let mut stmt = self.conn.prepare(
            "SELECT id, entity_type, ciphertext, nonce, schema_version, updated_at, deleted_at, sync_revision
             FROM vault_items
             WHERE dirty = 1",
        )?;

        let rows = stmt.query_map([], |row| {
            let ct: Vec<u8> = row.get(2)?;
            let nonce: Vec<u8> = row.get(3)?;
            Ok(EncryptedItemEnvelope {
                id: row.get(0)?,
                entity_type: row.get(1)?,
                ciphertext_b64: B64.encode(ct),
                nonce_b64: B64.encode(nonce),
                schema_version: row.get(4)?,
                updated_at: row.get(5)?,
                deleted_at: row.get(6)?,
                sync_revision: row.get(7)?,
            })
        })?;

        let mut out = Vec::new();
        for r in rows {
            out.push(r?);
        }
        Ok(out)
    }

    pub fn acknowledge_push(
        &self,
        sent: &[EncryptedItemEnvelope],
        acks: &[(String, i64)],
    ) -> VaultResult<()> {
        let envelopes: std::collections::HashMap<_, _> =
            sent.iter().map(|e| (e.id.as_str(), e)).collect();
        for (id, rev) in acks {
            if let Some(e) = envelopes.get(id.as_str()) {
                let nonce = B64
                    .decode(&e.nonce_b64)
                    .map_err(|e| VaultError::InvalidBackup(e.to_string()))?;
                self.conn.execute("UPDATE vault_items SET sync_revision=MAX(sync_revision,?2),
                    dirty=CASE WHEN nonce=?3 AND updated_at=?4 AND deleted_at IS ?5 THEN 0 ELSE dirty END WHERE id=?1",
                    params![id,rev,nonce,e.updated_at,e.deleted_at])?;
            }
        }
        Ok(())
    }

    pub fn mark_envelopes_synced(&self, items: &[(String, i64)]) -> VaultResult<()> {
        for (id, rev) in items {
            self.conn.execute(
                "UPDATE vault_items SET dirty = 0, sync_revision = ?2 WHERE id = ?1",
                params![id, rev],
            )?;
        }
        Ok(())
    }

    /// Reports changed field names without including password, key or other field values.
    pub fn changed_fields(
        &self,
        local: &EncryptedItemEnvelope,
        remote: &EncryptedItemEnvelope,
    ) -> VaultResult<Vec<String>> {
        let decode =
            |e: &EncryptedItemEnvelope| -> VaultResult<serde_json::Map<String, serde_json::Value>> {
                let bytes = |s: &str| {
                    B64.decode(s)
                        .map_err(|e| VaultError::InvalidBackup(e.to_string()))
                };
                let plain = decrypt_aead(
                    self.require_dek()?,
                    &bytes(&e.nonce_b64)?,
                    &bytes(&e.ciphertext_b64)?,
                    &build_record_aad(&e.id, &e.entity_type, e.schema_version),
                )?;
                Ok(serde_json::from_slice(&plain)?)
            };
        let left = decode(local)?;
        let right = decode(remote)?;
        let mut fields: std::collections::BTreeSet<_> = left
            .keys()
            .chain(right.keys())
            .filter(|k| k.as_str() != "updated_at" && left.get(*k) != right.get(*k))
            .cloned()
            .collect();
        if local.deleted_at != remote.deleted_at {
            fields.insert("deletion".into());
        }
        Ok(fields.into_iter().collect())
    }

    /// Applies encrypted envelopes pulled from the sync server.
    /// If a local item is also dirty and has a newer/divergent edit, records a conflict id
    /// while resolving deterministically by `updated_at` (last-write-wins).
    pub fn apply_remote_envelopes(
        &self,
        envelopes: &[EncryptedItemEnvelope],
    ) -> VaultResult<SyncApplyResult> {
        self.apply_remote_with(envelopes,|_,local,remote|local>remote)
    }

    /// Selects the winning version only when both sides have edited the same record.
    pub fn apply_remote_with(
        &self,
        envelopes: &[EncryptedItemEnvelope],
        keep_local: impl Fn(&str, i64, i64) -> bool,
    ) -> VaultResult<SyncApplyResult> {
        let mut applied = 0usize;
        let mut conflicts = Vec::new();

        for env in envelopes {
            let ciphertext = B64
                .decode(&env.ciphertext_b64)
                .map_err(|e| VaultError::InvalidBackup(e.to_string()))?;
            let nonce = B64
                .decode(&env.nonce_b64)
                .map_err(|e| VaultError::InvalidBackup(e.to_string()))?;

            let existing = self
                .conn
                .query_row(
                    "SELECT updated_at, dirty, sync_revision FROM vault_items WHERE id = ?1",
                    params![&env.id],
                    |row| {
                        Ok((
                            row.get::<_, i64>(0)?,
                            row.get::<_, i64>(1)?,
                            row.get::<_, i64>(2)?,
                        ))
                    },
                )
                .optional()?;

            if let Some((local_updated, local_dirty, local_rev)) = existing {
                if local_rev >= env.sync_revision && env.sync_revision > 0 {
                    continue;
                }
                if local_dirty == 1 {
                    conflicts.push(env.id.clone());
                    if keep_local(&env.id, local_updated, env.updated_at) {
                        // Local edit wins; keep dirty = 1 so it pushes on next cycle with updated revision
                        self.conn.execute(
                            "UPDATE vault_items SET sync_revision = ?2 WHERE id = ?1",
                            params![&env.id, env.sync_revision],
                        )?;
                        continue;
                    }
                }
            }

            self.conn.execute(
                "INSERT INTO vault_items
                    (id, entity_type, ciphertext, nonce, schema_version, updated_at, deleted_at, sync_revision, dirty)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, 0)
                 ON CONFLICT(id) DO UPDATE SET
                    entity_type = excluded.entity_type,
                    ciphertext = excluded.ciphertext,
                    nonce = excluded.nonce,
                    schema_version = excluded.schema_version,
                    updated_at = excluded.updated_at,
                    deleted_at = excluded.deleted_at,
                    sync_revision = excluded.sync_revision,
                    dirty = 0",
                params![
                    &env.id,
                    &env.entity_type,
                    ciphertext,
                    nonce,
                    env.schema_version,
                    env.updated_at,
                    env.deleted_at,
                    env.sync_revision,
                ],
            )?;
            applied += 1;
        }

        Ok(SyncApplyResult { applied, conflicts })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::CredentialKind;

    #[test]
    fn local_settings_are_encrypted_and_stay_out_of_sync() {
        let mut store = VaultStore::open_in_memory().unwrap();
        let password = Uuid::new_v4().to_string();
        store.initialize_vault(&password, false).unwrap();

        let key = "sftp_bookmarks:host";
        let paths = ["/local/project", "/remote/project"];
        assert_eq!(store.get_local_setting::<Vec<String>>(key).unwrap(), None);
        store.set_local_setting(key, &paths).unwrap();
        let raw = store
            .get_meta("local_setting:sftp_bookmarks:host")
            .unwrap()
            .unwrap();
        assert!(!raw
            .windows(paths[1].len())
            .any(|part| part == paths[1].as_bytes()));
        assert!(store.list_dirty_envelopes().unwrap().is_empty());

        store.lock();
        assert!(matches!(
            store.get_local_setting::<Vec<String>>(key),
            Err(VaultError::Locked)
        ));
        store.unlock_with_password(&password, None).unwrap();
        assert_eq!(store.get_local_setting::<Vec<String>>(key).unwrap().unwrap(), paths);
    }

    #[test]
    fn legacy_snippets_can_be_grouped_and_compacted_without_changing_sync_state() {
        let mut vault = VaultStore::open_in_memory().unwrap();
        vault.initialize_vault("test passphrase", false).unwrap();
        for (id, pinned) in [("one", true), ("two", true), ("history", false)] {
            let legacy = serde_json::json!({
                "id": id, "command": id, "pinned": pinned,
                "use_count": 1, "last_used_at": 1, "updated_at": 1
            });
            vault.upsert_command(serde_json::from_value(legacy).unwrap()).unwrap();
        }
        vault.rename_snippet_group(None, Some("Maintenance")).unwrap();
        vault.rename_snippet_group(Some("Maintenance"), Some("Ops")).unwrap();
        let before = vault.list_commands().unwrap();
        for command in &before {
            assert_eq!(command.group.as_deref(), command.pinned.then_some("Ops"));
        }
        let envelopes = serde_json::to_value(vault.list_dirty_envelopes().unwrap()).unwrap();
        vault.vacuum_and_reindex().unwrap();
        assert_eq!(before, vault.list_commands().unwrap());
        assert_eq!(envelopes, serde_json::to_value(vault.list_dirty_envelopes().unwrap()).unwrap());
        vault.rename_snippet_group(Some("Ops"), None).unwrap();
        assert!(vault.list_commands().unwrap().iter().all(|c| c.group.is_none()));
    }

    #[test]
    fn joining_sync_preserves_offline_tunnels_and_local_audit() {
        let mut offline = VaultStore::open_in_memory().unwrap();
        let mut remote = VaultStore::open_in_memory().unwrap();
        let password = Uuid::new_v4().to_string();
        offline.initialize_vault(&password, false).unwrap();
        remote.initialize_vault(&password, false).unwrap();
        let tunnel=offline.upsert_port_forward(serde_json::from_value(serde_json::json!({
            "id":"route","label":"Local service","host_id":"host","kind":"local",
            "bind_address":"127.0.0.1","bind_port":1234,"target_host":"localhost","target_port":2222,"updated_at":0
        })).unwrap()).unwrap();
        offline
            .set_local_setting("ssh_audit", &["Connected"])
            .unwrap();
        let (salt, params, wrapped) = remote.get_crypto_envelope().unwrap();
        offline
            .adopt_remote_vault_envelope(&salt, &params, &wrapped, &password, false)
            .unwrap();
        offline.lock();
        offline.unlock_with_password(&password, None).unwrap();
        assert_eq!(offline.get_port_forward("route").unwrap(), tunnel);
        assert_eq!(
            offline
                .get_local_setting::<Vec<String>>("ssh_audit")
                .unwrap()
                .unwrap(),
            ["Connected"]
        );
        assert_eq!(offline.list_dirty_envelopes().unwrap().len(), 1);
    }

    #[test]
    fn push_ack_preserves_edits_made_during_the_request() {
        let mut store = VaultStore::open_in_memory().unwrap();
        store
            .initialize_vault(&Uuid::new_v4().to_string(), false)
            .unwrap();
        let mut group = store
            .upsert_group(GroupRecord {
                id: "group".into(),
                name: "First".into(),
                parent_id: None,
                color: None,
                default_username: None,
                default_credential_id: None,
                defaults: Default::default(),
                updated_at: 0,
            })
            .unwrap();
        let sent = store.list_dirty_envelopes().unwrap();
        group.name = "New edit".into();
        store.upsert_group(group).unwrap();
        store
            .acknowledge_push(&sent, &[("group".into(), 5)])
            .unwrap();
        let pending = store.list_dirty_envelopes().unwrap();
        assert_eq!(pending.len(), 1);
        assert_eq!(pending[0].sync_revision, 5);
        let mut echoed = sent[0].clone();
        echoed.sync_revision = 5;
        assert_eq!(store.apply_remote_envelopes(&[echoed]).unwrap().applied, 0);
        assert_eq!(store.list_groups().unwrap()[0].name, "New edit");
        store
            .acknowledge_push(&pending, &[("group".into(), 6)])
            .unwrap();
        assert!(store.list_dirty_envelopes().unwrap().is_empty());
    }

    #[test]
    fn vault_lifecycle_crud_and_rekey() {
        let mut store = VaultStore::open_in_memory().expect("open");
        assert!(!store.is_initialized().unwrap());

        let initial_pw = Uuid::new_v4().to_string();
        let rotated_pw = Uuid::new_v4().to_string();
        let wrong_pw = Uuid::new_v4().to_string();
        let cred_pw = Uuid::new_v4().to_string();

        store.initialize_vault(&initial_pw, false).expect("init");
        assert!(store.is_unlocked());

        let host = store
            .upsert_host(HostRecord {
                id: String::new(),
                label: "Prod API".into(),
                hostname: "10.0.0.5".into(),
                port: 22,
                username: "deploy".into(),
                group_id: None,
                tags: vec!["prod".into()],
                credential_id: None,
                jump_host_id: None,
                terminal_theme: Some("obsidian".into()),
                inherit_keepalive: false,
                log_highlights: Vec::new(),
                keepalive_secs: 30,
                startup_command: None,
                notes: None,
                auth_mode: Default::default(),
                forward_agent: true,
                proxy_url: Some("socks5://127.0.0.1:1080".into()),
                favorite: true,
                last_connected_at: None,
                updated_at: 0,
            })
            .expect("upsert host");

        store.mark_host_connected(&host.id).expect("mark connected");
        let refreshed = store.get_host(&host.id).expect("get host");
        assert!(refreshed.last_connected_at.is_some());
        assert!(refreshed.forward_agent);
        assert!(refreshed.favorite);

        let _cred = store
            .upsert_credential(CredentialRecord {
                id: String::new(),
                label: "Deploy Key".into(),
                kind: CredentialKind::Password,
                username: Some("deploy".into()),
                password: Some(cred_pw),
                private_key_pem: None,
                passphrase: None,
                certificate_openssh: None,
                public_key_openssh: None,
                fingerprint_sha256: None,
                updated_at: 0,
            })
            .expect("upsert cred");

        store.lock();
        assert!(store.list_hosts().is_err());
        assert!(store.unlock_with_password(&wrong_pw, None).is_err());

        store
            .unlock_with_password(&initial_pw, None)
            .expect("unlock");
        assert_eq!(store.list_hosts().unwrap().len(), 1);

        // Re-key master password
        store
            .change_master_password(&initial_pw, &rotated_pw)
            .expect("rekey");
        store.lock();
        assert!(store.unlock_with_password(&initial_pw, None).is_err());
        store
            .unlock_with_password(&rotated_pw, None)
            .expect("unlock new");
        assert_eq!(store.get_host(&host.id).unwrap().hostname, "10.0.0.5");

        store.soft_delete_item(&host.id).expect("delete");
        assert!(store.list_hosts().unwrap().is_empty());
        assert!(!store.list_dirty_envelopes().unwrap().is_empty());

        // Port forwards CRUD & snapshot inclusion
        let pf = store
            .upsert_port_forward(crate::models::PortForwardRecord {
                id: String::new(),
                label: "Postgres DB".into(),
                host_id: host.id.clone(),
                kind: crate::models::PortForwardKind::Local,
                bind_address: "127.0.0.1".into(),
                bind_port: 15432,
                target_host: Some("127.0.0.1".into()),
                target_port: Some(5432),
                auto_start: false,
                updated_at: 0,
            })
            .expect("upsert port forward");
        assert_eq!(store.list_port_forwards().unwrap().len(), 1);
        assert_eq!(store.get_port_forward(&pf.id).unwrap().bind_port, 15432);
        assert_eq!(store.snapshot().unwrap().port_forwards.len(), 1);
    }

    #[test]
    fn mobile_vault_key_export_unlock_and_injected_secret_store() {
        let pw = Uuid::new_v4().to_string();
        let secret_store = Arc::new(keychain::MemorySecretStore::new());
        let mut store = VaultStore::open_in_memory()
            .unwrap()
            .with_secret_store(secret_store.clone());

        store.initialize_vault(&pw, true).unwrap();
        let exported = store
            .export_unlocked_vault_key()
            .expect("unlocked vault key");

        store.lock();
        assert!(store.export_unlocked_vault_key().is_none());
        assert!(store.try_unlock_from_os_keychain().unwrap());
        assert!(store.is_unlocked());

        store.lock();
        let status = store.unlock_with_vault_key(exported).unwrap();
        assert!(status.unlocked);

        store.lock();
        let wrong_key = SecretKey::generate();
        assert!(matches!(
            store.unlock_with_vault_key(wrong_key),
            Err(VaultError::InvalidPassword)
        ));
    }
}
