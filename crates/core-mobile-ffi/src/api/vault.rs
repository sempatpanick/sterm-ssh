use std::path::PathBuf;
use std::sync::Arc;

use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use core_crypto::{
    kdf::SecretKey,
    ssh_keygen::{generate_ed25519_keypair, inspect_private_key},
};
use core_vault::backup::{export_encrypted_backup, import_encrypted_backup};

use crate::{
    error::{MobileErrorDto, MobileErrorKind, MobileResult},
    runtime::{MobileRuntime, build_validated_credential_record},
    types::{
        BackupImportReportDto, CommandSnippetDto, CredentialInputDto, CredentialSummaryDto,
        GeneratedKeypairDto, GroupDto, HostDto, KnownHostDto, PortForwardDto, VaultSnapshotDto,
        VaultStatusDto, VaultUnlockResultDto,
    },
};

pub fn vault_status() -> MobileResult<VaultStatusDto> {
    let rt = MobileRuntime::global()?;
    let vault = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    Ok(vault.status()?.into())
}

/// Initializes a local-first encrypted vault using Argon2id on a blocking worker thread.
pub async fn initialize_vault(
    master_password: String,
    enable_biometric_key_export: bool,
) -> MobileResult<VaultUnlockResultDto> {
    let rt = MobileRuntime::global()?;
    let vault = Arc::clone(&rt.vault);
    rt.tokio_rt
        .spawn_blocking(move || {
            let mut guard = vault
                .lock()
                .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
            let status = guard.initialize_vault(&master_password, false)?;
            let exported_vault_key_b64 = if enable_biometric_key_export {
                guard
                    .export_unlocked_vault_key()
                    .map(|k| B64.encode(k.as_bytes()))
            } else {
                None
            };
            Ok(VaultUnlockResultDto {
                status: status.into(),
                exported_vault_key_b64,
            })
        })
        .await
        .map_err(|e| MobileErrorDto::internal(format!("Vault init task failed: {e}")))?
}

/// Unlocks the vault with the master password inside `spawn_blocking` so Argon2id never stalls UI frames.
pub async fn unlock_with_password(
    master_password: String,
    export_key_for_biometrics: bool,
) -> MobileResult<VaultUnlockResultDto> {
    let rt = MobileRuntime::global()?;
    let vault = Arc::clone(&rt.vault);
    rt.tokio_rt
        .spawn_blocking(move || {
            let mut guard = vault
                .lock()
                .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
            let status = guard.unlock_with_password(&master_password, None)?;
            let exported_vault_key_b64 = if export_key_for_biometrics {
                guard
                    .export_unlocked_vault_key()
                    .map(|k| B64.encode(k.as_bytes()))
            } else {
                None
            };
            Ok(VaultUnlockResultDto {
                status: status.into(),
                exported_vault_key_b64,
            })
        })
        .await
        .map_err(|e| MobileErrorDto::internal(format!("Vault unlock task failed: {e}")))?
}

/// Unlocks the vault directly using the hardware-sealed base64 `vault_key` from `flutter_secure_storage`.
pub fn unlock_with_vault_key_b64(vault_key_b64: String) -> MobileResult<VaultStatusDto> {
    let rt = MobileRuntime::global()?;
    let raw = B64.decode(vault_key_b64.trim()).map_err(|e| {
        MobileErrorDto::new(
            MobileErrorKind::Crypto,
            format!("Invalid stored vault key encoding: {e}"),
        )
    })?;
    let secret = SecretKey::from_slice(&raw)?;
    let mut guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    Ok(guard.unlock_with_vault_key(secret)?.into())
}

/// Exports the unlocked `vault_key` when the user enables biometric quick-unlock in Settings/Vault.
pub fn export_unlocked_vault_key_b64() -> MobileResult<String> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    let key = guard
        .export_unlocked_vault_key()
        .ok_or_else(|| MobileErrorDto::new(MobileErrorKind::VaultLocked, "Vault is locked."))?;
    Ok(B64.encode(key.as_bytes()))
}

pub fn lock_vault() -> MobileResult<VaultStatusDto> {
    let rt = MobileRuntime::global()?;
    let mut guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    guard.lock();
    rt.pending_host_keys.clear();
    rt.pending_kbi.clear();
    Ok(guard.status()?.into())
}

pub fn reset_local_vault() -> MobileResult<VaultStatusDto> {
    let rt = MobileRuntime::global()?;
    let mut guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    guard.reset_local_vault()?;
    if let Ok(mut sync_guard) = rt.sync_session.lock() {
        *sync_guard = None;
    }
    Ok(guard.status()?.into())
}

