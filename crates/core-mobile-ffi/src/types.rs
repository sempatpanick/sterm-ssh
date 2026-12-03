use core_crypto::ssh_keygen::GeneratedKeypair;
use core_sftp::types::{FileEntry, TransferDirection, TransferProgress, TransferStatus};
use core_ssh::types::{
    HostKeyChallenge, HostKeyStatus, KeyboardInteractiveChallenge, KeyboardInteractivePrompt,
    TunnelKind, TunnelStats,
};
use core_sync::protocol::{AccountProfile, PeerDevice, SyncRunReport, SyncSessionInfo};
use core_vault::{
    backup::BackupImportReport,
    models::{
        CommandRecord, CredentialKind, CredentialSummary, GroupDefaults, GroupRecord, HostAuthMode,
        HostRecord, KnownHostRecord, PortForwardKind, PortForwardRecord, VaultSnapshot,
        VaultStatus,
    },
};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum HostAuthModeDto {
    Credential,
    SshAgent,
    KeyboardInteractive,
}

impl From<HostAuthMode> for HostAuthModeDto {
    fn from(value: HostAuthMode) -> Self {
        match value {
            HostAuthMode::Credential => Self::Credential,
            HostAuthMode::SshAgent => Self::SshAgent,
            HostAuthMode::KeyboardInteractive => Self::KeyboardInteractive,
        }
    }
}

impl From<HostAuthModeDto> for HostAuthMode {
    fn from(value: HostAuthModeDto) -> Self {
        match value {
            HostAuthModeDto::Credential => Self::Credential,
            HostAuthModeDto::SshAgent => Self::SshAgent,
            HostAuthModeDto::KeyboardInteractive => Self::KeyboardInteractive,
        }
    }
}

/// Lossless mobile FFI representation of `HostRecord` preserving every desktop sync field.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HostDto {
    pub id: String,
    pub label: String,
    pub hostname: String,
    pub port: u16,
    pub username: String,
    pub group_id: Option<String>,
    pub tags: Vec<String>,
    pub credential_id: Option<String>,
    pub jump_host_id: Option<String>,
    pub terminal_theme: Option<String>,
    pub keepalive_secs: u32,
    pub inherit_keepalive: bool,
    pub log_highlights: Vec<String>,
    pub startup_command: Option<String>,
    pub notes: Option<String>,
    pub auth_mode: HostAuthModeDto,
    pub forward_agent: bool,
    pub proxy_url: Option<String>,
    pub favorite: bool,
    pub last_connected_at: Option<i64>,
    pub updated_at: i64,
}

impl From<HostRecord> for HostDto {
    fn from(h: HostRecord) -> Self {
        Self {
            id: h.id,
            label: h.label,
            hostname: h.hostname,
            port: h.port,
            username: h.username,
            group_id: h.group_id,
            tags: h.tags,
            credential_id: h.credential_id,
            jump_host_id: h.jump_host_id,
            terminal_theme: h.terminal_theme,
            keepalive_secs: h.keepalive_secs,
            inherit_keepalive: h.inherit_keepalive,
            log_highlights: h.log_highlights,
            startup_command: h.startup_command,
            notes: h.notes,
            auth_mode: h.auth_mode.into(),
            forward_agent: h.forward_agent,
            proxy_url: h.proxy_url,
            favorite: h.favorite,
            last_connected_at: h.last_connected_at,
            updated_at: h.updated_at,
        }
    }
}

