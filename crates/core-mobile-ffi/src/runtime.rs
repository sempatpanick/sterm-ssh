use std::collections::HashSet;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, OnceLock};

use core_crypto::{
    keychain::NoopSecretStore,
    ssh_keygen::{inspect_openssh_certificate, inspect_private_key},
};
use core_sftp::manager::SftpManager;
use core_ssh::{
    ConnectionEndpoint, SshError,
    manager::{HostKeyVerifier, SshSessionManager},
    types::{ConnectRequest, SshAuthMethod, SshTarget, TerminalEvent},
};
use core_sync::{client::SyncClient, protocol::SyncSessionInfo};
use core_vault::{
    models::{CredentialKind, CredentialRecord, GroupRecord, HostAuthMode, HostRecord},
    store::VaultStore,
};
use dashmap::DashMap;
use tokio::sync::oneshot;
use uuid::Uuid;

use crate::{
    error::{MobileErrorDto, MobileErrorKind, MobileResult},
    mobile_verifier::{MobileEventSink, MobileHostKeyVerifier},
    types::{
        ActiveKeepAliveCountsDto, CredentialInputDto, PortForwardKindDto, SftpHandleDto,
        SshSessionEventDto, TransferProgressDto, TunnelStatsDto,
    },
};

#[derive(Debug, Default, Clone)]
pub struct TransportRef {
    pub host_id: String,
    pub host_label: String,
    pub has_terminal: bool,
    pub sftp_ids: HashSet<String>,
    pub tunnel_ids: HashSet<String>,
}

impl TransportRef {
    pub fn is_unused(&self) -> bool {
        !self.has_terminal && self.sftp_ids.is_empty() && self.tunnel_ids.is_empty()
    }
}

pub struct MobileRuntime {
    pub tokio_rt: Arc<tokio::runtime::Runtime>,
    pub vault: Arc<Mutex<VaultStore>>,
    pub ssh: Arc<SshSessionManager>,
    pub sftp: Arc<SftpManager>,
    pub sync_client: Arc<SyncClient>,
    pub sync_session: Arc<Mutex<Option<SyncSessionInfo>>>,
    pub pending_host_keys: Arc<DashMap<String, oneshot::Sender<bool>>>,
    pub pending_kbi: Arc<DashMap<String, oneshot::Sender<Option<Vec<String>>>>>,
    pub connection_events: Mutex<Option<Arc<dyn MobileEventSink<SshSessionEventDto>>>>,
    transport_locks: DashMap<String, Arc<tokio::sync::Mutex<()>>>,
    pub transports: Arc<DashMap<String, TransportRef>>,
    pub sftp_to_session: Arc<DashMap<String, String>>,
    pub tunnel_to_session: Arc<DashMap<String, String>>,
}

static GLOBAL_RUNTIME: OnceLock<Arc<MobileRuntime>> = OnceLock::new();

impl MobileRuntime {
    pub fn init_global(
        app_data_dir: &Path,
        local_sftp_root: &Path,
        device_label: &str,
    ) -> MobileResult<Arc<Self>> {
        if let Some(existing) = GLOBAL_RUNTIME.get() {
            return Ok(Arc::clone(existing));
        }

        std::fs::create_dir_all(app_data_dir)
            .map_err(|e| MobileErrorDto::internal(format!("Cannot create app_data_dir: {e}")))?;
        std::fs::create_dir_all(local_sftp_root)
            .map_err(|e| MobileErrorDto::internal(format!("Cannot create local_sftp_root: {e}")))?;

        let db_path = app_data_dir.join("sterm-vault.db");
        let vault = VaultStore::open_with_secret_store(&db_path, Arc::new(NoopSecretStore))?;
        let tokio_rt = tokio::runtime::Builder::new_multi_thread()
            .enable_all()
            .thread_name("sterm-mobile")
            .build()
            .map_err(|e| MobileErrorDto::internal(format!("Tokio runtime init failed: {e}")))?;

        let runtime = Arc::new(Self {
            tokio_rt: Arc::new(tokio_rt),
            vault: Arc::new(Mutex::new(vault)),
            ssh: Arc::new(SshSessionManager::new()),
            sftp: Arc::new(SftpManager::with_local_root(local_sftp_root)),
            sync_client: Arc::new(SyncClient::new().with_device_label(device_label)),
            sync_session: Arc::new(Mutex::new(None)),
            pending_host_keys: Arc::new(DashMap::new()),
            pending_kbi: Arc::new(DashMap::new()),
            connection_events: Mutex::new(None),
            transport_locks: DashMap::new(),
            transports: Arc::new(DashMap::new()),
            sftp_to_session: Arc::new(DashMap::new()),
            tunnel_to_session: Arc::new(DashMap::new()),
        });

        let _ = GLOBAL_RUNTIME.set(Arc::clone(&runtime));
        Ok(GLOBAL_RUNTIME
            .get()
            .cloned()
            .unwrap_or_else(|| Arc::clone(&runtime)))
    }

