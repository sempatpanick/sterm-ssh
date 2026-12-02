use std::sync::Mutex;
use std::time::Instant;

use crate::app::StermAdminApp;
use gpui::Context;

#[derive(Debug, Clone)]
pub enum ReportTarget {
    Terminal(String),
    Sftp { tab: String, route: SftpRoute },
}

#[derive(Debug, Clone)]
pub enum SftpRoute {
    Host {
        id: String,
        left: bool,
    },
    Session {
        id: String,
        label: String,
        host: Option<String>,
    },
}

pub struct DiagnosticTrace {
    start: Instant,
    lines: Mutex<Vec<String>>,
}

impl DiagnosticTrace {
    pub fn new() -> Self {
        Self {
            start: Instant::now(),
            lines: Mutex::new(Vec::new()),
        }
    }

    pub fn stage(&self, endpoint: core_ssh::ConnectionEndpoint, stage: &'static str) {
        if let Ok(mut lines) = self.lines.lock() {
            lines.push(format!("+{} ms  {endpoint}: {stage}", self.start.elapsed().as_millis()));
        }
    }

    pub fn report(&self, summary: &str) -> String {
        let lines = self
            .lines
            .lock()
            .map(|lines| lines.join("\n"))
            .unwrap_or_default();
        format!(
            "{summary}\n\nVerbose connection log\n{lines}\nFinished in {} ms",
            self.start.elapsed().as_millis()
        )
    }
}

impl ReportTarget {
    pub fn host_id<'a>(&'a self, app: &'a StermAdminApp) -> Option<&'a str> {
        match self {
            Self::Terminal(id) => app
                .terminal_tabs
                .iter()
                .find(|p| &p.tab_id == id)?
                .host_id
                .as_deref(),
            Self::Sftp {
                route: SftpRoute::Host { id, .. },
                ..
            } => Some(id),
            Self::Sftp {
                route: SftpRoute::Session { host, .. },
                ..
            } => host.as_deref(),
        }
    }

    pub fn retry(&self, app: &mut StermAdminApp, cx: &mut Context<StermAdminApp>) {
        match self {
            Self::Terminal(id) => app.retry_terminal(id.clone(), None, true, cx),
            Self::Sftp { tab, route } => {
                if !app.sftp_tabs.iter().any(|t| &t.id == tab) {
                    app.set_toast("The SFTP tab has been closed.", true);
                    return;
                }
                app.select_sftp_tab(tab.clone(), cx);
                match route {
                    SftpRoute::Host { id, left: true } => {
                        app.connect_left_remote(id.clone(), true, cx)
                    }
                    SftpRoute::Host { id, left: false } => {
                        app.connect_sftp_host(id.clone(), true, cx)
                    }
                    SftpRoute::Session { id, label, .. } => {
                        app.attach_sftp(id.clone(), label.clone(), true, cx)
                    }
                }
            }
        }
    }
}
