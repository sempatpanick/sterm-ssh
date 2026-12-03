use std::sync::Arc;

use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use core_sync::protocol::SyncSessionInfo;

use crate::{
    error::{MobileErrorDto, MobileErrorKind, MobileResult},
    runtime::MobileRuntime,
    types::{AccountProfileDto, PeerDeviceDto, SyncAuthResultDto, SyncRunReportDto, SyncStatusDto},
};

pub fn sync_status() -> MobileResult<SyncStatusDto> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .sync_session
        .lock()
        .map_err(|_| MobileErrorDto::internal("Sync session mutex poisoned"))?;
    Ok(SyncStatusDto::from_session(&guard))
}

/// Restores a previously sealed `SyncSessionInfo` JSON from `flutter_secure_storage` when it
/// matches the local vault's bound `account_id`.
pub fn sync_restore_session(session_json: String) -> MobileResult<SyncStatusDto> {
    let rt = MobileRuntime::global()?;
    let parsed: SyncSessionInfo = serde_json::from_str(&session_json).map_err(|e| {
        MobileErrorDto::new(
            MobileErrorKind::SyncAuth,
            format!("Invalid stored sync session payload: {e}"),
        )
    })?;

    let expected_account = {
        let vault = rt
            .vault
            .lock()
            .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
        vault.get_meta_string("account_id")?
    };

    if expected_account.as_deref() != Some(parsed.account_id.as_str()) {
        return Err(MobileErrorDto::new(
            MobileErrorKind::SyncAuth,
            "Stored sync session belongs to a different vault account.",
        ));
    }

    let mut guard = rt
        .sync_session
        .lock()
        .map_err(|_| MobileErrorDto::internal("Sync session mutex poisoned"))?;
    *guard = Some(parsed);
    Ok(SyncStatusDto::from_session(&guard))
}

pub fn sync_export_session_json() -> MobileResult<Option<String>> {
    let rt = MobileRuntime::global()?;
    let guard = rt
        .sync_session
        .lock()
        .map_err(|_| MobileErrorDto::internal("Sync session mutex poisoned"))?;
    match &*guard {
        Some(info) => {
            let s =
                serde_json::to_string(info).map_err(|e| MobileErrorDto::internal(e.to_string()))?;
            Ok(Some(s))
        }
        None => Ok(None),
    }
}

/// Registers a zero-knowledge sync account while preserving any existing offline vault records.
pub async fn sync_register(
    server_url: String,
    email: String,
    master_password: String,
    export_key_for_biometrics: bool,
) -> MobileResult<SyncAuthResultDto> {
    let rt = MobileRuntime::global()?;
    let rt_task = Arc::clone(&rt);
    rt.tokio_rt
        .spawn(async move {
            let exported_key = {
                let vault = Arc::clone(&rt_task.vault);
                let pw = master_password.clone();
                tokio::task::spawn_blocking(move || -> MobileResult<Option<String>> {
                    let mut guard = vault
                        .lock()
                        .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
                    if guard.get_meta_string("account_id")?.is_some() {
                        return Err(MobileErrorDto::new(
                            MobileErrorKind::SyncAuth,
                            "This vault already belongs to a sync account. Sign in to that account.",
                        ));
                    }
                    if !guard.is_initialized()? {
                        guard.initialize_vault(&pw, false)?;
                    } else {
                        guard.unlock_with_password(&pw, None)?;
                    }
                    Ok(if export_key_for_biometrics {
                        guard
                            .export_unlocked_vault_key()
                            .map(|k| B64.encode(k.as_bytes()))
                    } else {
                        None
                    })
                })
                .await
                .map_err(|e| MobileErrorDto::internal(e.to_string()))??
            };

            let session = register_against_relay(&rt_task, &server_url, &email, &master_password).await?;

            let session_json = serde_json::to_string(&session)
                .map_err(|e| MobileErrorDto::internal(e.to_string()))?;
            let status = {
                let mut guard = rt_task
                    .sync_session
                    .lock()
                    .map_err(|_| MobileErrorDto::internal("Sync session mutex poisoned"))?;
                *guard = Some(session);
                SyncStatusDto::from_session(&guard)
            };

            Ok(SyncAuthResultDto {
                status,
                session_json,
                exported_vault_key_b64: exported_key,
            })
        })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))?
}