    pub fn global() -> MobileResult<Arc<Self>> {
        GLOBAL_RUNTIME
            .get()
            .cloned()
            .ok_or_else(MobileErrorDto::runtime_uninitialized)
    }

    /// Isolated fast-KDF runtime for unit and integration tests without touching global state.
    pub fn new_for_tests(local_sftp_root: PathBuf, device_label: &str) -> MobileResult<Arc<Self>> {
        let _ = std::fs::create_dir_all(&local_sftp_root);
        let vault = VaultStore::open_in_memory()?.with_secret_store(Arc::new(NoopSecretStore));
        let tokio_rt = tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .enable_all()
            .build()
            .map_err(|e| MobileErrorDto::internal(e.to_string()))?;

        Ok(Arc::new(Self {
            tokio_rt: Arc::new(tokio_rt),
            vault: Arc::new(Mutex::new(vault)),
            ssh: Arc::new(SshSessionManager::new()),
            sftp: Arc::new(SftpManager::with_local_root(local_sftp_root)),
            sync_client: Arc::new(SyncClient::new().with_device_label(device_label)),
            sync_session: Arc::new(Mutex::new(None)),
            pending_host_keys: Arc::new(DashMap::new()),
            pending_kbi: Arc::new(DashMap::new()),
            connection_events: Mutex::new(None),
            transport_locks: DashMap::new(),
            transports: Arc::new(DashMap::new()),
            sftp_to_session: Arc::new(DashMap::new()),
            tunnel_to_session: Arc::new(DashMap::new()),
        }))
    }

    pub fn verifier(
        &self,
        sink: Option<Arc<dyn MobileEventSink<SshSessionEventDto>>>,
    ) -> Arc<dyn HostKeyVerifier> {
        Arc::new(MobileHostKeyVerifier {
            vault: Arc::clone(&self.vault),
            pending_host_keys: Arc::clone(&self.pending_host_keys),
            pending_kbi: Arc::clone(&self.pending_kbi),
            sink: sink.or_else(|| self.connection_events.lock().unwrap().clone()),
        })
    }

    pub fn resolve_host_key(&self, challenge_id: &str, accept: bool) -> bool {
        if let Some((_, tx)) = self.pending_host_keys.remove(challenge_id) {
            let _ = tx.send(accept);
            true
        } else {
            false
        }
    }

    pub fn resolve_kbi(&self, challenge_id: &str, answers: Option<Vec<String>>) -> bool {
        if let Some((_, tx)) = self.pending_kbi.remove(challenge_id) {
            let _ = tx.send(answers);
            true
        } else {
            false
        }
    }

    pub fn active_counts(&self) -> ActiveKeepAliveCountsDto {
        let mut active_terminals = 0usize;
        let mut active_sftp = 0usize;
        for entry in self.transports.iter() {
            if !self.ssh.is_session_alive(entry.key()) {
                continue;
            }
            if entry.has_terminal {
                active_terminals += 1;
            }
            active_sftp += entry.sftp_ids.len();
        }
        let active_tunnels = self
            .ssh
            .list_tunnels()
            .into_iter()
            .filter(|t| t.running)
            .count();
        ActiveKeepAliveCountsDto {
            active_terminals,
            active_sftp,
            active_tunnels,
        }
    }

