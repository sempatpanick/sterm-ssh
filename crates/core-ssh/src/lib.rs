pub mod manager;
pub mod types;

use thiserror::Error;

#[derive(Debug, Error)]
pub enum SshError {
    #[error("DNS lookup failed: {0}")]
    Dns(String),
    #[error("TCP connection failed: {0}")]
    Tcp(String),
    #[error("proxy connection failed: {0}")]
    Proxy(String),
    #[error("bastion hop {number}: {source}")]
    Bastion {
        number: usize,
        #[source]
        source: Box<SshError>,
    },
    #[error("connection failed: {0}")]
    Connect(String),
    #[error("authentication failed: {0}")]
    Auth(String),
    #[error("host key rejected for {hostname}:{port}")]
    HostKeyRejected { hostname: String, port: u16 },
    #[error("session not found: {0}")]
    SessionNotFound(String),
    #[error("channel error: {0}")]
    Channel(String),
    #[error("invalid private key: {0}")]
    InvalidKey(String),
    #[error("proxy jump cycle or chain error: {0}")]
    ProxyJump(String),
}

impl SshError {
    pub fn stage(&self) -> &'static str {
        match self {
            Self::Dns(_) => "DNS lookup",
            Self::Tcp(_) => "TCP connection",
            Self::Proxy(_) => "Proxy negotiation",
            Self::HostKeyRejected { .. } => "Host-key verification",
            Self::Auth(_) | Self::InvalidKey(_) => "Authentication",
            Self::ProxyJump(_) => "Bastion forwarding",
            Self::Connect(_) => "SSH handshake",
            Self::Channel(_) | Self::SessionNotFound(_) => "SSH channel startup",
            Self::Bastion { source, .. } => source.stage(),
        }
    }

    pub fn redacted_report(&self) -> String {
        let endpoint = match self {
            Self::Bastion { number, .. } => format!("Bastion hop {number}"),
            _ => "Destination".to_owned(),
        };
        format!(
            "STerm SSH connection failed\nEndpoint: {endpoint}\nStage: {}",
            self.stage()
        )
    }
}

pub type SshResult<T> = Result<T, SshError>;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn redacted_report_keeps_stage_and_hop_number() {
        let error = SshError::Bastion {
            number: 2,
            source: Box::new(SshError::Auth("private-user@private-server".into())),
        };
        let report = error.redacted_report();
        assert!(report.contains("Bastion hop 2"));
        assert!(report.contains("Authentication"));
        assert!(!report.contains("private"));
    }
}
