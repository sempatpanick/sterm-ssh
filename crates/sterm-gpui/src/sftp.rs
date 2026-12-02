use std::collections::{HashMap, HashSet};
use std::path::PathBuf;
use std::time::Instant;

use core_sftp::types::{FileEntry, TransferDirection, TransferProgress, TransferStatus};
use gpui::{
    div, prelude::*, px, Context, Half, Pixels, Point, Render, UniformListScrollHandle, Window,
};

use crate::theme::{format_bytes, ThemeMode, ThemePalette};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SftpPaneSide {
    Local,
    Remote,
}

/// Payload carried by GPUI's native `on_drag` / `on_drop` system when dragging files
/// between the Local pane and the Remote pane.
#[derive(Debug, Clone)]
pub struct DraggedSftpFile {
    pub side: SftpPaneSide,
    pub name: String,
    pub full_path: String,
    pub size: u64,
    pub is_dir: bool,
}

/// Floating pill rendered under the mouse cursor during a drag operation.
pub struct DragFilePill {
    pub label: String,
    pub direction_hint: String,
    pub position: Point<Pixels>,
    pub theme_mode: ThemeMode,
}

impl DragFilePill {
    pub fn new(file: &DraggedSftpFile, position: Point<Pixels>, theme_mode: ThemeMode) -> Self {
        let direction_hint = match file.side {
            SftpPaneSide::Local => "Drop on Remote to Upload".to_string(),
            SftpPaneSide::Remote => "Drop on Local to Download".to_string(),
        };
        Self {
            label: format!("{} ({})", file.name, format_bytes(file.size)),
            direction_hint,
            position,
            theme_mode,
        }
    }
}

impl Render for DragFilePill {
    fn render(&mut self, _window: &mut Window, _cx: &mut Context<Self>) -> impl IntoElement {
        let t = ThemePalette::for_mode(self.theme_mode);
        let width = px(220.0);
        let height = px(44.0);

        div()
            .pl(self.position.x - width.half())
            .pt(self.position.y - height.half())
            .child(
                div()
                    .w(width)
                    .h(height)
                    .px_3()
                    .rounded_xl()
                    .bg(t.island_bg)
                    .border_1()
                    .border_color(t.accent)
                    .shadow_lg()
                    .flex()
                    .flex_col()
                    .justify_center()
                    .child(
                        div()
                            .text_xs()
                            .font_weight(gpui::FontWeight::SEMIBOLD)
                            .text_color(t.island_fg)
                            .truncate()
                            .child(self.label.clone()),
                    )
                    .child(
                        div()
                            .text_size(px(10.0))
                            .text_color(t.accent)
                            .truncate()
                            .child(self.direction_hint.clone()),
                    ),
            )
    }
}

#[derive(Debug, Clone)]
pub struct DraggedWorkspaceTab {
    pub tab_id: String,
    pub label: String,
}

#[derive(Debug, Clone)]
pub struct DraggedSftpTab {
    pub sftp_tab_id: String,
    pub label: String,
}

pub struct DragTabPill {
    pub label: String,
    pub position: Point<Pixels>,
    pub theme_mode: ThemeMode,
}

impl DragTabPill {
    pub fn new(label: impl Into<String>, position: Point<Pixels>, theme_mode: ThemeMode) -> Self {
        Self {
            label: label.into(),
            position,
            theme_mode,
        }
    }
}

impl Render for DragTabPill {
    fn render(&mut self, _window: &mut Window, _cx: &mut Context<Self>) -> impl IntoElement {
        let t = ThemePalette::for_mode(self.theme_mode);
        let width = px(180.0);
        let height = px(32.0);
        div()
            .pl(self.position.x - width.half())
            .pt(self.position.y - height.half())
            .child(
                div()
                    .w(width)
                    .h(height)
                    .px_3()
                    .rounded_lg()
                    .bg(t.island_bg)
                    .border_1()
                    .border_color(t.accent)
                    .shadow_lg()
                    .flex()
                    .items_center()
                    .child(
                        div()
                            .text_xs()
                            .font_weight(gpui::FontWeight::SEMIBOLD)
                            .text_color(t.island_fg)
                            .truncate()
                            .child(self.label.clone()),
                    ),
            )
    }
}

#[derive(Debug, Clone)]
pub struct SftpTabSnapshot {
    pub id: String,
    pub label: String,
    pub state: SftpWorkspaceState,
}

pub fn reorder_vec_by_id<T>(
    items: &mut Vec<T>,
    dragged_id: &str,
    target_id: &str,
    id_of: impl Fn(&T) -> &str,
) -> bool {
    if dragged_id == target_id {
        return false;
    }
    let Some(from_ix) = items.iter().position(|item| id_of(item) == dragged_id) else {
        return false;
    };
    let Some(to_ix) = items.iter().position(|item| id_of(item) == target_id) else {
        return false;
    };
    let item = items.remove(from_ix);
    items.insert(to_ix, item);
    true
}