    pub fn build_connect_request(
        &self,
        host_id: &str,
        cols: u32,
        rows: u32,
        override_password: Option<String>,
    ) -> MobileResult<(HostRecord, ConnectRequest)> {
        let vault = self
            .vault
            .lock()
            .map_err(|_| MobileErrorDto::internal("Vault mutex poisoned"))?;
        let groups = vault.list_groups()?;
        let raw_host = vault.get_host(host_id)?;
        let target_host = effective_host(&raw_host, &groups);

        let mut visited = HashSet::new();
        visited.insert(target_host.id.clone());

        let mut reversed_hops: Vec<SshTarget> = Vec::new();
        let mut cursor = target_host.jump_host_id.clone();

        while let Some(jump_id) = cursor {
            if !visited.insert(jump_id.clone()) {
                return Err(MobileErrorDto::from(SshError::ProxyJump(
                    "ProxyJump cycle detected in host configuration".into(),
                )));
            }
            let jump_raw = vault.get_host(&jump_id)?;
            let jump_host = effective_host(&jump_raw, &groups);
            reversed_hops.push(resolve_ssh_target(&vault, &jump_host, None)?);
            cursor = jump_host.jump_host_id.clone();
        }
        reversed_hops.reverse();

        let target = resolve_ssh_target(&vault, &target_host, override_password)?;
        let req = ConnectRequest {
            jump_chain: reversed_hops,
            target,
            cols,
            rows,
            startup_command: target_host.startup_command.clone(),
        };
        Ok((target_host, req))
    }

    pub async fn connect_terminal_session(
        self: &Arc<Self>,
        host_id: &str,
        cols: u32,
        rows: u32,
        override_password: Option<String>,
        sink: Arc<dyn MobileEventSink<SshSessionEventDto>>,
    ) -> MobileResult<String> {
        let (host, req) = match self.build_connect_request(host_id, cols, rows, override_password) {
            Ok(request) => request,
            Err(err) => {
                let _ = sink.emit(SshSessionEventDto::Failed {
                    stage: "Connection configuration".into(),
                    endpoint: ConnectionEndpoint::Destination.to_string(),
                    message: err.message.clone(),
                    redacted_report: err.redacted_report.clone().unwrap_or_default(),
                    is_auth_error: false,
                });
                return Err(err);
            }
        };
        let verifier = self.verifier(Some(Arc::clone(&sink)));
        let sink_for_output = Arc::clone(&sink);
        let runtime_watch = Arc::clone(self);
        let session_slot = Arc::new(Mutex::new(String::new()));
        let session_slot_cb = Arc::clone(&session_slot);

        match self
            .ssh
            .connect_shell(req, verifier, move |ev| match ev {
                TerminalEvent::Output { data } => {
                    let _ = sink_for_output.emit(SshSessionEventDto::Output { data });
                }
                TerminalEvent::Closed { reason } => {
                    let sid = session_slot_cb
                        .lock()
                        .ok()
                        .map(|g| g.clone())
                        .unwrap_or_default();
                    let _ = sink_for_output.emit(SshSessionEventDto::Closed { reason });
                    if !sid.is_empty() {
                        let rt = Arc::clone(&runtime_watch);
                        tokio::spawn(async move {
                            rt.release_terminal_ref(&sid).await;
                        });
                    }
                }
                TerminalEvent::Error { message } => {
                    let _ = sink_for_output.emit(SshSessionEventDto::Failed {
                        stage: "SSH channel".into(),
                        endpoint: ConnectionEndpoint::Destination.to_string(),
                        redacted_report:
                            "STerm SSH session error\nEndpoint: Destination\nStage: SSH channel"
                                .to_string(),
                        message,
                        is_auth_error: false,
                    });
                }
            })
            .await
        {
            Ok(session_id) => {
                self.ssh.set_retain_transport(&session_id, true);
                if let Ok(mut guard) = session_slot.lock() {
                    *guard = session_id.clone();
                }
                self.transports.insert(
                    session_id.clone(),
                    TransportRef {
                        host_id: host.id.clone(),
                        host_label: host.label.clone(),
                        has_terminal: true,
                        sftp_ids: HashSet::new(),
                        tunnel_ids: HashSet::new(),
                    },
                );
                if let Ok(vault) = self.vault.lock() {
                    let _ = vault.mark_host_connected(&host.id);
                }
                if !sink.emit(SshSessionEventDto::Connected {
                    session_id: session_id.clone(),
                    host_id: host.id,
                    label: host.label,
                    hostname: host.hostname,
                    port: host.port,
                    username: host.username,
                }) {
                    self.disconnect_terminal(&session_id).await?;
                }
                Ok(session_id)
            }
            Err(ssh_err) => {
                let is_auth_error = matches!(&ssh_err, SshError::Auth(_) | SshError::InvalidKey(_));
                let dto = MobileErrorDto::from(ssh_err);
                let _ = sink.emit(SshSessionEventDto::Failed {
                    stage: dto.stage.clone().unwrap_or_else(|| "SSH handshake".into()),
                    endpoint: dto.endpoint.clone().unwrap_or_else(|| "Destination".into()),
                    message: dto.message.clone(),
                    redacted_report: dto.redacted_report.clone().unwrap_or_default(),
                    is_auth_error,
                });
                Err(dto)
            }
        }
    }