async fn register_against_relay(
    rt: &MobileRuntime,
    server_url: &str,
    email: &str,
    master_password: &str,
) -> MobileResult<SyncSessionInfo> {
    let base = server_url.trim_end_matches('/').to_string();
    let email_owned = email.to_string();
    let pw_owned = master_password.to_string();
    let sync_client = Arc::clone(&rt.sync_client);
    let vault_arc = Arc::clone(&rt.vault);

    // Clone out minimal temp in-memory store or lock across local envelope read, then register.
    // `SyncClient::register` only reads `get_crypto_envelope()` before the HTTP POST and sets `account_id` after.
    let (salt, params, wrapped_dek) = {
        let guard = vault_arc
            .lock()
            .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
        guard.get_crypto_envelope()?
    };
    let derived = tokio::task::spawn_blocking(move || {
        core_crypto::kdf::derive_keys(&pw_owned, &salt, &params).map(|d| (d, salt, params))
    })
    .await
    .map_err(|e| MobileErrorDto::internal(e.to_string()))??;

    let req = core_sync::protocol::RegisterRequest {
        email: email_owned.trim().to_lowercase(),
        auth_key_b64: B64.encode(derived.0.auth_key.as_bytes()),
        kdf_salt_b64: B64.encode(&derived.1),
        kdf_params: derived.2,
        wrapped_dek_b64: B64.encode(&wrapped_dek),
    };

    let http = reqwest_client_for_mobile();
    let resp = http
        .post(format!("{base}/v1/auth/register"))
        .header("x-sterm-device", sync_client.effective_device_label())
        .json(&req)
        .send()
        .await
        .map_err(|e| MobileErrorDto::new(MobileErrorKind::SyncNetwork, e.to_string()))?;

    if !resp.status().is_success() {
        let code = resp.status().as_u16();
        let body = resp.text().await.unwrap_or_default();
        return Err(core_sync::SyncError::Server { status: code, body }.into());
    }

    let auth: core_sync::protocol::AuthResponse = resp
        .json()
        .await
        .map_err(|e| MobileErrorDto::new(MobileErrorKind::SyncNetwork, e.to_string()))?;

    {
        let guard = vault_arc
            .lock()
            .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
        guard.set_meta_string("account_id", &auth.account_id)?;
        guard.set_meta_string("account_email", &auth.email)?;
        guard.set_meta_string("server_url", &base)?;
    }

    Ok(SyncSessionInfo {
        server_url: base,
        account_id: auth.account_id,
        email: auth.email,
        access_token: auth.access_token,
        last_synced_at: None,
    })
}

