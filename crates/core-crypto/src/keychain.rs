use std::collections::HashMap;
use std::sync::{Arc, Mutex};

use base64::{engine::general_purpose::STANDARD as B64, Engine as _};

use crate::{kdf::SecretKey, CryptoError, CryptoResult};

pub const SERVICE_NAME: &str = "app.sterm.ssh";
pub const VAULT_KEY_USER: &str = "local-vault-key";
pub const SYNC_TOKEN_USER: &str = "sync-refresh-token";

/// Platform-agnostic secret storage contract so desktop uses OS keyrings and mobile injects Keychain/Keystore.
pub trait SecretStore: Send + Sync {
    fn get_secret(&self, key: &str) -> CryptoResult<Option<String>>;
    fn set_secret(&self, key: &str, value: &str) -> CryptoResult<()>;
    fn delete_secret(&self, key: &str) -> CryptoResult<()>;
}

/// No-op secret store for targets where secret persistence happens across FFI in platform secure storage.
#[derive(Debug, Default, Clone, Copy)]
pub struct NoopSecretStore;

impl SecretStore for NoopSecretStore {
    fn get_secret(&self, _key: &str) -> CryptoResult<Option<String>> {
        Ok(None)
    }

    fn set_secret(&self, _key: &str, _value: &str) -> CryptoResult<()> {
        Ok(())
    }

    fn delete_secret(&self, _key: &str) -> CryptoResult<()> {
        Ok(())
    }
}

/// Ephemeral in-memory secret store for deterministic unit tests without touching host keychains.
#[derive(Debug, Default)]
pub struct MemorySecretStore {
    entries: Mutex<HashMap<String, String>>,
}

impl MemorySecretStore {
    pub fn new() -> Self {
        Self::default()
    }
}

impl SecretStore for MemorySecretStore {
    fn get_secret(&self, key: &str) -> CryptoResult<Option<String>> {
        let guard = self
            .entries
            .lock()
            .map_err(|_| CryptoError::Keychain("secret store mutex poisoned".into()))?;
        Ok(guard.get(key).cloned())
    }

    fn set_secret(&self, key: &str, value: &str) -> CryptoResult<()> {
        let mut guard = self
            .entries
            .lock()
            .map_err(|_| CryptoError::Keychain("secret store mutex poisoned".into()))?;
        guard.insert(key.to_string(), value.to_string());
        Ok(())
    }

    fn delete_secret(&self, key: &str) -> CryptoResult<()> {
        let mut guard = self
            .entries
            .lock()
            .map_err(|_| CryptoError::Keychain("secret store mutex poisoned".into()))?;
        guard.remove(key);
        Ok(())
    }
}

#[cfg(all(
    feature = "desktop-keychain",
    not(any(target_os = "android", target_os = "ios"))
))]
#[derive(Debug, Default, Clone, Copy)]
pub struct DesktopKeyringStore;

#[cfg(all(
    feature = "desktop-keychain",
    not(any(target_os = "android", target_os = "ios"))
))]
impl SecretStore for DesktopKeyringStore {
    fn get_secret(&self, key: &str) -> CryptoResult<Option<String>> {
        let entry = keyring::Entry::new(SERVICE_NAME, key)
            .map_err(|e| CryptoError::Keychain(e.to_string()))?;
        match entry.get_password() {
            Ok(v) => Ok(Some(v)),
            Err(keyring::Error::NoEntry) => Ok(None),
            Err(e) => Err(CryptoError::Keychain(e.to_string())),
        }
    }

    fn set_secret(&self, key: &str, value: &str) -> CryptoResult<()> {
        let entry = keyring::Entry::new(SERVICE_NAME, key)
            .map_err(|e| CryptoError::Keychain(e.to_string()))?;
        entry
            .set_password(value)
            .map_err(|e| CryptoError::Keychain(e.to_string()))
    }

    fn delete_secret(&self, key: &str) -> CryptoResult<()> {
        let entry = keyring::Entry::new(SERVICE_NAME, key)
            .map_err(|e| CryptoError::Keychain(e.to_string()))?;
        match entry.delete_credential() {
            Ok(()) | Err(keyring::Error::NoEntry) => Ok(()),
            Err(e) => Err(CryptoError::Keychain(e.to_string())),
        }
    }
}

pub fn default_secret_store() -> Arc<dyn SecretStore> {
    #[cfg(all(
        feature = "desktop-keychain",
        not(any(target_os = "android", target_os = "ios"))
    ))]
    {
        Arc::new(DesktopKeyringStore)
    }
    #[cfg(not(all(
        feature = "desktop-keychain",
        not(any(target_os = "android", target_os = "ios"))
    )))]
    {
        Arc::new(NoopSecretStore)
    }
}

pub fn store_vault_key_in_store(store: &dyn SecretStore, key: &SecretKey) -> CryptoResult<()> {
    let encoded = B64.encode(key.as_bytes());
    store.set_secret(VAULT_KEY_USER, &encoded)
}

pub fn load_vault_key_from_store(store: &dyn SecretStore) -> CryptoResult<Option<SecretKey>> {
    let Some(encoded) = store.get_secret(VAULT_KEY_USER)? else {
        return Ok(None);
    };
    let bytes = B64
        .decode(encoded.trim())
        .map_err(|e| CryptoError::Keychain(e.to_string()))?;
    Ok(Some(SecretKey::from_slice(&bytes)?))
}

pub fn clear_vault_key_from_store(store: &dyn SecretStore) -> CryptoResult<()> {
    store.delete_secret(VAULT_KEY_USER)
}

pub fn store_vault_key_in_os_keychain(key: &SecretKey) -> CryptoResult<()> {
    store_vault_key_in_store(default_secret_store().as_ref(), key)
}

pub fn load_vault_key_from_os_keychain() -> CryptoResult<Option<SecretKey>> {
    load_vault_key_from_store(default_secret_store().as_ref())
}

pub fn clear_vault_key_from_os_keychain() -> CryptoResult<()> {
    clear_vault_key_from_store(default_secret_store().as_ref())
}

pub fn store_sync_secret(value: &str) -> CryptoResult<()> {
    default_secret_store().set_secret(SYNC_TOKEN_USER, value)
}

pub fn load_sync_secret() -> CryptoResult<Option<String>> {
    default_secret_store().get_secret(SYNC_TOKEN_USER)
}

pub fn clear_sync_secret() -> CryptoResult<()> {
    default_secret_store().delete_secret(SYNC_TOKEN_USER)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn memory_secret_store_round_trips_vault_key() {
        let store = MemorySecretStore::new();
        assert!(load_vault_key_from_store(&store).unwrap().is_none());

        let generated = SecretKey::generate();
        store_vault_key_in_store(&store, &generated).unwrap();

        let loaded = load_vault_key_from_store(&store)
            .unwrap()
            .expect("stored vault key");
        assert_eq!(loaded.as_bytes(), generated.as_bytes());

        clear_vault_key_from_store(&store).unwrap();
        assert!(load_vault_key_from_store(&store).unwrap().is_none());
    }
}