    fn transport_lock(&self, host_id: &str) -> Arc<tokio::sync::Mutex<()>> {
        Arc::clone(
            self.transport_locks
                .entry(host_id.to_owned())
                .or_default()
                .value(),
        )
    }

    fn session_host_id(&self, session_id: &str) -> Option<String> {
        self.transports
            .get(session_id)
            .map(|entry| entry.host_id.clone())
    }

    pub async fn disconnect_terminal(&self, session_id: &str) -> MobileResult<()> {
        let _ = self.ssh.close_shell_channel(session_id).await;
        self.release_terminal_ref(session_id).await;
        Ok(())
    }

    async fn release_terminal_ref(&self, session_id: &str) {
        let Some(host_id) = self.session_host_id(session_id) else {
            return;
        };
        let lock = self.transport_lock(&host_id);
        let _guard = lock.lock().await;
        let should_close = if let Some(mut entry) = self.transports.get_mut(session_id) {
            entry.has_terminal = false;
            entry.is_unused()
        } else {
            true
        };
        if should_close {
            self.transports.remove(session_id);
            let _ = self.ssh.close_session(session_id).await;
        }
    }

    /// Reuses an existing healthy SSH transport for `host_id` or establishes a new transport-only connection.
    async fn ensure_transport_for_host(
        &self,
        host_id: &str,
        sink: Option<Arc<dyn MobileEventSink<SshSessionEventDto>>>,
    ) -> MobileResult<(String, String)> {
        for entry in self.transports.iter() {
            if entry.host_id == host_id && self.ssh.is_session_alive(entry.key()) {
                return Ok((entry.key().clone(), entry.host_label.clone()));
            }
        }
        let (host, req) = self.build_connect_request(host_id, 80, 24, None)?;
        let verifier = self.verifier(sink);
        let session_id = self.ssh.connect_transport_only(req, verifier).await?;
        self.transports.insert(
            session_id.clone(),
            TransportRef {
                host_id: host.id.clone(),
                host_label: host.label.clone(),
                has_terminal: false,
                sftp_ids: HashSet::new(),
                tunnel_ids: HashSet::new(),
            },
        );
        if let Ok(vault) = self.vault.lock() {
            let _ = vault.mark_host_connected(&host.id);
        }
        Ok((session_id, host.label))
    }

    pub async fn open_sftp_on_session(&self, session_id: &str) -> MobileResult<SftpHandleDto> {
        let host_id = self.session_host_id(session_id).ok_or_else(|| {
            MobileErrorDto::new(MobileErrorKind::NotFound, "SSH session is closed")
        })?;
        let lock = self.transport_lock(&host_id);
        let _guard = lock.lock().await;
        self.attach_sftp(session_id).await
    }

    async fn attach_sftp(&self, session_id: &str) -> MobileResult<SftpHandleDto> {
        let (host_id, host_label) = self
            .transports
            .get(session_id)
            .map(|t| (t.host_id.clone(), t.host_label.clone()))
            .ok_or_else(|| {
                MobileErrorDto::new(
                    MobileErrorKind::NotFound,
                    format!("Active SSH session '{session_id}' was not found."),
                )
            })?;
        let remote_cwd = self.sftp.attach_to_ssh(&self.ssh, session_id).await?;
        let sftp_id = Uuid::now_v7().to_string();
        if let Some(mut entry) = self.transports.get_mut(session_id) {
            entry.sftp_ids.insert(sftp_id.clone());
        }
        self.sftp_to_session
            .insert(sftp_id.clone(), session_id.to_string());
        Ok(SftpHandleDto {
            sftp_id,
            session_id: session_id.to_string(),
            host_id,
            host_label,
            remote_cwd,
            local_cwd: self.sftp.local_root_dir(),
        })
    }