/// Logs into an existing E2EE sync account without wiping local offline hosts when merging.
pub async fn sync_login(
    server_url: String,
    email: String,
    master_password: String,
    export_key_for_biometrics: bool,
) -> MobileResult<SyncAuthResultDto> {
    let rt = MobileRuntime::global()?;
    let rt_task = Arc::clone(&rt);
    rt.tokio_rt
        .spawn(async move {
            let base = server_url.trim_end_matches('/').to_string();
            let normalized_email = email.trim().to_lowercase();
            let http = reqwest_client_for_mobile();

            let salt_resp = http
                .post(format!("{base}/v1/auth/salt"))
                .json(&core_sync::protocol::SaltRequest {
                    email: normalized_email.clone(),
                })
                .send()
                .await
                .map_err(|e| MobileErrorDto::new(MobileErrorKind::SyncNetwork, e.to_string()))?;

            if !salt_resp.status().is_success() {
                let status = salt_resp.status().as_u16();
                let body = salt_resp.text().await.unwrap_or_default();
                return Err(core_sync::SyncError::Server { status, body }.into());
            }

            let salt_info: core_sync::protocol::SaltResponse = salt_resp
                .json()
                .await
                .map_err(|e| MobileErrorDto::new(MobileErrorKind::SyncNetwork, e.to_string()))?;
            let salt = B64
                .decode(&salt_info.kdf_salt_b64)
                .map_err(|e| MobileErrorDto::new(MobileErrorKind::SyncAuth, e.to_string()))?;
            let kdf_params = salt_info.kdf_params.clone();
            let pw_for_kdf = master_password.clone();
            let salt_for_kdf = salt.clone();

            let derived = tokio::task::spawn_blocking(move || {
                core_crypto::kdf::derive_keys(&pw_for_kdf, &salt_for_kdf, &kdf_params)
            })
            .await
            .map_err(|e| MobileErrorDto::internal(e.to_string()))??;

            let login_resp = http
                .post(format!("{base}/v1/auth/login"))
                .header("x-sterm-device", rt_task.sync_client.effective_device_label())
                .json(&core_sync::protocol::LoginRequest {
                    email: normalized_email,
                    auth_key_b64: B64.encode(derived.auth_key.as_bytes()),
                })
                .send()
                .await
                .map_err(|e| MobileErrorDto::new(MobileErrorKind::SyncNetwork, e.to_string()))?;

            if !login_resp.status().is_success() {
                let status = login_resp.status().as_u16();
                let body = login_resp.text().await.unwrap_or_default();
                return Err(core_sync::SyncError::Server { status, body }.into());
            }

            let auth: core_sync::protocol::AuthResponse = login_resp
                .json()
                .await
                .map_err(|e| MobileErrorDto::new(MobileErrorKind::SyncNetwork, e.to_string()))?;
            let wrapped_dek = B64
                .decode(&auth.wrapped_dek_b64)
                .map_err(|e| MobileErrorDto::new(MobileErrorKind::SyncAuth, e.to_string()))?;

            let vault_arc = Arc::clone(&rt_task.vault);
            let account_id = auth.account_id.clone();
            let account_email = auth.email.clone();
            let base_meta = base.clone();
            let kdf_params_adopt = auth.kdf_params.clone();

            let exported_key = tokio::task::spawn_blocking(move || -> MobileResult<Option<String>> {
                let mut vault = vault_arc
                    .lock()
                    .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
                let previous_account = vault.get_meta_string("account_id")?;
                if previous_account.is_none() && vault.is_initialized()? && !vault.is_unlocked() {
                    vault.unlock_with_password(&master_password, None).map_err(|_| {
                        MobileErrorDto::new(
                            MobileErrorKind::InvalidMasterPassword,
                            "Unlock the existing offline vault first so saved hosts can be merged into your sync account.",
                        )
                    })?;
                }
                if previous_account.as_ref().is_some_and(|id| id != &account_id) {
                    return Err(MobileErrorDto::new(
                        MobileErrorKind::SyncAuth,
                        "This vault belongs to another sync account. Back it up and use Reset local vault before switching accounts.",
                    ));
                }
                vault.adopt_remote_vault_envelope(
                    &salt,
                    &kdf_params_adopt,
                    &wrapped_dek,
                    &master_password,
                    false,
                )?;
                vault.set_meta_string("account_id", &account_id)?;
                vault.set_meta_string("account_email", &account_email)?;
                vault.set_meta_string("server_url", &base_meta)?;

                Ok(if export_key_for_biometrics {
                    vault
                        .export_unlocked_vault_key()
                        .map(|k| B64.encode(k.as_bytes()))
                } else {
                    None
                })
            })
            .await
            .map_err(|e| MobileErrorDto::internal(e.to_string()))??;

            let session = SyncSessionInfo {
                server_url: base,
                account_id: auth.account_id,
                email: auth.email,
                access_token: auth.access_token,
                last_synced_at: None,
            };
            let session_json = serde_json::to_string(&session)
                .map_err(|e| MobileErrorDto::internal(e.to_string()))?;

            let status = {
                let mut guard = rt_task
                    .sync_session
                    .lock()
                    .map_err(|_| MobileErrorDto::internal("Sync session mutex poisoned"))?;
                *guard = Some(session);
                SyncStatusDto::from_session(&guard)
            };

            Ok(SyncAuthResultDto {
                status,
                session_json,
                exported_vault_key_b64: exported_key,
            })
        })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))?
}

