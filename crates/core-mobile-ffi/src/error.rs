use core_crypto::CryptoError;
use core_sftp::SftpError;
use core_ssh::{ConnectionEndpoint, SshError};
use core_sync::SyncError;
use core_vault::VaultError;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum MobileErrorKind {
    RuntimeNotInitialized,
    VaultLocked,
    VaultNotInitialized,
    VaultAlreadyInitialized,
    InvalidMasterPassword,
    NotFound,
    InvalidBackup,
    SshConnection,
    SshAuth,
    HostKeyRejected,
    SftpTransfer,
    SftpCancelled,
    SftpFileTooLarge,
    SyncNetwork,
    SyncAuth,
    SyncConflict,
    Crypto,
    Internal,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MobileErrorDto {
    pub kind: MobileErrorKind,
    pub message: String,
    pub stage: Option<String>,
    pub endpoint: Option<String>,
    pub redacted_report: Option<String>,
}

impl MobileErrorDto {
    pub fn new(kind: MobileErrorKind, message: impl Into<String>) -> Self {
        Self {
            kind,
            message: message.into(),
            stage: None,
            endpoint: None,
            redacted_report: None,
        }
    }

    pub fn runtime_uninitialized() -> Self {
        Self::new(
            MobileErrorKind::RuntimeNotInitialized,
            "Mobile Rust core has not been initialized yet.",
        )
    }

    pub fn internal(message: impl Into<String>) -> Self {
        Self::new(MobileErrorKind::Internal, message)
    }
}

impl std::fmt::Display for MobileErrorDto {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(&self.message)
    }
}

impl std::error::Error for MobileErrorDto {}

impl From<CryptoError> for MobileErrorDto {
    fn from(err: CryptoError) -> Self {
        Self::new(MobileErrorKind::Crypto, err.to_string())
    }
}

impl From<VaultError> for MobileErrorDto {
    fn from(err: VaultError) -> Self {
        match err {
            VaultError::Locked => Self::new(MobileErrorKind::VaultLocked, err.to_string()),
            VaultError::AlreadyInitialized => {
                Self::new(MobileErrorKind::VaultAlreadyInitialized, err.to_string())
            }
            VaultError::NotInitialized => {
                Self::new(MobileErrorKind::VaultNotInitialized, err.to_string())
            }
            VaultError::InvalidPassword => {
                Self::new(MobileErrorKind::InvalidMasterPassword, err.to_string())
            }
            VaultError::NotFound(id) => {
                Self::new(MobileErrorKind::NotFound, format!("Item not found: {id}"))
            }
            VaultError::InvalidBackup(msg) => Self::new(MobileErrorKind::InvalidBackup, msg),
            VaultError::Crypto(c) => Self::from(c),
            other => Self::new(MobileErrorKind::Internal, other.to_string()),
        }
    }
}

fn ssh_endpoint_label(err: &SshError) -> ConnectionEndpoint {
    match err {
        SshError::Bastion { number, .. } => ConnectionEndpoint::Bastion(*number),
        SshError::Forwarding { to, .. } => *to,
        _ => ConnectionEndpoint::Destination,
    }
}

impl From<SshError> for MobileErrorDto {
    fn from(err: SshError) -> Self {
        let stage = Some(err.stage().to_string());
        let endpoint = Some(ssh_endpoint_label(&err).to_string());
        let redacted_report = Some(err.redacted_report());
        let message = err.to_string();
        let kind = match &err {
            SshError::Auth(_) | SshError::InvalidKey(_) => MobileErrorKind::SshAuth,
            SshError::HostKeyRejected { .. } => MobileErrorKind::HostKeyRejected,
            SshError::Bastion { source, .. } => match source.as_ref() {
                SshError::Auth(_) | SshError::InvalidKey(_) => MobileErrorKind::SshAuth,
                SshError::HostKeyRejected { .. } => MobileErrorKind::HostKeyRejected,
                _ => MobileErrorKind::SshConnection,
            },
            _ => MobileErrorKind::SshConnection,
        };
        Self {
            kind,
            message,
            stage,
            endpoint,
            redacted_report,
        }
    }
}

impl From<SftpError> for MobileErrorDto {
    fn from(err: SftpError) -> Self {
        match err {
            SftpError::Cancelled => Self::new(MobileErrorKind::SftpCancelled, err.to_string()),
            SftpError::FileTooLarge { .. } => {
                Self::new(MobileErrorKind::SftpFileTooLarge, err.to_string())
            }
            SftpError::Ssh(ssh_err) => Self::from(ssh_err),
            other => Self::new(MobileErrorKind::SftpTransfer, other.to_string()),
        }
    }
}

impl From<SyncError> for MobileErrorDto {
    fn from(err: SyncError) -> Self {
        match err {
            SyncError::NotSignedIn => Self::new(MobileErrorKind::SyncAuth, err.to_string()),
            SyncError::Http(msg) => Self::new(MobileErrorKind::SyncNetwork, msg),
            SyncError::Auth(msg) => Self::new(MobileErrorKind::SyncAuth, msg),
            SyncError::Server {
                status: 401 | 403,
                body,
            } => Self::new(MobileErrorKind::SyncAuth, body),
            SyncError::Server { status: 409, body } => {
                Self::new(MobileErrorKind::SyncConflict, body)
            }
            SyncError::Server { status, body } => Self::new(
                MobileErrorKind::SyncNetwork,
                format!("Sync server error ({status}): {body}"),
            ),
            SyncError::Vault(v) => Self::from(v),
            SyncError::Crypto(c) => Self::from(c),
        }
    }
}

pub type MobileResult<T> = Result<T, MobileErrorDto>;