    pub async fn open_sftp_for_host(&self, host_id: &str) -> MobileResult<SftpHandleDto> {
        let lock = self.transport_lock(host_id);
        let _guard = lock.lock().await;
        let (session_id, _) = self.ensure_transport_for_host(host_id, None).await?;
        match self.attach_sftp(&session_id).await {
            Ok(handle) => Ok(handle),
            Err(err) => {
                let should_close = self
                    .transports
                    .get(&session_id)
                    .map(|t| t.is_unused())
                    .unwrap_or(false);
                if should_close {
                    self.transports.remove(&session_id);
                    let _ = self.ssh.close_session(&session_id).await;
                }
                Err(err)
            }
        }
    }

    pub fn sftp_session_id(&self, sftp_id: &str) -> MobileResult<String> {
        self.sftp_to_session
            .get(sftp_id)
            .map(|v| v.value().clone())
            .ok_or_else(|| {
                MobileErrorDto::new(
                    MobileErrorKind::NotFound,
                    format!("SFTP handle '{sftp_id}' is not open."),
                )
            })
    }

    pub async fn close_sftp_handle(&self, sftp_id: &str) -> MobileResult<()> {
        let Some(session_id) = self.sftp_to_session.get(sftp_id).map(|e| e.value().clone()) else {
            return Ok(());
        };
        let Some(host_id) = self.session_host_id(&session_id) else {
            return Ok(());
        };
        let lock = self.transport_lock(&host_id);
        let _guard = lock.lock().await;
        let Some((_, session_id)) = self.sftp_to_session.remove(sftp_id) else {
            return Ok(());
        };
        let (no_more_sftp, should_close_transport) =
            if let Some(mut entry) = self.transports.get_mut(&session_id) {
                entry.sftp_ids.remove(sftp_id);
                (entry.sftp_ids.is_empty(), entry.is_unused())
            } else {
                (true, false)
            };

        if no_more_sftp {
            self.sftp.close(&session_id).await;
        }
        if should_close_transport {
            self.transports.remove(&session_id);
            let _ = self.ssh.close_session(&session_id).await;
        }
        Ok(())
    }

    pub async fn download_sftp_file(
        &self,
        sftp_id: &str,
        remote_path: &str,
        local_path: &Path,
        sink: Arc<dyn MobileEventSink<TransferProgressDto>>,
    ) -> MobileResult<String> {
        let session_id = self.sftp_session_id(sftp_id)?;
        let transfer_id = self
            .sftp
            .download_file(&session_id, remote_path, local_path, move |progress| {
                let _ = sink.emit(progress.into());
            })
            .await?;
        Ok(transfer_id)
    }

    pub async fn upload_sftp_file(
        &self,
        sftp_id: &str,
        local_path: &Path,
        remote_path: &str,
        sink: Arc<dyn MobileEventSink<TransferProgressDto>>,
    ) -> MobileResult<String> {
        let session_id = self.sftp_session_id(sftp_id)?;
        let transfer_id = self
            .sftp
            .upload_file(&session_id, local_path, remote_path, move |progress| {
                let _ = sink.emit(progress.into());
            })
            .await?;
        Ok(transfer_id)
    }

