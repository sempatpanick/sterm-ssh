use std::collections::{HashMap, HashSet};
use std::path::PathBuf;
use std::sync::{Arc, Mutex};

use async_trait::async_trait;
use base64::{engine::general_purpose::STANDARD as B64, Engine as _};
use core_crypto::{
    cipher::{unwrap_dek, wrap_dek},
    kdf::{derive_keys, generate_salt, KdfParams},
    keychain,
    ssh_keygen::{inspect_openssh_certificate, inspect_private_key},
};
use core_sftp::{
    manager::SftpManager,
    types::{FileEntry, TransferDirection, TransferProgress},
};
use core_ssh::{
    manager::{HostKeyVerifier, SshSessionManager},
    types::{
        AgentIdentityInfo, ConnectRequest, HostKeyChallenge, KeyboardInteractiveChallenge,
        SshAuthMethod, SshTarget, TerminalEvent, TunnelStats,
    },
};
use core_sync::{
    client::SyncClient,
    protocol::{
        AuthResponse, ChangePasswordRequest, DeleteAccountRequest, LoginRequest, RegisterRequest,
        SaltRequest, SaltResponse, SyncPullResponse, SyncPushRequest, SyncPushResponse,
        SyncRunReport, SyncSessionInfo,
    },
};
use core_vault::{
    models::{CredentialKind, CredentialRecord, HostAuthMode, HostRecord, KnownHostRecord},
    ssh_config::LocalSshDiscovery,
    store::VaultStore,
};
use tokio::sync::mpsc;

use crate::local_shell::LocalShellManager;

/// Events pushed from Tokio async SSH/SFTP/Sync tasks to the GPUI UI loop.
#[derive(Debug, Clone)]
#[allow(dead_code)]
pub enum UiEvent {
    DashboardTick,
    HostCounters(String,Option<core_ssh::telemetry::HostCounters>),
    SshConnected {
        tab_id: String,
        session_id: String,
        label: String,
        hostname: String,
        port: u16,
        username: String,
    },
    SshConnectFailed {
        verbose: bool,
        tab_id: String,
        report: String,
        error: String,
        is_auth_error: bool,
    },
    TerminalOutput {
        tab_id: String,
        event: TerminalEvent,
    },
    TerminalResize {
        tab_id: String,
        cols: u16,
        rows: u16,
    },
    HostKeyPrompt(HostKeyChallenge),
    KbiPrompt(KeyboardInteractiveChallenge),
    SftpConnected {
        session_id: String,
        host_id: Option<String>,
        host_label: String,
        remote_cwd: String,
        local_cwd: String,
        sftp_tab_id: Option<String>,
    },
    SftpLocalListed {
        path: String,
        entries: Vec<FileEntry>,
    },
    SftpRemoteListed {
        session_id: String,
        path: String,
        entries: Vec<FileEntry>,
    },
    SftpTransfer(TransferProgress),
    SftpFileTransfer {
        tab_id: String,
        session_id: String,
        progress: TransferProgress,
    },
    SftpRemoteTextLoaded {
        session_id: String,
        remote_path: String,
        content: String,
    },
    SftpError(String),
    SftpConnectionReport(String, crate::diagnostics::ReportTarget),
    DiagnosticComplete(String, crate::diagnostics::ReportTarget),
    SftpNotice(String),
    SyncCompleted {
        status: PublicSyncStatus,
        report: Option<SyncRunReport>,
        message: String,
    },
    SyncFailed(String),
    ReviewConflicts(Vec<crate::operations::ConflictRow>,crate::operations::ReviewResponse,String),
    VaultUnlocked {
        status: core_vault::models::VaultStatus,
        message: String,
    },
    VaultActionFailed(String),
    SettingsActionDone {
        message: String,
        is_error: bool,
        sync_status: Option<PublicSyncStatus>,
    },
    SyncAccountDeleted,
    LocalSshDiscovered(LocalSshDiscovery),
    TunnelStarted {
        tunnel_id: String,
        session_id: String,
        bound_port: u16,
        label: String,
    },
    TunnelStopped {
        tunnel_id: String,
        label: String,
    },
    TunnelError {
        tunnel_id: String,
        message: String,
    },
    TunnelStatsSnapshot(Vec<TunnelStats>),
    KeyDeployed {
        host_label: String,
        result: Result<String, String>,
    },
    SftpOverwriteCheck {
        direction: TransferDirection,
        local_path: String,
        remote_path: String,
        name: String,
        exists: bool,
    },
    AutoReconnectTrigger {
        pane_id: String,
        attempt: u32,
    },
    IdleLockTick,
    HostLatencies(Vec<(String, Option<u64>)>),
    AgentIdentitiesLoaded(Result<Vec<AgentIdentityInfo>, String>),
    SftpLeftRemoteConnected {
        session_id: String,
        host_id: String,
        host_label: String,
        remote_cwd: String,
    },
    SftpLeftRemoteListed {
        session_id: String,
        path: String,
        entries: Vec<FileEntry>,
    },
    BiometricUnlockResult(Result<bool, String>),
    SystemSleepDetected {
        slept_secs: u64,
    },
}

/// Detects whether the OS likely slept/hibernated by comparing wall-clock elapsed time
/// against unbiased awake monotonic duration (excluding OS suspend time).
pub fn detect_system_sleep_gap(
    wall_elapsed: std::time::Duration,
    awake_elapsed: std::time::Duration,
    threshold: std::time::Duration,
) -> Option<u64> {
    let gap = wall_elapsed.saturating_sub(awake_elapsed);
    if gap >= threshold {
        Some(gap.as_secs())
    } else {
        None
    }
}

#[cfg(windows)]
pub fn awake_monotonic_duration() -> std::time::Duration {
    unsafe extern "system" {
        fn QueryUnbiasedInterruptTime(unbiased_time: *mut u64) -> i32;
    }
    let mut ticks: u64 = 0;
    // SAFETY: `ticks` is an aligned stack u64 pointer and Win32 populates 100ns units.
    let ok = unsafe { QueryUnbiasedInterruptTime(&mut ticks) };
    if ok != 0 {
        std::time::Duration::from_micros(ticks / 10)
    } else {
        std::time::Duration::ZERO
    }
}