impl From<HostDto> for HostRecord {
    fn from(h: HostDto) -> Self {
        Self {
            id: h.id,
            label: h.label,
            hostname: h.hostname,
            port: h.port,
            username: h.username,
            group_id: h.group_id,
            tags: h.tags,
            credential_id: h.credential_id,
            jump_host_id: h.jump_host_id,
            terminal_theme: h.terminal_theme,
            keepalive_secs: h.keepalive_secs,
            inherit_keepalive: h.inherit_keepalive,
            log_highlights: h.log_highlights,
            startup_command: h.startup_command,
            notes: h.notes,
            auth_mode: h.auth_mode.into(),
            forward_agent: h.forward_agent,
            proxy_url: h.proxy_url,
            favorite: h.favorite,
            last_connected_at: h.last_connected_at,
            updated_at: h.updated_at,
        }
    }
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct GroupDefaultsDto {
    pub jump_host_id: Option<String>,
    pub proxy_url: Option<String>,
    pub terminal_theme: Option<String>,
    pub keepalive_secs: Option<u32>,
    pub log_highlights: Vec<String>,
}

impl From<GroupDefaults> for GroupDefaultsDto {
    fn from(d: GroupDefaults) -> Self {
        Self {
            jump_host_id: d.jump_host_id,
            proxy_url: d.proxy_url,
            terminal_theme: d.terminal_theme,
            keepalive_secs: d.keepalive_secs,
            log_highlights: d.log_highlights,
        }
    }
}

impl From<GroupDefaultsDto> for GroupDefaults {
    fn from(d: GroupDefaultsDto) -> Self {
        Self {
            jump_host_id: d.jump_host_id,
            proxy_url: d.proxy_url,
            terminal_theme: d.terminal_theme,
            keepalive_secs: d.keepalive_secs,
            log_highlights: d.log_highlights,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct GroupDto {
    pub id: String,
    pub name: String,
    pub parent_id: Option<String>,
    pub color: Option<String>,
    pub default_username: Option<String>,
    pub default_credential_id: Option<String>,
    pub defaults: GroupDefaultsDto,
    pub updated_at: i64,
}

impl From<GroupRecord> for GroupDto {
    fn from(g: GroupRecord) -> Self {
        Self {
            id: g.id,
            name: g.name,
            parent_id: g.parent_id,
            color: g.color,
            default_username: g.default_username,
            default_credential_id: g.default_credential_id,
            defaults: g.defaults.into(),
            updated_at: g.updated_at,
        }
    }
}

impl From<GroupDto> for GroupRecord {
    fn from(g: GroupDto) -> Self {
        Self {
            id: g.id,
            name: g.name,
            parent_id: g.parent_id,
            color: g.color,
            default_username: g.default_username,
            default_credential_id: g.default_credential_id,
            defaults: g.defaults.into(),
            updated_at: g.updated_at,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum CredentialKindDto {
    Password,
    PrivateKey,
    Certificate,
    SshAgent,
    KeyboardInteractive,
}

impl From<CredentialKind> for CredentialKindDto {
    fn from(k: CredentialKind) -> Self {
        match k {
            CredentialKind::Password => Self::Password,
            CredentialKind::PrivateKey => Self::PrivateKey,
            CredentialKind::Certificate => Self::Certificate,
            CredentialKind::SshAgent => Self::SshAgent,
            CredentialKind::KeyboardInteractive => Self::KeyboardInteractive,
        }
    }
}

impl From<CredentialKindDto> for CredentialKind {
    fn from(k: CredentialKindDto) -> Self {
        match k {
            CredentialKindDto::Password => Self::Password,
            CredentialKindDto::PrivateKey => Self::PrivateKey,
            CredentialKindDto::Certificate => Self::Certificate,
            CredentialKindDto::SshAgent => Self::SshAgent,
            CredentialKindDto::KeyboardInteractive => Self::KeyboardInteractive,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CredentialInputDto {
    pub id: String,
    pub label: String,
    pub kind: CredentialKindDto,
    pub username: Option<String>,
    pub password: Option<String>,
    pub private_key_pem: Option<String>,
    pub passphrase: Option<String>,
    pub certificate_openssh: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CredentialSummaryDto {
    pub id: String,
    pub label: String,
    pub kind: CredentialKindDto,
    pub username: Option<String>,
    pub has_passphrase: bool,
    pub has_certificate: bool,
    pub public_key_openssh: Option<String>,
    pub fingerprint_sha256: Option<String>,
    pub updated_at: i64,
}

impl From<CredentialSummary> for CredentialSummaryDto {
    fn from(c: CredentialSummary) -> Self {
        Self {
            id: c.id,
            label: c.label,
            kind: c.kind.into(),
            username: c.username,
            has_passphrase: c.has_passphrase,
            has_certificate: c.has_certificate,
            public_key_openssh: c.public_key_openssh,
            fingerprint_sha256: c.fingerprint_sha256,
            updated_at: c.updated_at,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct GeneratedKeypairDto {
    pub algorithm: String,
    pub private_key_openssh: String,
    pub public_key_openssh: String,
    pub fingerprint_sha256: String,
}

impl From<GeneratedKeypair> for GeneratedKeypairDto {
    fn from(k: GeneratedKeypair) -> Self {
        Self {
            algorithm: k.algorithm,
            private_key_openssh: k.private_key_openssh,
            public_key_openssh: k.public_key_openssh,
            fingerprint_sha256: k.fingerprint_sha256,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct KnownHostDto {
    pub id: String,
    pub hostname: String,
    pub port: u16,
    pub key_algorithm: String,
    pub fingerprint_sha256: String,
    pub public_key_b64: String,
    pub trusted_at: i64,
}

impl From<KnownHostRecord> for KnownHostDto {
    fn from(k: KnownHostRecord) -> Self {
        Self {
            id: k.id,
            hostname: k.hostname,
            port: k.port,
            key_algorithm: k.key_algorithm,
            fingerprint_sha256: k.fingerprint_sha256,
            public_key_b64: k.public_key_b64,
            trusted_at: k.trusted_at,
        }
    }
}

impl From<KnownHostDto> for KnownHostRecord {
    fn from(k: KnownHostDto) -> Self {
        Self {
            id: k.id,
            hostname: k.hostname,
            port: k.port,
            key_algorithm: k.key_algorithm,
            fingerprint_sha256: k.fingerprint_sha256,
            public_key_b64: k.public_key_b64,
            trusted_at: k.trusted_at,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CommandSnippetDto {
    pub id: String,
    pub group: Option<String>,
    pub command: String,
    pub label: Option<String>,
    pub host_id: Option<String>,
    pub pinned: bool,
    pub use_count: u32,
    pub last_used_at: i64,
    pub updated_at: i64,
}

impl From<CommandRecord> for CommandSnippetDto {
    fn from(c: CommandRecord) -> Self {
        Self {
            id: c.id,
            group: c.group,
            command: c.command,
            label: c.label,
            host_id: c.host_id,
            pinned: c.pinned,
            use_count: c.use_count,
            last_used_at: c.last_used_at,
            updated_at: c.updated_at,
        }
    }
}

impl From<CommandSnippetDto> for CommandRecord {
    fn from(c: CommandSnippetDto) -> Self {
        Self {
            id: c.id,
            group: c.group,
            command: c.command,
            label: c.label,
            host_id: c.host_id,
            pinned: c.pinned,
            use_count: c.use_count,
            last_used_at: c.last_used_at,
            updated_at: c.updated_at,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum PortForwardKindDto {
    Local,
    Remote,
    DynamicSocks5,
}

impl From<PortForwardKind> for PortForwardKindDto {
    fn from(k: PortForwardKind) -> Self {
        match k {
            PortForwardKind::Local => Self::Local,
            PortForwardKind::Remote => Self::Remote,
            PortForwardKind::DynamicSocks5 => Self::DynamicSocks5,
        }
    }
}

impl From<PortForwardKindDto> for PortForwardKind {
    fn from(k: PortForwardKindDto) -> Self {
        match k {
            PortForwardKindDto::Local => Self::Local,
            PortForwardKindDto::Remote => Self::Remote,
            PortForwardKindDto::DynamicSocks5 => Self::DynamicSocks5,
        }
    }
}

impl From<TunnelKind> for PortForwardKindDto {
    fn from(k: TunnelKind) -> Self {
        match k {
            TunnelKind::Local => Self::Local,
            TunnelKind::Remote => Self::Remote,
            TunnelKind::DynamicSocks5 => Self::DynamicSocks5,
        }
    }
}

impl From<PortForwardKindDto> for TunnelKind {
    fn from(k: PortForwardKindDto) -> Self {
        match k {
            PortForwardKindDto::Local => Self::Local,
            PortForwardKindDto::Remote => Self::Remote,
            PortForwardKindDto::DynamicSocks5 => Self::DynamicSocks5,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PortForwardDto {
    pub id: String,
    pub label: String,
    pub host_id: String,
    pub kind: PortForwardKindDto,
    pub bind_address: String,
    pub bind_port: u16,
    pub target_host: Option<String>,
    pub target_port: Option<u16>,
    pub auto_start: bool,
    pub updated_at: i64,
}

impl From<PortForwardRecord> for PortForwardDto {
    fn from(p: PortForwardRecord) -> Self {
        Self {
            id: p.id,
            label: p.label,
            host_id: p.host_id,
            kind: p.kind.into(),
            bind_address: p.bind_address,
            bind_port: p.bind_port,
            target_host: p.target_host,
            target_port: p.target_port,
            auto_start: p.auto_start,
            updated_at: p.updated_at,
        }
    }
}

impl From<PortForwardDto> for PortForwardRecord {
    fn from(p: PortForwardDto) -> Self {
        Self {
            id: p.id,
            label: p.label,
            host_id: p.host_id,
            kind: p.kind.into(),
            bind_address: p.bind_address,
            bind_port: p.bind_port,
            target_host: p.target_host,
            target_port: p.target_port,
            auto_start: p.auto_start,
            updated_at: p.updated_at,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct VaultStatusDto {
    pub initialized: bool,
    pub unlocked: bool,
    pub keychain_enabled: bool,
    pub vault_id: Option<String>,
}

impl From<VaultStatus> for VaultStatusDto {
    fn from(s: VaultStatus) -> Self {
        Self {
            initialized: s.initialized,
            unlocked: s.unlocked,
            keychain_enabled: s.keychain_enabled,
            vault_id: s.vault_id,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct VaultUnlockResultDto {
    pub status: VaultStatusDto,
    /// Populated when biometric storage is requested so Flutter can seal it in `flutter_secure_storage`.
    pub exported_vault_key_b64: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct VaultSnapshotDto {
    pub hosts: Vec<HostDto>,
    pub groups: Vec<GroupDto>,
    pub credentials: Vec<CredentialSummaryDto>,
    pub known_hosts: Vec<KnownHostDto>,
    pub commands: Vec<CommandSnippetDto>,
    pub port_forwards: Vec<PortForwardDto>,
}

impl From<VaultSnapshot> for VaultSnapshotDto {
    fn from(s: VaultSnapshot) -> Self {
        Self {
            hosts: s.hosts.into_iter().map(Into::into).collect(),
            groups: s.groups.into_iter().map(Into::into).collect(),
            credentials: s.credentials.into_iter().map(Into::into).collect(),
            known_hosts: s.known_hosts.into_iter().map(Into::into).collect(),
            commands: s.commands.into_iter().map(Into::into).collect(),
            port_forwards: s.port_forwards.into_iter().map(Into::into).collect(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BackupImportReportDto {
    pub hosts: usize,
    pub groups: usize,
    pub credentials: usize,
    pub known_hosts: usize,
    pub port_forwards: usize,
}

impl From<BackupImportReport> for BackupImportReportDto {
    fn from(r: BackupImportReport) -> Self {
        Self {
            hosts: r.hosts,
            groups: r.groups,
            credentials: r.credentials,
            known_hosts: r.known_hosts,
            port_forwards: r.port_forwards,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HostKeyChallengeDto {
    pub challenge_id: String,
    pub hostname: String,
    pub port: u16,
    pub algorithm: String,
    pub fingerprint_sha256: String,
    pub public_key_b64: String,
    /// Set when a previously trusted host key changed (potential MITM or host rebuild).
    pub expected_fingerprint: Option<String>,
}

impl From<HostKeyChallenge> for HostKeyChallengeDto {
    fn from(c: HostKeyChallenge) -> Self {
        let expected_fingerprint = match c.status {
            HostKeyStatus::Unknown => None,
            HostKeyStatus::Mismatch {
                expected_fingerprint,
            } => Some(expected_fingerprint),
        };
        Self {
            challenge_id: c.challenge_id,
            hostname: c.hostname,
            port: c.port,
            algorithm: c.algorithm,
            fingerprint_sha256: c.fingerprint_sha256,
            public_key_b64: c.public_key_b64,
            expected_fingerprint,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct KbiPromptItemDto {
    pub prompt: String,
    pub echo: bool,
}

impl From<KeyboardInteractivePrompt> for KbiPromptItemDto {
    fn from(p: KeyboardInteractivePrompt) -> Self {
        Self {
            prompt: p.prompt,
            echo: p.echo,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct KbiChallengeDto {
    pub challenge_id: String,
    pub hostname: String,
    pub port: u16,
    pub username: String,
    pub name: String,
    pub instructions: String,
    pub prompts: Vec<KbiPromptItemDto>,
}

impl From<KeyboardInteractiveChallenge> for KbiChallengeDto {
    fn from(c: KeyboardInteractiveChallenge) -> Self {
        Self {
            challenge_id: c.challenge_id,
            hostname: c.hostname,
            port: c.port,
            username: c.username,
            name: c.name,
            instructions: c.instructions,
            prompts: c.prompts.into_iter().map(Into::into).collect(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub enum SshSessionEventDto {
    StageChanged {
        endpoint: String,
        stage: String,
    },
    HostKeyPrompt {
        challenge: HostKeyChallengeDto,
    },
    KbiPrompt {
        challenge: KbiChallengeDto,
    },
    Connected {
        session_id: String,
        host_id: String,
        label: String,
        hostname: String,
        port: u16,
        username: String,
    },
    Output {
        data: Vec<u8>,
    },
    Closed {
        reason: String,
    },
    Failed {
        stage: String,
        endpoint: String,
        message: String,
        redacted_report: String,
        is_auth_error: bool,
    },
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TunnelStatsDto {
    pub tunnel_id: String,
    pub session_id: String,
    pub host_id: Option<String>,
    pub host_label: Option<String>,
    pub kind: PortForwardKindDto,
    pub bind_address: String,
    pub bind_port: u16,
    pub target_host: Option<String>,
    pub target_port: Option<u16>,
    pub active_connections: u64,
    pub bytes_tx: u64,
    pub bytes_rx: u64,
    pub running: bool,
}

impl TunnelStatsDto {
    pub fn from_stats(t: TunnelStats, host_id: Option<String>, host_label: Option<String>) -> Self {
        Self {
            tunnel_id: t.tunnel_id,
            session_id: t.session_id,
            host_id,
            host_label,
            kind: t.kind.into(),
            bind_address: t.bind_address,
            bind_port: t.bind_port,
            target_host: t.target_host,
            target_port: t.target_port,
            active_connections: t.active_connections,
            bytes_tx: t.bytes_tx,
            bytes_rx: t.bytes_rx,
            running: t.running,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SftpHandleDto {
    pub sftp_id: String,
    pub session_id: String,
    pub host_id: String,
    pub host_label: String,
    pub remote_cwd: String,
    pub local_cwd: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FileEntryDto {
    pub name: String,
    pub path: String,
    pub is_dir: bool,
    pub is_symlink: bool,
    pub size: u64,
    pub modified_at: Option<u64>,
    pub permissions: Option<u32>,
}

impl From<FileEntry> for FileEntryDto {
    fn from(f: FileEntry) -> Self {
        Self {
            name: f.name,
            path: f.path,
            is_dir: f.is_dir,
            is_symlink: f.is_symlink,
            size: f.size,
            modified_at: f.modified_at,
            permissions: f.permissions,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DirectoryListingDto {
    pub resolved_path: String,
    pub entries: Vec<FileEntryDto>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum TransferDirectionDto {
    Upload,
    Download,
}

impl From<TransferDirection> for TransferDirectionDto {
    fn from(d: TransferDirection) -> Self {
        match d {
            TransferDirection::Upload => Self::Upload,
            TransferDirection::Download => Self::Download,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum TransferStatusDto {
    Running,
    Completed,
    Cancelled,
    Failed,
}

impl From<TransferStatus> for TransferStatusDto {
    fn from(s: TransferStatus) -> Self {
        match s {
            TransferStatus::Running => Self::Running,
            TransferStatus::Completed => Self::Completed,
            TransferStatus::Cancelled => Self::Cancelled,
            TransferStatus::Failed => Self::Failed,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TransferProgressDto {
    pub transfer_id: String,
    pub direction: TransferDirectionDto,
    pub file_name: String,
    pub local_path: String,
    pub remote_path: String,
    pub bytes_transferred: u64,
    pub total_bytes: u64,
    pub status: TransferStatusDto,
    pub error: Option<String>,
}

impl From<TransferProgress> for TransferProgressDto {
    fn from(p: TransferProgress) -> Self {
        Self {
            transfer_id: p.transfer_id,
            direction: p.direction.into(),
            file_name: p.file_name,
            local_path: p.local_path,
            remote_path: p.remote_path,
            bytes_transferred: p.bytes_transferred,
            total_bytes: p.total_bytes,
            status: p.status.into(),
            error: p.error,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SyncStatusDto {
    pub signed_in: bool,
    pub server_url: Option<String>,
    pub account_id: Option<String>,
    pub email: Option<String>,
    pub last_synced_at: Option<i64>,
}

impl SyncStatusDto {
    pub fn from_session(session: &Option<SyncSessionInfo>) -> Self {
        match session {
            Some(s) => Self {
                signed_in: true,
                server_url: Some(s.server_url.clone()),
                account_id: Some(s.account_id.clone()),
                email: Some(s.email.clone()),
                last_synced_at: s.last_synced_at,
            },
            None => Self {
                signed_in: false,
                server_url: None,
                account_id: None,
                email: None,
                last_synced_at: None,
            },
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SyncAuthResultDto {
    pub status: SyncStatusDto,
    /// Serialized `SyncSessionInfo` JSON for sealing inside `flutter_secure_storage`.
    pub session_json: String,
    /// Base64 vault key when biometric persistence was requested during sign-in.
    pub exported_vault_key_b64: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SyncRunReportDto {
    pub pulled: usize,
    pub pushed: usize,
    pub conflicts: Vec<String>,
    pub server_seq: i64,
    pub synced_at: i64,
}

impl From<SyncRunReport> for SyncRunReportDto {
    fn from(r: SyncRunReport) -> Self {
        Self {
            pulled: r.pulled,
            pushed: r.pushed,
            conflicts: r.conflicts,
            server_seq: r.server_seq,
            synced_at: r.synced_at,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AccountProfileDto {
    pub account_id: String,
    pub email: String,
    pub created_at: i64,
    pub item_count: i64,
}

impl From<AccountProfile> for AccountProfileDto {
    fn from(p: AccountProfile) -> Self {
        Self {
            account_id: p.account_id,
            email: p.email,
            created_at: p.created_at,
            item_count: p.item_count,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PeerDeviceDto {
    pub id: String,
    pub name: String,
    pub last_seen: i64,
    pub current: bool,
}

impl From<PeerDevice> for PeerDeviceDto {
    fn from(d: PeerDevice) -> Self {
        Self {
            id: d.id,
            name: d.name,
            last_seen: d.last_seen,
            current: d.current,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct ActiveKeepAliveCountsDto {
    pub active_terminals: usize,
    pub active_sftp: usize,
    pub active_tunnels: usize,
}