#[cfg(test)]
mod tab_reorder_tests {
    use super::reorder_vec_by_id;

    #[test]
    fn reorder_vec_by_id_moves_tabs_cleanly() {
        let mut ids = vec!["a".to_string(), "b".to_string(), "c".to_string(), "d".to_string()];

        assert!(reorder_vec_by_id(&mut ids, "a", "c", String::as_str));
        assert_eq!(ids, vec!["b", "c", "a", "d"]);

        assert!(reorder_vec_by_id(&mut ids, "d", "b", String::as_str));
        assert_eq!(ids, vec!["d", "b", "c", "a"]);

        assert!(!reorder_vec_by_id(&mut ids, "b", "b", String::as_str));
        assert!(!reorder_vec_by_id(&mut ids, "missing", "b", String::as_str));
        assert!(!reorder_vec_by_id(&mut ids, "b", "missing", String::as_str));
        assert_eq!(ids, vec!["d", "b", "c", "a"]);
    }
}

#[derive(Debug, Clone)]
pub struct SftpWorkspaceState {
    pub session_id: Option<String>,
    pub host_id: Option<String>,
    pub connected_host_id: Option<String>,
    pub host_label: Option<String>,
    /// Optional left-pane remote SFTP session for Any-to-Any (Remote ↔ Remote) transfers.
    pub left_remote_session_id: Option<String>,
    pub left_remote_host_id: Option<String>,
    pub left_remote_host_label: Option<String>,
    pub local_path: String,
    pub remote_path: String,
    pub local_entries: Vec<FileEntry>,
    pub remote_entries: Vec<FileEntry>,
    pub show_hidden: bool,
    pub local_scroll_handle: UniformListScrollHandle,
    pub remote_scroll_handle: UniformListScrollHandle,
    pub selected_local: Option<String>,
    pub selected_remote: Option<String>,
    pub selected_local_paths: HashSet<String>,
    pub selected_remote_paths: HashSet<String>,
    pub connecting: bool,
    pub connection_report: Option<(String, crate::diagnostics::ReportTarget)>,
    pub loading_local: bool,
    pub loading_remote: bool,
    pub transfers: Vec<TransferProgress>,
    pub transfer_started_at: HashMap<String, (Instant, u64)>,
}

impl SftpWorkspaceState {
    pub fn new(default_local: String) -> Self {
        Self {
            session_id: None,
            host_id: None,
            connected_host_id: None,
            host_label: None,
            left_remote_session_id: None,
            left_remote_host_id: None,
            left_remote_host_label: None,
            local_path: default_local,
            remote_path: "/".to_string(),
            local_entries: Vec::new(),
            remote_entries: Vec::new(),
            show_hidden: false,
            local_scroll_handle: UniformListScrollHandle::new(),
            remote_scroll_handle: UniformListScrollHandle::new(),
            selected_local: None,
            selected_remote: None,
            selected_local_paths: HashSet::new(),
            selected_remote_paths: HashSet::new(),
            connecting: false,
            connection_report: None,
            loading_local: false,
            loading_remote: false,
            transfers: Vec::new(),
            transfer_started_at: HashMap::new(),
        }
    }

    pub fn is_left_remote(&self) -> bool {
        self.left_remote_session_id.is_some()
    }

    pub fn visible_local_indices(&self) -> Vec<usize> {
        self.local_entries
            .iter()
            .enumerate()
            .filter(|(_, e)| self.show_hidden || !e.name.starts_with('.'))
            .map(|(i, _)| i)
            .collect()
    }

    pub fn visible_remote_indices(&self) -> Vec<usize> {
        self.remote_entries
            .iter()
            .enumerate()
            .filter(|(_, e)| self.show_hidden || !e.name.starts_with('.'))
            .map(|(i, _)| i)
            .collect()
    }

    pub fn toggle_local_select(&mut self, path: String) {
        if !self.selected_local_paths.remove(&path) {
            self.selected_local_paths.insert(path);
        }
    }

    pub fn toggle_remote_select(&mut self, path: String) {
        if !self.selected_remote_paths.remove(&path) {
            self.selected_remote_paths.insert(path);
        }
    }

    pub fn clear_finished_transfers(&mut self) {
        self.transfers
            .retain(|t| matches!(t.status, TransferStatus::Running));
        self.transfer_started_at.retain(|id, _| {
            self.transfers
                .iter()
                .any(|transfer| &transfer.transfer_id == id)
        });
    }

    pub fn reset_local_scroll(&self) {
        self.local_scroll_handle
            .0
            .borrow()
            .base_handle
            .set_offset(Point::default());
    }

    pub fn reset_remote_scroll(&self) {
        self.remote_scroll_handle
            .0
            .borrow()
            .base_handle
            .set_offset(Point::default());
    }