#[cfg(not(windows))]
pub fn awake_monotonic_duration() -> std::time::Duration {
    static START: std::sync::OnceLock<std::time::Instant> = std::sync::OnceLock::new();
    START.get_or_init(std::time::Instant::now).elapsed()
}

/// Builds a shell-safe `cd` startup command for opening a remote SSH terminal at `dir`.
pub fn build_remote_cd_command(dir: &str) -> Option<String> {
    let trimmed = dir.trim();
    if trimmed.is_empty() {
        return None;
    }
    let escaped = trimmed.replace('\'', "'\"'\"'");
    Some(format!("cd -- '{escaped}'"))
}

#[cfg(test)]
mod sleep_and_cd_tests {
    use super::{awake_monotonic_duration, build_remote_cd_command, detect_system_sleep_gap};
    use std::time::Duration;

    #[test]
    fn detect_system_sleep_gap_triggers_only_above_threshold() {
        assert_eq!(
            detect_system_sleep_gap(
                Duration::from_secs(2),
                Duration::from_secs(2),
                Duration::from_secs(20),
            ),
            None
        );
        assert_eq!(
            detect_system_sleep_gap(
                Duration::from_secs(5),
                Duration::from_secs(12),
                Duration::from_secs(20),
            ),
            None
        );
        assert_eq!(
            detect_system_sleep_gap(
                Duration::from_secs(122),
                Duration::from_secs(2),
                Duration::from_secs(20),
            ),
            Some(120)
        );
    }

    #[test]
    fn awake_monotonic_duration_is_callable() {
        let _ = awake_monotonic_duration();
    }

    #[test]
    fn build_remote_cd_command_escapes_quotes_and_spaces() {
        assert_eq!(build_remote_cd_command("   "), None);
        assert_eq!(
            build_remote_cd_command("/var/log"),
            Some("cd -- '/var/log'".to_string())
        );
        assert_eq!(
            build_remote_cd_command("/tmp/it's my; $(dir)"),
            Some("cd -- '/tmp/it'\"'\"'s my; $(dir)'".to_string())
        );
    }
}

#[derive(Debug, Clone, Default)]
pub struct PublicSyncStatus {
    pub signed_in: bool,
    pub server_url: Option<String>,
    pub email: Option<String>,
    pub last_synced_at: Option<i64>,
}

impl PublicSyncStatus {
    pub fn from_session(s: &Option<SyncSessionInfo>) -> Self {
        match s {
            Some(info) => Self {
                signed_in: true,
                server_url: Some(info.server_url.clone()),
                email: Some(info.email.clone()),
                last_synced_at: info.last_synced_at,
            },
            None => Self::default(),
        }
    }
}

/// Shared pure-Rust backend services used directly by the GPUI interface (zero IPC).
pub struct BackendServices {
    pub rt: Arc<tokio::runtime::Runtime>,
    pub vault: Arc<Mutex<VaultStore>>,
    pub ssh: Arc<SshSessionManager>,
    pub sftp: Arc<SftpManager>,
    pub local_shells: LocalShellManager,
    pub _sync_client: Arc<SyncClient>,
    pub sync_session: Arc<Mutex<Option<SyncSessionInfo>>>,
    pub ui_tx: mpsc::UnboundedSender<UiEvent>,
    /// Tracks SSH sessions opened solely for standalone SFTP (without a terminal tab).
    pub sftp_only_sessions: Arc<Mutex<HashSet<String>>>,
    /// Tracks SSH transport sessions opened specifically for Port Forwarding tunnels (`tunnel_id -> session_id`).
    pub tunnel_only_sessions: Arc<Mutex<HashMap<String, String>>>,
}

impl BackendServices {
    pub fn init() -> (Arc<Self>, mpsc::UnboundedReceiver<UiEvent>) {
        let rt = tokio::runtime::Builder::new_multi_thread()
            .enable_all()
            .thread_name("sterm-tokio")
            .build()
            .expect("failed to build tokio runtime");

        // Share the exact same encrypted vault path as Tauri (`app.sterm.ssh`) so local data,
        // OS Keychain unlock keys, and E2EE Sync accounts stay 100% consistent.
        let data_dir = dirs::data_dir()
            .unwrap_or_else(|| PathBuf::from("."))
            .join("app.sterm.ssh");
        let _ = std::fs::create_dir_all(&data_dir);
        let db_path = data_dir.join("sterm-vault.db");

        let mut vault = VaultStore::open(&db_path).expect("failed to open encrypted vault db");
        let require_biometric = vault
            .get_meta_string("gpui_settings")
            .ok()
            .flatten()
            .and_then(|s| serde_json::from_str::<crate::theme::UiSettings>(&s).ok())
            .is_some_and(|cfg| cfg.biometric_unlock);
        if !require_biometric {
            let _ = vault.try_unlock_from_os_keychain();
        }

        // Only attach a saved OS Keychain sync session if it belongs to this vault's account_id
        // so we never pull ciphertexts encrypted with a different vault DEK.
        let vault_account_id = vault.get_meta_string("account_id").ok().flatten();
        let saved_sync = keychain::load_sync_secret()
            .ok()
            .flatten()
            .and_then(|s| serde_json::from_str::<SyncSessionInfo>(&s).ok())
            .filter(|info| {
                vault_account_id
                    .as_deref()
                    .is_some_and(|aid| aid == info.account_id)
            });

        let (ui_tx, ui_rx) = mpsc::unbounded_channel();

        let services = Arc::new(Self {
            rt: Arc::new(rt),
            vault: Arc::new(Mutex::new(vault)),
            ssh: Arc::new(SshSessionManager::new()),
            sftp: Arc::new(SftpManager::new()),
            local_shells: LocalShellManager::new(),
            _sync_client: Arc::new(SyncClient::new()),
            sync_session: Arc::new(Mutex::new(saved_sync)),
            ui_tx,
            sftp_only_sessions: Arc::new(Mutex::new(HashSet::new())),
            tunnel_only_sessions: Arc::new(Mutex::new(HashMap::new())),
        });

        (services, ui_rx)
    }

