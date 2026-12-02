pub mod manager;
pub mod telemetry;
pub mod types;

use thiserror::Error;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ConnectionEndpoint {
    Bastion(usize),
    Destination,
}

impl std::fmt::Display for ConnectionEndpoint {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::Bastion(number) => write!(f, "Bastion hop {number}"),
            Self::Destination => f.write_str("Destination"),
        }
    }
}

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
    #[error("Bastion hop {via} could not open a forwarding channel to {to}: {reason}")]
    Forwarding {
        via: usize,
        to: ConnectionEndpoint,
        reason: String,
    },
}

impl SshError {
    fn at_endpoint(self, endpoint: ConnectionEndpoint, previous_hops: usize) -> Self {
        match (self, endpoint) {
            (Self::ProxyJump(reason), to) if previous_hops > 0 => Self::Forwarding {
                via: previous_hops,
                to,
                reason,
            },
            (error, ConnectionEndpoint::Bastion(number)) => Self::Bastion {
                number,
                source: Box::new(error),
            },
            (error, ConnectionEndpoint::Destination) => error,
        }
    }

    pub fn stage(&self) -> &'static str {
        match self {
            Self::Dns(_) => "DNS lookup",
            Self::Tcp(_) => "TCP connection",
            Self::Proxy(_) => "Proxy negotiation",
            Self::HostKeyRejected { .. } => "Host-key verification",
            Self::Auth(_) | Self::InvalidKey(_) => "Authentication",
            Self::ProxyJump(_) | Self::Forwarding { .. } => "Bastion forwarding",
            Self::Connect(_) => "SSH handshake",
            Self::Channel(_) | Self::SessionNotFound(_) => "SSH channel startup",
            Self::Bastion { source, .. } => source.stage(),
        }
    }

    pub fn redacted_report(&self) -> String {
        let endpoint = match self {
            Self::Bastion { number, .. } => ConnectionEndpoint::Bastion(*number),
            Self::Forwarding { to, .. } => *to,
            _ => ConnectionEndpoint::Destination,
        };
        let mut report = format!(
            "STerm SSH connection failed\nEndpoint: {endpoint}\nStage: {}",
            self.stage()
        );
        if let Self::Forwarding { via, .. } = self {
            report.push_str(&format!("\nForwarding from: Bastion hop {via}"));
        }
        report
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