    pub fn upsert_transfer(&mut self, progress: TransferProgress) {
        if matches!(progress.status, TransferStatus::Running) {
            let sample = self
                .transfer_started_at
                .entry(progress.transfer_id.clone())
                .or_insert_with(|| (Instant::now(), progress.bytes_transferred));
            if sample.1 > progress.bytes_transferred {
                *sample = (Instant::now(), progress.bytes_transferred);
            }
        } else {
            self.transfer_started_at.remove(&progress.transfer_id);
        }
        if let Some(existing) = self
            .transfers
            .iter_mut()
            .find(|t| t.transfer_id == progress.transfer_id)
        {
            *existing = progress;
        } else {
            self.transfers.insert(0, progress);
            if self.transfers.len() > 25 {
                self.transfers.truncate(25);
            }
        }
    }

    /// Formats live transfer throughput and estimated time remaining (e.g. `4.2 MB/s · ~8s`).
    pub fn transfer_speed_eta(&self, tr: &TransferProgress) -> Option<String> {
        if !matches!(tr.status, TransferStatus::Running) || tr.bytes_transferred == 0 {
            return None;
        }
        let (started, initial_bytes) = self.transfer_started_at.get(&tr.transfer_id)?;
        let elapsed = started.elapsed().as_secs_f64();
        if elapsed < 0.05 {
            return None;
        }
        let bps = (tr.bytes_transferred.saturating_sub(*initial_bytes) as f64 / elapsed) as u64;
        if bps == 0 {
            return None;
        }
        let speed = format!("{}/s", format_bytes(bps));
        if tr.total_bytes > tr.bytes_transferred {
            let rem_secs = ((tr.total_bytes - tr.bytes_transferred) as f64 / bps as f64).ceil() as u64;
            let eta = if rem_secs >= 60 {
                format!("~{}m{}s", rem_secs / 60, rem_secs % 60)
            } else {
                format!("~{rem_secs}s")
            };
            Some(format!("{speed} · {eta}"))
        } else {
            Some(speed)
        }
    }

    pub fn active_transfer(&self) -> Option<&TransferProgress> {
        self.transfers
            .iter()
            .find(|t| matches!(t.status, TransferStatus::Running))
            .or_else(|| self.transfers.first())
    }

    pub fn running_count(&self) -> usize {
        self.transfers
            .iter()
            .filter(|t| matches!(t.status, TransferStatus::Running))
            .count()
    }
}

pub fn join_remote_path(dir: &str, name: &str) -> String {
    if dir == "/" {
        format!("/{name}")
    } else {
        format!("{}/{}", dir.trim_end_matches('/'), name)
    }
}

pub fn parent_remote_path(dir: &str) -> String {
    let trimmed = dir.trim_end_matches('/');
    if trimmed.is_empty() || trimmed == "/" {
        return "/".to_string();
    }
    match trimmed.rsplit_once('/') {
        Some(("", _)) => "/".to_string(),
        Some((parent, _)) => parent.to_string(),
        None => "/".to_string(),
    }
}

pub fn parent_local_path(dir: &str) -> String {
    let p = PathBuf::from(dir);
    p.parent()
        .map(|parent| parent.to_string_lossy().to_string())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| dir.to_string())
}

fn strip_quotes(s: &str) -> &str {
    if s.len() >= 2
        && ((s.starts_with('"') && s.ends_with('"')) || (s.starts_with('\'') && s.ends_with('\'')))
    {
        &s[1..s.len() - 1]
    } else {
        s
    }
}

pub fn resolve_local_input(current_dir: &str, input: &str) -> String {
    let trimmed = strip_quotes(input.trim()).trim();
    if trimmed.is_empty() {
        return current_dir.to_string();
    }
    if trimmed == "~" || trimmed.starts_with("~/") || trimmed.starts_with("~\\") {
        return trimmed.to_string();
    }
    // Windows bare drive shorthand like "C:" -> "C:\\"
    let bytes = trimmed.as_bytes();
    if bytes.len() == 2 && bytes[0].is_ascii_alphabetic() && bytes[1] == b':' {
        return format!("{trimmed}\\");
    }
    let path = PathBuf::from(trimmed);
    if path.is_absolute() {
        trimmed.to_string()
    } else {
        PathBuf::from(current_dir)
            .join(path)
            .to_string_lossy()
            .to_string()
    }
}

pub fn resolve_remote_input(current_dir: &str, input: &str) -> String {
    let trimmed = strip_quotes(input.trim()).trim();
    if trimmed.is_empty() {
        return current_dir.to_string();
    }
    if trimmed == "~" || trimmed.starts_with("~/") || trimmed.starts_with('/') {
        return trimmed.to_string();
    }
    join_remote_path(current_dir, trimmed)
}