    pub fn verifier(self: &Arc<Self>) -> Arc<dyn HostKeyVerifier> {
        self.diagnostic_verifier(None)
    }

    pub fn diagnostic_verifier(
        self: &Arc<Self>,
        trace: Option<Arc<crate::diagnostics::DiagnosticTrace>>,
    ) -> Arc<dyn HostKeyVerifier> {
        Arc::new(GpuiHostKeyVerifier {
            trace,
            vault: Arc::clone(&self.vault),
            ssh: Arc::clone(&self.ssh),
            ui_tx: self.ui_tx.clone(),
        })
    }

    pub fn sync_status(&self) -> PublicSyncStatus {
        let guard = self.sync_session.lock().ok();
        match guard {
            Some(g) => PublicSyncStatus::from_session(&g),
            None => PublicSyncStatus::default(),
        }
    }
}

pub struct GpuiHostKeyVerifier {
    trace: Option<Arc<crate::diagnostics::DiagnosticTrace>>,
    pub vault: Arc<Mutex<VaultStore>>,
    pub ssh: Arc<SshSessionManager>,
    pub ui_tx: mpsc::UnboundedSender<UiEvent>,
}

#[async_trait]
impl HostKeyVerifier for GpuiHostKeyVerifier {
    fn connection_stage_at(&self, endpoint: core_ssh::ConnectionEndpoint, stage: &'static str) {
        if let Some(trace) = &self.trace {
            trace.stage(endpoint, stage);
        }
    }

    async fn lookup_known_host(&self, hostname: &str, port: u16) -> Option<String> {
        let vault = self.vault.lock().ok()?;
        vault
            .find_known_host(hostname, port)
            .ok()
            .flatten()
            .map(|k| k.fingerprint_sha256)
    }

    async fn prompt_user(&self, challenge: HostKeyChallenge) -> bool {
        let rx = self.ssh.register_challenge(challenge.challenge_id.clone());
        if self.ui_tx.send(UiEvent::HostKeyPrompt(challenge)).is_err() {
            return false;
        }
        rx.await.unwrap_or(false)
    }

    async fn save_known_host(&self, challenge: HostKeyChallenge) {
        if let Ok(vault) = self.vault.lock() {
            let existing_id = vault
                .find_known_host(&challenge.hostname, challenge.port)
                .ok()
                .flatten()
                .map(|k| k.id)
                .unwrap_or_default();

            let _ = vault.upsert_known_host(KnownHostRecord {
                id: existing_id,
                hostname: challenge.hostname,
                port: challenge.port,
                key_algorithm: challenge.algorithm,
                fingerprint_sha256: challenge.fingerprint_sha256,
                public_key_b64: challenge.public_key_b64,
                trusted_at: chrono::Utc::now().timestamp_millis(),
            });
        }
    }

    async fn prompt_keyboard_interactive(
        &self,
        challenge: KeyboardInteractiveChallenge,
    ) -> Option<Vec<String>> {
        let rx = self
            .ssh
            .register_kbi_challenge(challenge.challenge_id.clone());
        if self.ui_tx.send(UiEvent::KbiPrompt(challenge)).is_err() {
            return None;
        }
        rx.await.ok().flatten()
    }
}

pub fn is_ssh_auth_error(err: &core_ssh::SshError) -> bool {
    matches!(err, core_ssh::SshError::Auth(_) | core_ssh::SshError::InvalidKey(_))
}

#[expect(clippy::too_many_arguments, reason = "maps directly onto validated CredentialRecord fields")]
pub fn build_validated_credential(
    id: String,
    label: String,
    kind: CredentialKind,
    username: Option<String>,
    password: Option<String>,
    private_key_pem: Option<String>,
    passphrase: Option<String>,
    certificate_openssh: Option<String>,
) -> Result<CredentialRecord, String> {
    let mut public_key_openssh = None;
    let mut fingerprint_sha256 = None;

    if matches!(kind, CredentialKind::PrivateKey | CredentialKind::Certificate)
        && let Some(ref pem) = private_key_pem
            && !pem.trim().is_empty() {
                let (pk, fp) =
                    inspect_private_key(pem, passphrase.as_deref()).map_err(|e| e.to_string())?;
                public_key_openssh = Some(pk);
                fingerprint_sha256 = Some(fp);
            }

    if kind == CredentialKind::Certificate {
        let cert_str = certificate_openssh
            .as_deref()
            .filter(|s| !s.trim().is_empty())
            .ok_or_else(|| "OpenSSH certificate is required".to_string())?;
        let cert_fp = inspect_openssh_certificate(cert_str).map_err(|e| e.to_string())?;
        if fingerprint_sha256.is_none() {
            fingerprint_sha256 = Some(cert_fp);
        }
    }

    Ok(CredentialRecord {
        id,
        label,
        kind,
        username,
        password,
        private_key_pem,
        passphrase,
        certificate_openssh,
        public_key_openssh,
        fingerprint_sha256,
        updated_at: 0,
    })
}