pub async fn sync_now() -> MobileResult<SyncRunReportDto> {
    let rt = MobileRuntime::global()?;
    let rt_task = Arc::clone(&rt);
    rt.tokio_rt
        .spawn(async move {
            let session = {
                let guard = rt_task
                    .sync_session
                    .lock()
                    .map_err(|_| MobileErrorDto::internal("Sync session mutex poisoned"))?;
                guard.clone().ok_or_else(|| {
                    MobileErrorDto::new(MobileErrorKind::SyncAuth, "Not signed into sync relay.")
                })?
            };

            let cursor = {
                let vault = rt_task
                    .vault
                    .lock()
                    .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
                vault.get_sync_cursor()?
            };

            let http = reqwest_client_for_mobile();
            let base = session.server_url.trim_end_matches('/');

            let pull_resp = http
                .get(format!("{base}/v1/sync/changes?since={cursor}"))
                .bearer_auth(&session.access_token)
                .send()
                .await
                .map_err(|e| MobileErrorDto::new(MobileErrorKind::SyncNetwork, e.to_string()))?;
            if !pull_resp.status().is_success() {
                let status = pull_resp.status().as_u16();
                let body = pull_resp.text().await.unwrap_or_default();
                return Err(core_sync::SyncError::Server { status, body }.into());
            }
            let pull_data: core_sync::protocol::SyncPullResponse = pull_resp
                .json()
                .await
                .map_err(|e| MobileErrorDto::new(MobileErrorKind::SyncNetwork, e.to_string()))?;

            let (apply_res, dirty) = {
                let vault = rt_task
                    .vault
                    .lock()
                    .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
                let apply = vault.apply_remote_envelopes(&pull_data.items)?;
                let dirty = vault.list_dirty_envelopes()?;
                (apply, dirty)
            };

            let latest_seq = pull_data.server_seq.max(cursor);
            let mut pushed = 0usize;

            if !dirty.is_empty() {
                let push_resp = http
                    .post(format!("{base}/v1/sync/push"))
                    .bearer_auth(&session.access_token)
                    .json(&core_sync::protocol::SyncPushRequest {
                        items: dirty.clone(),
                    })
                    .send()
                    .await
                    .map_err(|e| {
                        MobileErrorDto::new(MobileErrorKind::SyncNetwork, e.to_string())
                    })?;
                if !push_resp.status().is_success() {
                    let status = push_resp.status().as_u16();
                    let body = push_resp.text().await.unwrap_or_default();
                    return Err(core_sync::SyncError::Server { status, body }.into());
                }
                let push_data: core_sync::protocol::SyncPushResponse =
                    push_resp.json().await.map_err(|e| {
                        MobileErrorDto::new(MobileErrorKind::SyncNetwork, e.to_string())
                    })?;
                let acks: Vec<(String, i64)> = push_data
                    .synced
                    .iter()
                    .map(|a| (a.id.clone(), a.sync_revision))
                    .collect();
                pushed = acks.len();
                let vault = rt_task
                    .vault
                    .lock()
                    .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
                vault.acknowledge_push(&dirty, &acks)?;
            }

            {
                let vault = rt_task
                    .vault
                    .lock()
                    .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
                vault.set_sync_cursor(latest_seq)?;
            }

            let synced_at = chrono::Utc::now().timestamp_millis();
            if let Ok(mut guard) = rt_task.sync_session.lock()
                && let Some(ref mut s) = *guard
                && s.access_token == session.access_token
            {
                s.last_synced_at = Some(synced_at);
            }

            Ok(SyncRunReportDto {
                pulled: apply_res.applied,
                pushed,
                conflicts: apply_res.conflicts,
                server_seq: latest_seq,
                synced_at,
            })
        })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))?
}