    pub async fn start_port_tunnel(
        &self,
        host_id: &str,
        kind: PortForwardKindDto,
        bind_address: String,
        bind_port: u16,
        target_host: Option<String>,
        target_port: Option<u16>,
    ) -> MobileResult<TunnelStatsDto> {
        let lock = self.transport_lock(host_id);
        let _guard = lock.lock().await;
        let (session_id, host_label) = self.ensure_transport_for_host(host_id, None).await?;
        let tunnel_id = Uuid::now_v7().to_string();

        let bound_result = match kind {
            PortForwardKindDto::Local => {
                let th = target_host.clone().unwrap_or_else(|| "127.0.0.1".into());
                let tp = target_port.unwrap_or(80);
                self.ssh
                    .start_local_forward(
                        &session_id,
                        tunnel_id.clone(),
                        bind_address.clone(),
                        bind_port,
                        th,
                        tp,
                    )
                    .await
            }
            PortForwardKindDto::Remote => {
                let th = target_host.clone().unwrap_or_else(|| "127.0.0.1".into());
                let tp = target_port.unwrap_or(80);
                self.ssh
                    .start_remote_forward(
                        &session_id,
                        tunnel_id.clone(),
                        bind_address.clone(),
                        bind_port,
                        th,
                        tp,
                    )
                    .await
            }
            PortForwardKindDto::DynamicSocks5 => {
                self.ssh
                    .start_dynamic_socks5(
                        &session_id,
                        tunnel_id.clone(),
                        bind_address.clone(),
                        bind_port,
                    )
                    .await
            }
        };

        match bound_result {
            Ok(actual_port) => {
                if let Some(mut entry) = self.transports.get_mut(&session_id) {
                    entry.tunnel_ids.insert(tunnel_id.clone());
                }
                self.tunnel_to_session
                    .insert(tunnel_id.clone(), session_id.clone());
                Ok(TunnelStatsDto {
                    tunnel_id,
                    session_id,
                    host_id: Some(host_id.to_string()),
                    host_label: Some(host_label),
                    kind,
                    bind_address,
                    bind_port: actual_port,
                    target_host,
                    target_port,
                    active_connections: 0,
                    bytes_tx: 0,
                    bytes_rx: 0,
                    running: true,
                })
            }
            Err(err) => {
                let should_close = self
                    .transports
                    .get(&session_id)
                    .map(|t| t.is_unused())
                    .unwrap_or(false);
                if should_close {
                    self.transports.remove(&session_id);
                    let _ = self.ssh.close_session(&session_id).await;
                }
                Err(err.into())
            }
        }
    }

    pub async fn stop_port_tunnel(&self, tunnel_id: &str) -> MobileResult<()> {
        let Some(session_id) = self
            .tunnel_to_session
            .get(tunnel_id)
            .map(|e| e.value().clone())
        else {
            return Ok(());
        };
        let Some(host_id) = self.session_host_id(&session_id) else {
            return Ok(());
        };
        let lock = self.transport_lock(&host_id);
        let _guard = lock.lock().await;
        self.ssh.stop_tunnel(tunnel_id).await?;
        if let Some((_, session_id)) = self.tunnel_to_session.remove(tunnel_id) {
            let should_close = if let Some(mut entry) = self.transports.get_mut(&session_id) {
                entry.tunnel_ids.remove(tunnel_id);
                entry.is_unused()
            } else {
                false
            };
            if should_close {
                self.transports.remove(&session_id);
                let _ = self.ssh.close_session(&session_id).await;
            }
        }
        Ok(())
    }

    pub fn list_port_tunnels(&self) -> Vec<TunnelStatsDto> {
        self.ssh
            .list_tunnels()
            .into_iter()
            .map(|t| {
                let meta = self
                    .transports
                    .get(&t.session_id)
                    .map(|tr| (tr.host_id.clone(), tr.host_label.clone()));
                let (host_id, host_label) = match meta {
                    Some((hid, hlbl)) => (Some(hid), Some(hlbl)),
                    None => (None, None),
                };
                TunnelStatsDto::from_stats(t, host_id, host_label)
            })
            .collect()
    }
}

pub fn build_validated_credential_record(
    vault: &VaultStore,
    input: CredentialInputDto,
) -> MobileResult<CredentialRecord> {
    let existing = if input.id.is_empty() {
        None
    } else {
        vault.get_credential(&input.id).ok()
    };

    let password = input
        .password
        .or_else(|| existing.as_ref().and_then(|c| c.password.clone()));
    let private_key_pem = input
        .private_key_pem
        .or_else(|| existing.as_ref().and_then(|c| c.private_key_pem.clone()));
    let passphrase = input
        .passphrase
        .or_else(|| existing.as_ref().and_then(|c| c.passphrase.clone()));
    let certificate_openssh = input.certificate_openssh.or_else(|| {
        existing
            .as_ref()
            .and_then(|c| c.certificate_openssh.clone())
    });

    let kind: CredentialKind = input.kind.into();
    let mut public_key_openssh = None;
    let mut fingerprint_sha256 = None;

    if matches!(
        kind,
        CredentialKind::PrivateKey | CredentialKind::Certificate
    ) && let Some(ref pem) = private_key_pem
        && !pem.trim().is_empty()
    {
        let (pk, fp) = inspect_private_key(pem, passphrase.as_deref())?;
        public_key_openssh = Some(pk);
        fingerprint_sha256 = Some(fp);
    }

    if kind == CredentialKind::Certificate {
        let cert_str = certificate_openssh
            .as_deref()
            .filter(|s| !s.trim().is_empty())
            .ok_or_else(|| {
                MobileErrorDto::new(
                    MobileErrorKind::Crypto,
                    "OpenSSH certificate content is required.",
                )
            })?;
        let cert_fp = inspect_openssh_certificate(cert_str)?;
        if fingerprint_sha256.is_none() {
            fingerprint_sha256 = Some(cert_fp);
        }
    }

    Ok(CredentialRecord {
        id: input.id,
        label: input.label,
        kind,
        username: input.username,
        password,
        private_key_pem,
        passphrase,
        certificate_openssh,
        public_key_openssh,
        fingerprint_sha256,
        updated_at: 0,
    })
}