pub fn effective_host(
    host: &HostRecord,
    groups: &[core_vault::models::GroupRecord],
) -> (HostRecord, Vec<(&'static str, String)>) {
    let mut host = host.clone();
    let mut origins = Vec::new();
    let mut next_group = host.group_id.clone();
    let mut seen = HashSet::new();
    while let Some(group) = next_group
        .filter(|id| seen.insert(id.clone()))
        .and_then(|id| groups.iter().find(|group| group.id == id))
    {
        macro_rules! inherit {
            ($field:ident, $value:expr, $label:literal) => {
                if host.$field.is_none()
                    && let Some(value) = $value.clone()
                {
                    host.$field = Some(value);
                    origins.push(($label, group.name.clone()));
                }
            };
        }
        inherit!(credential_id, group.default_credential_id, "Credential");
        inherit!(jump_host_id, group.defaults.jump_host_id, "Jump host");
        inherit!(proxy_url, group.defaults.proxy_url, "Proxy");
        inherit!(
            terminal_theme,
            group.defaults.terminal_theme,
            "Terminal theme"
        );
        if host.username.trim().is_empty()
            && let Some(user) = group
                .default_username
                .as_ref()
                .filter(|user| !user.trim().is_empty())
        {
            host.username.clone_from(user);
            origins.push(("Username", group.name.clone()));
        }
        if host.inherit_keepalive
            && let Some(seconds) = group.defaults.keepalive_secs
        {
            host.keepalive_secs = seconds;
            host.inherit_keepalive = false;
            origins.push(("Keepalive", group.name.clone()));
        }
        if host.log_highlights.is_empty() && !group.defaults.log_highlights.is_empty() {
            host.log_highlights
                .clone_from(&group.defaults.log_highlights);
            origins.push(("Log highlighting", group.name.clone()));
        }
        next_group = group.parent_id.clone();
    }
    (host, origins)
}

#[cfg(test)]
#[test]
fn inherited_connection_defaults_use_the_closest_group_and_keep_host_overrides() {
    use core_vault::models::{GroupDefaults, GroupRecord};

    let mut host: HostRecord = serde_json::from_value(serde_json::json!({
        "id": "server", "label": "Server", "hostname": "example.test", "port": 22,
        "username": "", "group_id": "child", "tags": [], "keepalive_secs": 30, "updated_at": 0
    }))
    .unwrap();
    let mut parent: GroupRecord = serde_json::from_value(serde_json::json!({
        "id": "parent", "name": "Parent", "updated_at": 0
    }))
    .unwrap();
    parent.defaults = GroupDefaults {
        keepalive_secs: Some(20),
        proxy_url: Some("http://proxy.test:8080".into()),
        terminal_theme: Some("obsidian".into()),
        ..Default::default()
    };
    let mut child = parent.clone();
    child.id = "child".into();
    child.name = "Child".into();
    child.parent_id = Some(parent.id.clone());
    child.defaults = GroupDefaults {
        keepalive_secs: Some(0),
        ..Default::default()
    };
    host.inherit_keepalive = true;
    host.terminal_theme = Some("custom".into());
    let (effective, origins) = effective_host(&host, &[parent, child]);
    assert_eq!(effective.keepalive_secs, 0);
    assert_eq!(effective.terminal_theme.as_deref(), Some("custom"));
    assert_eq!(
        effective.proxy_url.as_deref(),
        Some("http://proxy.test:8080")
    );
    assert!(origins.contains(&("Keepalive", "Child".into())));
    assert!(origins.contains(&("Proxy", "Parent".into())));
}

fn resolve_target(
    vault: &VaultStore,
    host: &HostRecord,
    override_password: Option<String>,
) -> Result<SshTarget, String> {
    let auth = if let Some(pw) = override_password.filter(|s| !s.is_empty()) {
        SshAuthMethod::Password { password: pw }
    } else if host.auth_mode == HostAuthMode::SshAgent {
        SshAuthMethod::SshAgent
    } else if host.auth_mode == HostAuthMode::KeyboardInteractive {
        SshAuthMethod::KeyboardInteractive
    } else if let Some(ref cred_id) = host.credential_id {
        let cred = vault.get_credential(cred_id).map_err(|e| e.to_string())?;
        match cred.kind {
            CredentialKind::Password => SshAuthMethod::Password {
                password: cred.password.unwrap_or_default(),
            },
            CredentialKind::PrivateKey => SshAuthMethod::PrivateKey {
                pem: cred
                    .private_key_pem
                    .ok_or_else(|| "credential is missing private key PEM".to_string())?,
                passphrase: cred.passphrase,
            },
            CredentialKind::Certificate => SshAuthMethod::Certificate {
                pem: cred
                    .private_key_pem
                    .ok_or_else(|| "certificate credential is missing private key PEM".to_string())?,
                passphrase: cred.passphrase,
                certificate: cred
                    .certificate_openssh
                    .ok_or_else(|| {
                        "certificate credential is missing OpenSSH certificate".to_string()
                    })?,
            },
            CredentialKind::SshAgent => SshAuthMethod::SshAgent,
            CredentialKind::KeyboardInteractive => SshAuthMethod::KeyboardInteractive,
        }
    } else {
        SshAuthMethod::SshAgent
    };

    Ok(SshTarget {
        hostname: host.hostname.clone(),
        port: host.port,
        username: host.username.clone(),
        auth,
        keepalive_secs: host.keepalive_secs,
        forward_agent: host.forward_agent,
        proxy_url: host.proxy_url.clone(),
    })
}

pub fn build_connect_request_for_host(
    vault: &VaultStore,
    host_id: &str,
    cols: u32,
    rows: u32,
    override_password: Option<String>,
) -> Result<(HostRecord, ConnectRequest), String> {
    let groups = vault.list_groups().map_err(|error| error.to_string())?;
    let target_host = vault.get_host(host_id).map_err(|e| e.to_string())?;
    let (target_host, _) = effective_host(&target_host, &groups);

    let mut visited = HashSet::new();
    visited.insert(target_host.id.clone());

    let mut reversed_hops: Vec<SshTarget> = Vec::new();
    let mut cursor = target_host.jump_host_id.clone();

    while let Some(jump_id) = cursor {
        if !visited.insert(jump_id.clone()) {
            return Err("ProxyJump cycle detected in host configuration".to_string());
        }
        let jump_host = vault.get_host(&jump_id).map_err(|e| e.to_string())?;
        let (jump_host, _) = effective_host(&jump_host, &groups);
        reversed_hops.push(resolve_target(vault, &jump_host, None)?);
        cursor = jump_host.jump_host_id.clone();
    }
    reversed_hops.reverse();

    let target = resolve_target(vault, &target_host, override_password)?;
    let req = ConnectRequest {
        jump_chain: reversed_hops,
        target,
        cols,
        rows,
        startup_command: target_host.startup_command.clone(),
    };
    Ok((target_host, req))
}

fn reqwest_client() -> reqwest::Client {
    reqwest::Client::builder()
        .timeout(std::time::Duration::from_secs(20))
        .build()
        .expect("reqwest client")
}

pub async fn run_sync_register(
    services: Arc<BackendServices>,
    server_url: String,
    email: String,
    master_password: String,
    enable_os_keychain: bool,
) -> Result<PublicSyncStatus, String> {
    let normalized_email = email.trim().to_lowercase();
    let base = server_url.trim_end_matches('/').to_string();

    let (salt, params, wrapped_dek) = {
        let mut vault = services.vault.lock().map_err(|_| "vault lock".to_string())?;
        if !vault.is_initialized().map_err(|e| e.to_string())? {
            vault
                .initialize_vault(&master_password, enable_os_keychain)
                .map_err(|e| e.to_string())?;
        } else if !vault.is_unlocked() {
            // Preserve existing offline local vault if the supplied password unlocks it;
            // refuse to silently wipe un-synced local hosts/keys if a different password is given.
            let prev_account = vault.get_meta_string("account_id").ok().flatten();
            if vault
                .unlock_with_password(&master_password, Some(enable_os_keychain))
                .is_err()
            {
                if prev_account.is_some() {
                    // Switching away from a previously synced server account — safe to re-init cache.
                    vault.reset_local_vault().map_err(|e| e.to_string())?;
                    vault
                        .initialize_vault(&master_password, enable_os_keychain)
                        .map_err(|e| e.to_string())?;
                } else {
                    return Err(
                        "An offline local vault already exists on this device. Unlock it offline first (or enter its master password) so your saved hosts are preserved when creating an account."
                            .to_string(),
                    );
                }
            }
        }
        vault.get_crypto_envelope().map_err(|e| e.to_string())?
    };

    let derived = derive_keys(&master_password, &salt, &params).map_err(|e| e.to_string())?;
    let req = RegisterRequest {
        email: normalized_email,
        auth_key_b64: B64.encode(derived.auth_key.as_bytes()),
        kdf_salt_b64: B64.encode(&salt),
        kdf_params: params,
        wrapped_dek_b64: B64.encode(&wrapped_dek),
    };

    let http = reqwest_client();
    let resp = http
        .post(format!("{base}/v1/auth/register"))
            .header("x-sterm-device", core_sync::protocol::device_label())
        .json(&req)
        .send()
        .await
        .map_err(|e| format!("Cannot reach sync server ({base}): {e}"))?;

    if !resp.status().is_success() {
        let status = resp.status();
        let body = resp.text().await.unwrap_or_default();
        return Err(format!("Registration failed ({status}): {body}"));
    }

    let auth: AuthResponse = resp.json().await.map_err(|e| e.to_string())?;
    {
        let vault = services.vault.lock().map_err(|_| "vault lock".to_string())?;
        let _ = vault.set_meta_string("account_id", &auth.account_id);
        let _ = vault.set_meta_string("account_email", &auth.email);
        let _ = vault.set_meta_string("server_url", &base);
    }

    let session = SyncSessionInfo {
        server_url: base,
        account_id: auth.account_id,
        email: auth.email,
        access_token: auth.access_token,
        last_synced_at: None,
    };

    if enable_os_keychain
        && let Ok(serialized) = serde_json::to_string(&session) {
            let _ = keychain::store_sync_secret(&serialized);
        }

    let mut guard = services
        .sync_session
        .lock()
        .map_err(|_| "sync lock".to_string())?;
    *guard = Some(session);
    Ok(PublicSyncStatus::from_session(&guard))
}

pub async fn run_sync_login(
    services: Arc<BackendServices>,
    server_url: String,
    email: String,
    master_password: String,
    enable_os_keychain: bool,
) -> Result<PublicSyncStatus, String> {
    let normalized_email = email.trim().to_lowercase();
    let http = reqwest_client();
    let base = server_url.trim_end_matches('/').to_string();

    let salt_resp = http
        .post(format!("{base}/v1/auth/salt"))
        .json(&SaltRequest {
            email: normalized_email.clone(),
        })
        .send()
        .await
        .map_err(|e| format!("Cannot reach sync server ({base}): {e}"))?;

    if !salt_resp.status().is_success() {
        return Err(format!("Server salt lookup failed ({})", salt_resp.status()));
    }

    let salt_info: SaltResponse = salt_resp.json().await.map_err(|e| e.to_string())?;
    let salt = B64
        .decode(&salt_info.kdf_salt_b64)
        .map_err(|e| e.to_string())?;
    let derived =
        derive_keys(&master_password, &salt, &salt_info.kdf_params).map_err(|e| e.to_string())?;

    let login_resp = http
        .post(format!("{base}/v1/auth/login"))
            .header("x-sterm-device", core_sync::protocol::device_label())
        .json(&LoginRequest {
            email: normalized_email,
            auth_key_b64: B64.encode(derived.auth_key.as_bytes()),
        })
        .send()
        .await
        .map_err(|e| format!("Cannot reach sync server ({base}): {e}"))?;

    if !login_resp.status().is_success() {
        let status = login_resp.status();
        let body = login_resp.text().await.unwrap_or_default();
        return Err(format!("Sign in failed ({status}): {body}"));
    }

    let auth: AuthResponse = login_resp.json().await.map_err(|e| e.to_string())?;
    let wrapped_dek = B64
        .decode(&auth.wrapped_dek_b64)
        .map_err(|e| e.to_string())?;

    {
        let mut vault = services.vault.lock().map_err(|_| "vault lock".to_string())?;
        let previous_account = vault.get_meta_string("account_id").ok().flatten();
        if previous_account.is_none()
            && vault.is_initialized().map_err(|e| e.to_string())?
            && !vault.is_unlocked()
        {
            vault
                .unlock_with_password(&master_password, None)
                .map_err(|_| {
                    "Unlock the offline vault before signing in so its saved items can be merged."
                        .to_string()
                })?;
        }
        if previous_account
            .as_ref()
            .is_some_and(|id| id != &auth.account_id)
        {
            vault.reset_local_vault().map_err(|e| e.to_string())?;
        }
        vault
            .adopt_remote_vault_envelope(
                &salt,
                &auth.kdf_params,
                &wrapped_dek,
                &master_password,
                enable_os_keychain,
            )
            .map_err(|e| e.to_string())?;
        let _ = vault.set_meta_string("account_id", &auth.account_id);
        let _ = vault.set_meta_string("account_email", &auth.email);
        let _ = vault.set_meta_string("server_url", &base);
    }

    let session = SyncSessionInfo {
        server_url: base,
        account_id: auth.account_id,
        email: auth.email,
        access_token: auth.access_token,
        last_synced_at: None,
    };

    if enable_os_keychain
        && let Ok(serialized) = serde_json::to_string(&session) {
            let _ = keychain::store_sync_secret(&serialized);
        }

    let mut guard = services
        .sync_session
        .lock()
        .map_err(|_| "sync lock".to_string())?;
    *guard = Some(session);
    Ok(PublicSyncStatus::from_session(&guard))
}

pub async fn run_sync_now(
    services: Arc<BackendServices>,
    strategy: crate::operations::ConflictStrategy,
) -> Result<(PublicSyncStatus, SyncRunReport), String> {
    for _ in 0..2 {
        if let Some(result) = sync_pass(&services, strategy).await? {
            return Ok(result);
        }
    }
    Err("Another device is editing the same items. Sync again to review its changes.".into())
}

async fn sync_pass(
    services: &BackendServices,
    strategy: crate::operations::ConflictStrategy,
) -> Result<Option<(PublicSyncStatus, SyncRunReport)>, String> {
    let session = {
        let guard = services
            .sync_session
            .lock()
            .map_err(|_| "sync lock".to_string())?;
        guard.clone().ok_or_else(|| "not signed in".to_string())?
    };

    let cursor = {
        let vault = services
            .vault
            .lock()
            .map_err(|_| "vault lock".to_string())?;
        vault.get_sync_cursor().map_err(|e| e.to_string())?
    };

    let http = reqwest_client();
    let base = session.server_url.trim_end_matches('/');

    let pull_resp = http
        .get(format!("{base}/v1/sync/changes?since={cursor}"))
        .bearer_auth(&session.access_token)
        .send()
        .await
        .map_err(|e| e.to_string())?;
    if !pull_resp.status().is_success() {
        return Err(format!("sync pull failed ({})", pull_resp.status()));
    }
    let pull_data: SyncPullResponse = pull_resp.json().await.map_err(|e| e.to_string())?;

    use crate::operations::{ConflictRow, ConflictStrategy};
    let lock_vault = || {
        let vault = services
            .vault
            .lock()
            .map_err(|_| "vault lock".to_string())?;
        let signed_in = services
            .sync_session
            .lock()
            .map_err(|_| "sync lock".to_string())?;
        if !vault.is_unlocked()
            || !signed_in
                .as_ref()
                .is_some_and(|s| s.access_token == session.access_token)
        {
            return Err("The vault or sync session changed.".to_string());
        }
        Ok(vault)
    };
    let mut reviewed = None;
    let mut choices = HashMap::new();
    if strategy == ConflictStrategy::Review {
        let (dirty, rows) = {
            let vault = lock_vault()?;
            let dirty = vault.list_dirty_envelopes().map_err(|e| e.to_string())?;
            let lookup: HashMap<_, _> = dirty.iter().map(|e| (&e.id, e)).collect();
            let mut rows = Vec::new();
            for remote in &pull_data.items {
                if let Some(local) = lookup.get(&remote.id)
                    && local.sync_revision < remote.sync_revision
                {
                    rows.push(ConflictRow {
                        id: remote.id.clone(),
                        kind: remote.entity_type.clone(),
                        fields: vault
                            .changed_fields(local, remote)
                            .map_err(|e| e.to_string())?,
                        local_time: local.updated_at,
                        remote_time: remote.updated_at,
                        local_deleted: local.deleted_at.is_some(),
                        remote_deleted: remote.deleted_at.is_some(),
                        keep_local: None,
                    });
                }
            }
            (dirty, rows)
        };
        if !rows.is_empty() {
            let (answer, mut receiver) = mpsc::channel(1);
            services
                .ui_tx
                .send(UiEvent::ReviewConflicts(
                    rows,
                    answer,
                    session.account_id.clone(),
                ))
                .map_err(|_| "Sync review closed".to_string())?;
            choices = receiver
                .recv()
                .await
                .ok_or_else(|| "Conflict review deferred. Sync again to review.".to_string())?;
        }
        reviewed = Some(dirty);
    }
    let (apply_res, dirty) = {
        let vault = lock_vault()?;
        if let Some(reviewed) = reviewed
            && reviewed != vault.list_dirty_envelopes().map_err(|e| e.to_string())?
        {
            return Err("Local items changed during conflict review. Sync again to review the current versions.".into());
        }
        let apply = vault
            .apply_remote_with(&pull_data.items, |id, local, remote| match strategy {
                ConflictStrategy::Latest => local > remote,
                ConflictStrategy::Local => true,
                ConflictStrategy::Remote => false,
                ConflictStrategy::Review => choices.get(id).copied().unwrap_or(local > remote),
            })
            .map_err(|e| e.to_string())?;
        let dirty = vault.list_dirty_envelopes().map_err(|e| e.to_string())?;
        (apply, dirty)
    };

    let latest_seq = pull_data.server_seq.max(cursor);
    let mut pushed = 0usize;

    if !dirty.is_empty() {
        let push_resp = http
            .post(format!("{base}/v1/sync/push"))
            .bearer_auth(&session.access_token)
            .json(&SyncPushRequest {
                items: dirty.clone(),
            })
            .send()
            .await
            .map_err(|e| e.to_string())?;
        if push_resp.status() == reqwest::StatusCode::CONFLICT {
            return Ok(None);
        }
        if !push_resp.status().is_success() {
            return Err(format!("sync push failed ({})", push_resp.status()));
        }
        let push_data: SyncPushResponse = push_resp.json().await.map_err(|e| e.to_string())?;
        let acks: Vec<(String, i64)> = push_data
            .synced
            .iter()
            .map(|a| (a.id.clone(), a.sync_revision))
            .collect();
        pushed = acks.len();

        let vault = lock_vault()?;
        vault
            .acknowledge_push(&dirty, &acks)
            .map_err(|e| e.to_string())?;
        // A concurrent peer may have pushed since the pull. Only advance past changes we read.
    }

    {
        let vault = lock_vault()?;
        vault
            .set_sync_cursor(latest_seq)
            .map_err(|e| e.to_string())?;
    }

    let synced_at = chrono::Utc::now().timestamp_millis();
    let status = {
        let mut guard = services
            .sync_session
            .lock()
            .map_err(|_| "sync lock".to_string())?;
        if let Some(ref mut info) = *guard
            && info.access_token == session.access_token
        {
            info.last_synced_at = Some(synced_at);
            refresh_remembered_session(&session.access_token, info);
        }
        PublicSyncStatus::from_session(&guard)
    };

    Ok(Some((
        status,
        SyncRunReport {
            pulled: apply_res.applied,
            pushed,
            conflicts: apply_res.conflicts,
            server_seq: latest_seq,
            synced_at,
        },
    )))
}

/// Refresh only a session the user previously chose to save in the OS keychain.
fn refresh_remembered_session(previous_token: &str, updated: &SyncSessionInfo) {
    let remembered = keychain::load_sync_secret().ok().flatten()
        .and_then(|value| serde_json::from_str::<SyncSessionInfo>(&value).ok());
    if remembered.is_some_and(|session| session.access_token == previous_token)
        && let Ok(serialized) = serde_json::to_string(updated)
    {
        let _ = keychain::store_sync_secret(&serialized);
    }
}

pub async fn run_sync_change_password(
    services: Arc<BackendServices>,
    current_password: String,
    new_password: String,
) -> Result<PublicSyncStatus, String> {
    let session = {
        let guard = services
            .sync_session
            .lock()
            .map_err(|_| "sync lock".to_string())?;
        guard.clone().ok_or_else(|| "not signed in".to_string())?
    };

    let (old_salt, old_params, old_wrapped_dek) = {
        let vault = services.vault.lock().map_err(|_| "vault lock".to_string())?;
        vault.get_crypto_envelope().map_err(|e| e.to_string())?
    };

    let old_derived =
        derive_keys(&current_password, &old_salt, &old_params).map_err(|e| e.to_string())?;
    let dek = unwrap_dek(&old_derived.vault_key, &old_wrapped_dek)
        .map_err(|_| "Current password is incorrect.".to_string())?;

    let new_salt = generate_salt();
    let new_params = KdfParams::default();
    let new_derived =
        derive_keys(&new_password, &new_salt, &new_params).map_err(|e| e.to_string())?;
    let new_wrapped_dek = wrap_dek(&new_derived.vault_key, &dek).map_err(|e| e.to_string())?;

    let http = reqwest_client();
    let base = session.server_url.trim_end_matches('/');
    let resp = http
        .post(format!("{base}/v1/account/change-password"))
        .bearer_auth(&session.access_token)
        .json(&ChangePasswordRequest {
            current_auth_key_b64: B64.encode(old_derived.auth_key.as_bytes()),
            new_auth_key_b64: B64.encode(new_derived.auth_key.as_bytes()),
            new_kdf_salt_b64: B64.encode(new_salt),
            new_kdf_params: new_params.clone(),
            new_wrapped_dek_b64: B64.encode(&new_wrapped_dek),
        })
        .send()
        .await
        .map_err(|e| e.to_string())?;

    if !resp.status().is_success() {
        let status = resp.status();
        let body = resp.text().await.unwrap_or_default();
        return Err(format!("Password change failed ({status}): {body}"));
    }

    let auth: AuthResponse = resp.json().await.map_err(|e| e.to_string())?;

    {
        let mut vault = services.vault.lock().map_err(|_| "vault lock".to_string())?;
        vault
            .apply_rekeyed_envelope(
                &new_salt,
                &new_params,
                &new_wrapped_dek,
                &new_derived.vault_key,
            )
            .map_err(|e| e.to_string())?;
    }

    let updated = SyncSessionInfo {
        server_url: session.server_url,
        account_id: auth.account_id,
        email: auth.email,
        access_token: auth.access_token,
        last_synced_at: session.last_synced_at,
    };

    refresh_remembered_session(&session.access_token, &updated);

    let mut guard = services
        .sync_session
        .lock()
        .map_err(|_| "sync lock".to_string())?;
    *guard = Some(updated);
    Ok(PublicSyncStatus::from_session(&guard))
}

pub async fn run_sync_delete_account(
    services: Arc<BackendServices>,
    current_password: String,
) -> Result<(), String> {
    let session = {
        let guard = services
            .sync_session
            .lock()
            .map_err(|_| "sync lock".to_string())?;
        guard.clone().ok_or_else(|| "not signed in".to_string())?
    };

    let (salt, params, _) = {
        let vault = services.vault.lock().map_err(|_| "vault lock".to_string())?;
        vault.get_crypto_envelope().map_err(|e| e.to_string())?
    };

    let derived = derive_keys(&current_password, &salt, &params).map_err(|e| e.to_string())?;
    let http = reqwest_client();
    let base = session.server_url.trim_end_matches('/');

    let resp = http
        .delete(format!("{base}/v1/account"))
        .bearer_auth(&session.access_token)
        .json(&DeleteAccountRequest {
            current_auth_key_b64: B64.encode(derived.auth_key.as_bytes()),
        })
        .send()
        .await
        .map_err(|e| e.to_string())?;

    if !resp.status().is_success() {
        let status = resp.status();
        let body = resp.text().await.unwrap_or_default();
        return Err(format!("Account deletion failed ({status}): {body}"));
    }

    let _ = keychain::clear_sync_secret();
    {
        let vault = services.vault.lock().map_err(|_| "vault lock".to_string())?;
        vault.detach_sync_account().map_err(|e| e.to_string())?;
    }
    let mut guard = services
        .sync_session
        .lock()
        .map_err(|_| "sync lock".to_string())?;
    *guard = None;
    Ok(())
}

/// Builds a safe, idempotent POSIX shell command to deploy an OpenSSH public key to
/// `~/.ssh/authorized_keys` (1-click `ssh-copy-id`), with single-quote shell escaping.
pub fn build_ssh_copy_id_command(public_key: &str) -> String {
    let trimmed = public_key.trim().replace(['\r', '\n'], "");
    let escaped = trimmed.replace('\'', "'\"'\"'");
    format!(
        "mkdir -p ~/.ssh && chmod 700 ~/.ssh && touch ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys && (grep -qxF '{escaped}' ~/.ssh/authorized_keys || printf '%s\\n' '{escaped}' >> ~/.ssh/authorized_keys)"
    )
}

/// Prompts the OS native biometric / user-presence verifier (Windows Hello on Windows,
/// Touch ID / LocalAuthentication on macOS) before releasing the OS Keychain vault key.
pub fn verify_os_biometric(reason: &str) -> Result<bool, String> {
    #[cfg(windows)]
    {
        let safe_reason = reason.replace('\'', "''");
        let ps_script = format!(
            "Add-Type -AssemblyName System.Runtime.WindowsRuntime; \
             $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {{ $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' }})[0]; \
             Function Await($op, $resType) {{ $t = $asTaskGeneric.MakeGenericMethod($resType).Invoke($null, @($op)); $t.Wait(); $t.Result }}; \
             [Windows.Security.Credentials.UI.UserConsentVerifier,Windows.Security.Credentials.UI,ContentType=WindowsRuntime] | Out-Null; \
             $res = Await ([Windows.Security.Credentials.UI.UserConsentVerifier]::RequestVerificationAsync('{safe_reason}')) ([Windows.Security.Credentials.UI.UserConsentVerificationResult]); \
             Write-Output $res"
        );
        let out = std::process::Command::new("powershell.exe")
            .args(["-NoProfile", "-NonInteractive", "-Command", &ps_script])
            .output()
            .map_err(|e| format!("Windows Hello invocation failed: {e}"))?;
        let stdout = String::from_utf8_lossy(&out.stdout).trim().to_string();
        if stdout.contains("Verified") {
            Ok(true)
        } else if stdout.contains("Canceled") {
            Ok(false)
        } else {
            Err(format!("Windows Hello unavailable or declined ({stdout})"))
        }
    }

    #[cfg(target_os = "macos")]
    {
        let safe_reason = reason.replace('"', "\\\"");
        let swift_code = format!(
            "import LocalAuthentication; import Foundation; \
             let ctx = LAContext(); var err: NSError?; \
             if ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) {{ \
               let sem = DispatchSemaphore(value: 0); var ok = false; \
               ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: \"{safe_reason}\") {{ s, _ in ok = s; sem.signal() }}; \
               sem.wait(); print(ok ? \"VERIFIED\" : \"DECLINED\") \
             }} else {{ print(\"UNAVAILABLE\") }}"
        );
        let out = std::process::Command::new("swift")
            .args(["-e", &swift_code])
            .output()
            .map_err(|e| format!("macOS Touch ID check failed: {e}"))?;
        let stdout = String::from_utf8_lossy(&out.stdout).trim().to_string();
        if stdout.contains("VERIFIED") {
            Ok(true)
        } else if stdout.contains("DECLINED") {
            Ok(false)
        } else {
            Err("Touch ID / macOS LocalAuthentication unavailable.".into())
        }
    }

    #[cfg(not(any(windows, target_os = "macos")))]
    {
        let _ = reason;
        Err("Biometric unlock is supported on Windows Hello and macOS Touch ID.".into())
    }
}

/// Launches `path` in the user's configured external editor (`$VISUAL` / `$EDITOR` / VS Code / OS default).
pub fn open_file_in_external_editor(path: &std::path::Path) -> Result<(), String> {
    if let Ok(ed) = std::env::var("VISUAL").or_else(|_| std::env::var("EDITOR"))
        && !ed.trim().is_empty()
    {
        let mut parts = ed.split_whitespace();
        if let Some(prog) = parts.next() {
            let mut cmd = std::process::Command::new(prog);
            for arg in parts {
                cmd.arg(arg);
            }
            cmd.arg(path);
            if cmd.spawn().is_ok() {
                return Ok(());
            }
        }
    }

    #[cfg(windows)]
    {
        std::process::Command::new("cmd")
            .args(["/C", "start", "", &path.to_string_lossy()])
            .spawn()
            .map_err(|e| format!("Failed to open external editor: {e}"))?;
        Ok(())
    }

    #[cfg(target_os = "macos")]
    {
        std::process::Command::new("open")
            .arg(path)
            .spawn()
            .map_err(|e| format!("Failed to open external editor: {e}"))?;
        Ok(())
    }

    #[cfg(not(any(windows, target_os = "macos")))]
    {
        std::process::Command::new("xdg-open")
            .arg(path)
            .spawn()
            .map_err(|e| format!("Failed to open external editor: {e}"))?;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::{build_ssh_copy_id_command, is_ssh_auth_error};
    use core_ssh::SshError;

    #[test]
    fn ssh_copy_id_command_escapes_quotes_and_sets_strict_perms() {
        let cmd = build_ssh_copy_id_command("ssh-ed25519 AAAAC3Nza user's@host\n");
        assert!(cmd.contains("chmod 700 ~/.ssh"));
        assert!(cmd.contains("chmod 600 ~/.ssh/authorized_keys"));
        assert!(cmd.contains("user'\"'\"'s@host"));
        assert!(!cmd.contains('\n'));
    }

    #[test]
    fn ssh_auth_error_distinguishes_auth_from_network_errors() {
        assert!(is_ssh_auth_error(&SshError::Auth("bad password".into())));
        assert!(!is_ssh_auth_error(&SshError::HostKeyRejected {
            hostname: "example.com".into(),
            port: 22,
        }));
        assert!(!is_ssh_auth_error(&SshError::Connect(
            "connection refused".into()
        )));
    }
}