pub async fn change_master_password(
    current_password: String,
    new_password: String,
    export_key_for_biometrics: bool,
) -> MobileResult<VaultUnlockResultDto> {
    let rt = MobileRuntime::global()?;
    let worker = Arc::clone(&rt);
    rt.tokio_rt
        .spawn_blocking(move || {
            let mut guard = worker
                .vault
                .lock()
                .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
            if let Some(account_id) = guard.get_meta_string("account_id")? {
                let mut session = worker
                    .sync_session
                    .lock()
                    .map_err(|_| MobileErrorDto::internal("Sync session mutex poisoned"))?;
                let current = session.as_ref().filter(|s| s.account_id == account_id)
                    .ok_or_else(|| MobileErrorDto::new(
                        crate::error::MobileErrorKind::SyncAuth,
                        "Sign in to the linked sync account before changing its master password.",
                    ))?;
                *session = Some(
                    worker
                        .tokio_rt
                        .block_on(worker.sync_client.change_password(
                            current,
                            &current_password,
                            &new_password,
                            &mut guard,
                        ))?,
                );
            } else {
                guard.change_master_password(&current_password, &new_password)?;
            }
            let status = guard.status()?;
            let exported_vault_key_b64 = if export_key_for_biometrics {
                guard
                    .export_unlocked_vault_key()
                    .map(|k| B64.encode(k.as_bytes()))
            } else {
                None
            };
            Ok(VaultUnlockResultDto {
                status: status.into(),
                exported_vault_key_b64,
            })
        })
        .await
        .map_err(|e| MobileErrorDto::internal(format!("Password change task failed: {e}")))?
}

pub fn list_snapshot() -> MobileResult<VaultSnapshotDto> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    Ok(guard.snapshot()?.into())
}

pub fn upsert_host(host: HostDto) -> MobileResult<HostDto> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    Ok(guard.upsert_host(host.into())?.into())
}

pub fn delete_host(host_id: String) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    guard.soft_delete_item(&host_id)?;
    Ok(())
}

pub fn upsert_group(group: GroupDto) -> MobileResult<GroupDto> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    Ok(guard.upsert_group(group.into())?.into())
}

pub fn delete_group(group_id: String) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    guard.soft_delete_item(&group_id)?;
    Ok(())
}

pub fn upsert_credential(credential: CredentialInputDto) -> MobileResult<CredentialSummaryDto> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    let record = build_validated_credential_record(&guard, credential)?;
    Ok(guard.upsert_credential(record)?.into())
}

pub fn delete_credential(credential_id: String) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    guard.soft_delete_item(&credential_id)?;
    Ok(())
}

pub fn generate_ssh_key(
    comment: String,
    passphrase: Option<String>,
) -> MobileResult<GeneratedKeypairDto> {
    let kp = generate_ed25519_keypair(&comment, passphrase.as_deref())?;
    Ok(kp.into())
}

pub fn inspect_ssh_private_key(
    private_key_pem: String,
    passphrase: Option<String>,
) -> MobileResult<(String, String)> {
    let (pub_key, fingerprint) = inspect_private_key(&private_key_pem, passphrase.as_deref())?;
    Ok((pub_key, fingerprint))
}

pub fn upsert_snippet(snippet: CommandSnippetDto) -> MobileResult<CommandSnippetDto> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    Ok(guard.upsert_command(snippet.into())?.into())
}

pub fn record_snippet_usage(
    command: String,
    host_id: Option<String>,
) -> MobileResult<CommandSnippetDto> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    Ok(guard.record_command_usage(&command, host_id)?.into())
}

pub fn delete_snippet(snippet_id: String) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    guard.soft_delete_item(&snippet_id)?;
    Ok(())
}

pub fn upsert_port_forward(port_forward: PortForwardDto) -> MobileResult<PortForwardDto> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    Ok(guard.upsert_port_forward(port_forward.into())?.into())
}

pub fn delete_port_forward(port_forward_id: String) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    guard.soft_delete_item(&port_forward_id)?;
    Ok(())
}

pub fn list_known_hosts() -> MobileResult<Vec<KnownHostDto>> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    Ok(guard
        .list_known_hosts()?
        .into_iter()
        .map(Into::into)
        .collect())
}

pub fn delete_known_host(known_host_id: String) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .vault
        .lock()
        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
    guard.soft_delete_item(&known_host_id)?;
    Ok(())
}

pub async fn export_backup(backup_passphrase: String, dest_path: String) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let vault = Arc::clone(&rt.vault);
    rt.tokio_rt
        .spawn_blocking(move || {
            let guard = vault
                .lock()
                .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
            export_encrypted_backup(&guard, &backup_passphrase, &PathBuf::from(dest_path))?;
            Ok(())
        })
        .await
        .map_err(|e| MobileErrorDto::internal(format!("Backup export task failed: {e}")))?
}

pub async fn import_backup(
    backup_passphrase: String,
    src_path: String,
) -> MobileResult<BackupImportReportDto> {
    let rt = MobileRuntime::global()?;
    let vault = Arc::clone(&rt.vault);
    rt.tokio_rt
        .spawn_blocking(move || {
            let guard = vault
                .lock()
                .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
            let report =
                import_encrypted_backup(&guard, &backup_passphrase, &PathBuf::from(src_path))?;
            Ok(report.into())
        })
        .await
        .map_err(|e| MobileErrorDto::internal(format!("Backup import task failed: {e}")))?
}