pub fn effective_host(host: &HostRecord, groups: &[GroupRecord]) -> HostRecord {
    let mut host = host.clone();
    let mut next_group = host.group_id.clone();
    let mut seen = HashSet::new();
    while let Some(group) = next_group
        .filter(|id| seen.insert(id.clone()))
        .and_then(|id| groups.iter().find(|g| g.id == id))
    {
        if host.credential_id.is_none() {
            host.credential_id = group.default_credential_id.clone();
        }
        if host.jump_host_id.is_none() {
            host.jump_host_id = group.defaults.jump_host_id.clone();
        }
        if host.proxy_url.is_none() {
            host.proxy_url = group.defaults.proxy_url.clone();
        }
        if host.terminal_theme.is_none() {
            host.terminal_theme = group.defaults.terminal_theme.clone();
        }
        if host.username.trim().is_empty()
            && let Some(user) = group
                .default_username
                .as_ref()
                .filter(|u| !u.trim().is_empty())
        {
            host.username.clone_from(user);
        }
        if host.inherit_keepalive
            && let Some(secs) = group.defaults.keepalive_secs
        {
            host.keepalive_secs = secs;
            host.inherit_keepalive = false;
        }
        if host.log_highlights.is_empty() && !group.defaults.log_highlights.is_empty() {
            host.log_highlights
                .clone_from(&group.defaults.log_highlights);
        }
        next_group = group.parent_id.clone();
    }
    host
}

fn resolve_ssh_target(
    vault: &VaultStore,
    host: &HostRecord,
    override_password: Option<String>,
) -> MobileResult<SshTarget> {
    let auth = if let Some(pw) = override_password.filter(|s| !s.is_empty()) {
        SshAuthMethod::Password { password: pw }
    } else if host.auth_mode == HostAuthMode::SshAgent {
        SshAuthMethod::SshAgent
    } else if host.auth_mode == HostAuthMode::KeyboardInteractive {
        SshAuthMethod::KeyboardInteractive
    } else if let Some(ref cred_id) = host.credential_id {
        let cred = vault.get_credential(cred_id)?;
        match cred.kind {
            CredentialKind::Password => SshAuthMethod::Password {
                password: cred.password.unwrap_or_default(),
            },
            CredentialKind::PrivateKey => SshAuthMethod::PrivateKey {
                pem: cred.private_key_pem.ok_or_else(|| {
                    MobileErrorDto::from(SshError::InvalidKey(
                        "Credential is missing private key PEM".into(),
                    ))
                })?,
                passphrase: cred.passphrase,
            },
            CredentialKind::Certificate => SshAuthMethod::Certificate {
                pem: cred.private_key_pem.ok_or_else(|| {
                    MobileErrorDto::from(SshError::InvalidKey(
                        "Certificate credential is missing private key PEM".into(),
                    ))
                })?,
                passphrase: cred.passphrase,
                certificate: cred.certificate_openssh.ok_or_else(|| {
                    MobileErrorDto::from(SshError::InvalidKey(
                        "Certificate credential is missing OpenSSH certificate".into(),
                    ))
                })?,
            },
            CredentialKind::SshAgent => SshAuthMethod::SshAgent,
            CredentialKind::KeyboardInteractive => SshAuthMethod::KeyboardInteractive,
        }
    } else {
        SshAuthMethod::KeyboardInteractive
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