pub async fn sync_profile() -> MobileResult<AccountProfileDto> {
    let rt = MobileRuntime::global()?;
    let session = current_sync_session(&rt)?;
    let sync_client = Arc::clone(&rt.sync_client);
    let profile = rt
        .tokio_rt
        .spawn(async move { sync_client.get_profile(&session).await })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))??;
    Ok(profile.into())
}

pub async fn sync_list_peers() -> MobileResult<Vec<PeerDeviceDto>> {
    let rt = MobileRuntime::global()?;
    let session = current_sync_session(&rt)?;
    let sync_client = Arc::clone(&rt.sync_client);
    let peers = rt
        .tokio_rt
        .spawn(async move { sync_client.devices(&session).await })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))??;
    Ok(peers.into_iter().map(Into::into).collect())
}

pub async fn sync_revoke_peer(device_id: String) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let session = current_sync_session(&rt)?;
    let sync_client = Arc::clone(&rt.sync_client);
    rt.tokio_rt
        .spawn(async move { sync_client.revoke_device(&session, &device_id).await })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))??;
    Ok(())
}

pub fn sync_logout() -> MobileResult<SyncStatusDto> {
    let rt = MobileRuntime::global()?;
    let mut guard = rt
        .sync_session
        .lock()
        .map_err(|_| MobileErrorDto::internal("Sync session mutex poisoned"))?;
    *guard = None;
    Ok(SyncStatusDto::from_session(&guard))
}

pub async fn sync_delete_account(current_password: String) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let session = current_sync_session(&rt)?;
    let rt_task = Arc::clone(&rt);
    rt.tokio_rt
        .spawn(async move {
            let (salt, params, _) = {
                let vault = rt_task
                    .vault
                    .lock()
                    .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
                vault.get_crypto_envelope()?
            };
            let derived = tokio::task::spawn_blocking(move || {
                core_crypto::kdf::derive_keys(&current_password, &salt, &params)
            })
            .await
            .map_err(|e| MobileErrorDto::internal(e.to_string()))??;

            let http = reqwest_client_for_mobile();
            let base = session.server_url.trim_end_matches('/');
            let resp = http
                .delete(format!("{base}/v1/account"))
                .bearer_auth(&session.access_token)
                .json(&core_sync::protocol::DeleteAccountRequest {
                    current_auth_key_b64: B64.encode(derived.auth_key.as_bytes()),
                })
                .send()
                .await
                .map_err(|e| MobileErrorDto::new(MobileErrorKind::SyncNetwork, e.to_string()))?;

            if !resp.status().is_success() {
                let status = resp.status().as_u16();
                let body = resp.text().await.unwrap_or_default();
                return Err(core_sync::SyncError::Server { status, body }.into());
            }

            {
                let vault = rt_task
                    .vault
                    .lock()
                    .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
                vault.detach_sync_account()?;
            }
            if let Ok(mut guard) = rt_task.sync_session.lock() {
                *guard = None;
            }
            Ok(())
        })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))?
}

fn current_sync_session(rt: &MobileRuntime) -> MobileResult<SyncSessionInfo> {
    let guard = rt
        .sync_session
        .lock()
        .map_err(|_| MobileErrorDto::internal("Sync session mutex poisoned"))?;
    guard.clone().ok_or_else(|| {
        MobileErrorDto::new(MobileErrorKind::SyncAuth, "Not signed into sync relay.")
    })
}

fn reqwest_client_for_mobile() -> reqwest::Client {
    reqwest::Client::builder()
        .timeout(std::time::Duration::from_secs(20))
        .build()
        .expect("reqwest client")
}