pub fn transfer_percent(t: &TransferProgress) -> u8 {
    if t.total_bytes == 0 {
        return if matches!(t.status, TransferStatus::Completed) {
            100
        } else {
            0
        };
    }
    ((t.bytes_transferred.saturating_mul(100)) / t.total_bytes).min(100) as u8
}

pub fn direction_arrow(dir: &TransferDirection) -> &'static str {
    match dir {
        TransferDirection::Upload => "↑",
        TransferDirection::Download => "↓",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn remote_path_join_and_parent() {
        assert_eq!(join_remote_path("/", "app.yml"), "/app.yml");
        assert_eq!(join_remote_path("/var/www", "app.yml"), "/var/www/app.yml");
        assert_eq!(join_remote_path("/var/www/", "app.yml"), "/var/www/app.yml");

        assert_eq!(parent_remote_path("/var/www/app"), "/var/www");
        assert_eq!(parent_remote_path("/var"), "/");
        assert_eq!(parent_remote_path("/"), "/");
    }

    #[test]
    fn resolve_remote_input_handles_absolute_relative_and_tilde() {
        assert_eq!(resolve_remote_input("/var/www", "  /etc/nginx  "), "/etc/nginx");
        assert_eq!(resolve_remote_input("/var/www", "'/opt/app'"), "/opt/app");
        assert_eq!(resolve_remote_input("/var/www", "~"), "~");
        assert_eq!(resolve_remote_input("/var/www", "~/logs"), "~/logs");
        assert_eq!(resolve_remote_input("/var/www", "html"), "/var/www/html");
        assert_eq!(resolve_remote_input("/", "etc"), "/etc");
        assert_eq!(resolve_remote_input("/var/www", "   "), "/var/www");
    }

    #[test]
    fn resolve_local_input_handles_quotes_tilde_drive_and_relative() {
        assert_eq!(resolve_local_input(r"C:\Users\me", "   "), r"C:\Users\me");
        assert_eq!(resolve_local_input(r"C:\Users\me", "~"), "~");
        assert_eq!(resolve_local_input(r"C:\Users\me", "~/Desktop"), "~/Desktop");
        assert_eq!(resolve_local_input(r"C:\Users\me", "D:"), r"D:\");
        assert_eq!(
            resolve_local_input(r"C:\Users\me", "Documents"),
            PathBuf::from(r"C:\Users\me").join("Documents").to_string_lossy()
        );
    }

    #[test]
    fn transfer_progress_percent_bounds() {
        let running = TransferProgress {
            transfer_id: "1".into(),
            direction: TransferDirection::Upload,
            file_name: "a.bin".into(),
            local_path: "a.bin".into(),
            remote_path: "/a.bin".into(),
            bytes_transferred: 75,
            total_bytes: 100,
            status: TransferStatus::Running,
            error: None,
            retry_peer: None,
        };
        assert_eq!(transfer_percent(&running), 75);

        let empty_done = TransferProgress {
            bytes_transferred: 0,
            total_bytes: 0,
            status: TransferStatus::Completed,
            ..running
        };
        assert_eq!(transfer_percent(&empty_done), 100);
    }

    #[test]
    fn sftp_hidden_filter_and_clear_finished_work() {
        let mut st = SftpWorkspaceState::new("/tmp".into());
        st.remote_entries = vec![
            FileEntry {
                name: ".env".into(),
                path: "/app/.env".into(),
                is_dir: false,
                is_symlink: false,
                size: 12,
                modified_at: None,
                permissions: Some(0o600),
            },
            FileEntry {
                name: "docker-compose.yml".into(),
                path: "/app/docker-compose.yml".into(),
                is_dir: false,
                is_symlink: false,
                size: 420,
                modified_at: None,
                permissions: Some(0o644),
            },
        ];
        assert_eq!(st.visible_remote_indices(), vec![1]);
        st.show_hidden = true;
        assert_eq!(st.visible_remote_indices(), vec![0, 1]);

        st.upsert_transfer(TransferProgress {
            transfer_id: "done".into(),
            direction: TransferDirection::Upload,
            file_name: "a".into(),
            local_path: "a".into(),
            remote_path: "/a".into(),
            bytes_transferred: 10,
            total_bytes: 10,
            status: TransferStatus::Completed,
            error: None,
            retry_peer: None,
        });
        st.upsert_transfer(TransferProgress {
            transfer_id: "active".into(),
            direction: TransferDirection::Download,
            file_name: "b".into(),
            local_path: "b".into(),
            remote_path: "/b".into(),
            bytes_transferred: 5,
            total_bytes: 10,
            status: TransferStatus::Running,
            error: None,
            retry_peer: None,
        });
        st.clear_finished_transfers();
        assert_eq!(st.transfers.len(), 1);
        assert_eq!(st.transfers[0].transfer_id, "active");
    }
}
