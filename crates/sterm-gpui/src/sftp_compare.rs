use std::collections::BTreeMap;
use std::path::PathBuf;
use std::sync::Arc;

use core_sftp::{manager::SftpManager, types::FileEntry};
use gpui::{AsyncApp, Context, WeakEntity, div, prelude::*, px};

use crate::app::{ActiveModal, SftpBookmark, StermAdminApp};
use crate::backend::UiEvent;
use crate::sftp::join_remote_path;
use crate::theme::ThemePalette;

#[derive(Debug, Clone)]
pub struct Comparison {
    pair: SftpBookmark,
    session: String,
    tab_id: String,
    rows: Vec<ComparisonRow>,
    status: Option<String>,
}

#[derive(Debug, Clone)]
struct ComparisonRow {
    name: String,
    local: Option<FileEntry>,
    remote: Option<FileEntry>,
    description: &'static str,
    selectable: bool,
    direction: Option<core_sftp::types::TransferDirection>,
}

fn same_entry(a: Option<&FileEntry>, b: Option<&FileEntry>) -> bool {
    match (a, b) {
        (None, None) => true,
        (Some(a), Some(b)) => {
            a.path == b.path
                && a.size == b.size
                && a.modified_at == b.modified_at
                && a.is_dir == b.is_dir
                && a.is_symlink == b.is_symlink
        }
        _ => false,
    }
}

fn compare_entries(local: Vec<FileEntry>, remote: Vec<FileEntry>) -> Vec<ComparisonRow> {
    let mut names = BTreeMap::<_, (Vec<_>, Vec<_>)>::new();
    for entry in local {
        names
            .entry(entry.name.to_lowercase())
            .or_default()
            .0
            .push(entry);
    }
    for entry in remote {
        names
            .entry(entry.name.to_lowercase())
            .or_default()
            .1
            .push(entry);
    }
    names
        .into_values()
        .map(|(mut l, mut r)| {
            let ambiguous = l.len() > 1 || r.len() > 1;
            let local = l.pop();
            let remote = r.pop();
            let name = local.as_ref().or(remote.as_ref()).unwrap().name.clone();
            let portable_name = !name.is_empty()
                && !name.contains(['/', '\\', ':', '\0'])
                && !name.ends_with(['.', ' '])
                && !name.chars().any(char::is_control)
                && (!cfg!(windows) || is_windows_filename(&name));
            let (description, selectable) = match (&local, &remote) {
                _ if ambiguous || !portable_name => ("Ambiguous or unsupported filename", false),
                (Some(l), Some(r)) if l.name != r.name => ("Different filename case", false),
                _ if local
                    .iter()
                    .chain(remote.iter())
                    .any(|entry| entry.is_symlink) =>
                {
                    ("Symbolic link", false)
                }
                _ if local.iter().chain(remote.iter()).any(|entry| entry.is_dir) => {
                    ("Folder", false)
                }
                (Some(l), Some(r))
                    if l.size == r.size
                        && l.modified_at.is_some()
                        && l.modified_at == r.modified_at =>
                {
                    ("Matching size and time", false)
                }
                (Some(l), Some(r))
                    if l.size == r.size && (l.modified_at.is_none() || r.modified_at.is_none()) =>
                {
                    ("Modification time unavailable", true)
                }
                (Some(_), Some(_)) => ("Different size or time", true),
                (Some(_), None) => ("Local only", true),
                (None, Some(_)) => ("Remote only", true),
                _ => unreachable!(),
            };
            ComparisonRow {
                name,
                local,
                remote,
                description,
                selectable,
                direction: None,
            }
        })
        .collect()
}

fn is_windows_filename(name: &str) -> bool {
    let stem = name
        .split('.')
        .next()
        .unwrap_or_default()
        .trim_end()
        .to_ascii_uppercase();
    !name.is_empty()
        && !name.ends_with(['.', ' '])
        && !name.contains(['/', '\\', ':', '<', '>', '"', '|', '?', '*'])
        && !name.chars().any(char::is_control)
        && !matches!(
            stem.as_str(),
            "CON" | "PRN" | "AUX" | "NUL" | "CONIN$" | "CONOUT$"
        )
        && !stem
            .strip_prefix("COM")
            .or_else(|| stem.strip_prefix("LPT"))
            .is_some_and(|tail| {
                matches!(
                    tail,
                    "0" | "1" | "2" | "3" | "4" | "5" | "6" | "7" | "8" | "9" | "¹" | "²" | "³"
                )
            })
}

impl StermAdminApp {
    pub fn compare_sftp_pair(&mut self, pair: SftpBookmark, cx: &mut Context<Self>) {
        let Some(session) = self
            .sftp_state
            .session_id
            .clone()
            .filter(|_| self.bookmark_host().is_some())
        else {
            return;
        };
        self.open_modal(
            ActiveModal::SftpCompare(Comparison {
                pair: pair.clone(),
                session: session.clone(),
                tab_id: self.active_sftp_tab_id.clone(),
                rows: Vec::new(),
                status: Some("Reading folders…".to_owned()),
            }),
            cx,
        );
        let epoch = self.modal_epoch;
        let services = Arc::clone(&self.services);
        let task = self.services.rt.spawn(async move {
            tokio::try_join!(
                SftpManager::list_local_dir(&pair.local_path),
                services.sftp.list_remote_dir(&session, &pair.remote_path),
            )
            .map(|((_, local), (_, remote))| compare_entries(local, remote))
        });
        cx.spawn(async move |this: WeakEntity<Self>, cx: &mut AsyncApp| {
            let result = task
                .await
                .map_err(|error| error.to_string())
                .and_then(|result| result.map_err(|error| error.to_string()));
            let _ = this.update(cx, |app, cx| {
                if app.modal_epoch == epoch
                    && let Some(ActiveModal::SftpCompare(plan)) = &mut app.modal
                {
                    match result {
                        Ok(rows) => {
                            plan.rows = rows;
                            plan.status = None;
                        }
                        Err(error) => plan.status = Some(error),
                    }
                    cx.notify();
                }
            });
        })
        .detach();
    }

    fn copy_compared_files(&mut self, cx: &mut Context<Self>) {
        let Some(ActiveModal::SftpCompare(plan)) = &self.modal else {
            return;
        };
        if self.active_sftp_tab_id != plan.tab_id
            || self.sftp_state.session_id.as_deref() != Some(&plan.session)
            || self.bookmark_host().is_none()
        {
            self.modal = None;
            self.set_toast(
                "The SFTP connection changed. Compare the folders again.",
                true,
            );
            cx.notify();
            return;
        }
        let plan = plan.clone();
        self.modal = None;
        let services = Arc::clone(&self.services);
        self.services.rt.spawn(async move {
            let outcome = async {
                let ((_, local), (_, remote)) = tokio::try_join!(
                    SftpManager::list_local_dir(&plan.pair.local_path),
                    services
                        .sftp
                        .list_remote_dir(&plan.session, &plan.pair.remote_path),
                )?;
                let fresh = compare_entries(local, remote);
                let mut copied = 0usize;
                let mut skipped = 0usize;
                for entry in plan
                    .rows
                    .iter()
                    .filter(|row| row.selectable && row.direction.is_some())
                {
                    let upload = matches!(
                        entry.direction,
                        Some(core_sftp::types::TransferDirection::Upload)
                    );
                    let source = if upload { &entry.local } else { &entry.remote };
                    let Some(source) = source else { continue };
                    if !fresh.iter().any(|row| {
                        row.name == entry.name
                            && row.selectable
                            && same_entry(row.local.as_ref(), entry.local.as_ref())
                            && same_entry(row.remote.as_ref(), entry.remote.as_ref())
                    }) {
                        skipped += 1;
                        continue;
                    }
                    let progress = |progress| {
                        let _ = services.ui_tx.send(UiEvent::SftpFileTransfer {
                            tab_id: plan.tab_id.clone(),
                            session_id: plan.session.clone(),
                            progress,
                        });
                    };
                    if upload {
                        let remote = join_remote_path(&plan.pair.remote_path, &entry.name);
                        services
                            .sftp
                            .upload_file(
                                &plan.session,
                                &PathBuf::from(&source.path),
                                &remote,
                                progress,
                            )
                            .await?;
                    } else {
                        let local = PathBuf::from(&plan.pair.local_path).join(&entry.name);
                        services
                            .sftp
                            .download_file(&plan.session, &source.path, &local, progress)
                            .await?;
                    }
                    copied += 1;
                }
                Ok::<_, core_sftp::SftpError>((copied, skipped))
            }
            .await;
            let _ = services.ui_tx.send(match outcome {
                Ok((copied, skipped)) => UiEvent::SftpNotice(format!(
                    "Copied {copied} file(s). Skipped {skipped} changed since preview."
                )),
                Err(error) => UiEvent::SftpError(format!("Copy from comparison stopped: {error}")),
            });
        });
        cx.notify();
    }

    pub fn render_sftp_comparison(
        &self,
        t: &ThemePalette,
        plan: Comparison,
        dialog: gpui::Size<gpui::Pixels>,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        use core_sftp::types::TransferDirection::{Download, Upload};
        let selected = plan.rows.iter().filter(|r| r.direction.is_some()).count();
        let total = plan.rows.len();
        let local_only = plan.rows.iter().filter(|r| r.remote.is_none()).count();
        let remote_only = plan.rows.iter().filter(|r| r.local.is_none()).count();
        div()
            .w(dialog.width.min(px(850.0)))
            .max_w_full()
            .rounded_2xl()
            .border_1()
            .border_color(t.border)
            .bg(t.bg_card)
            .p_5()
            .flex()
            .flex_col()
            .gap_2()
            .child(self.modal_header(
                t,
                "Folder Compare & Synchronization",
                "Compare files in these two folders by size and modification time.",
                cx,
            ))
            .child(
                div().grid().grid_cols(3).gap_2().children(
                    [
                        ("TOTAL ENTRIES", total),
                        ("LOCAL ONLY", local_only),
                        ("REMOTE ONLY", remote_only),
                    ]
                    .into_iter()
                    .map(|(label, count)| {
                        div()
                            .bg(t.bg_subtle)
                            .rounded_lg()
                            .p_2()
                            .flex()
                            .flex_col()
                            .gap_1()
                            .child(
                                div()
                                    .text_size(px(10.0))
                                    .text_color(t.text_secondary)
                                    .child(label),
                            )
                            .child(
                                div()
                                    .text_sm()
                                    .font_weight(gpui::FontWeight::SEMIBOLD)
                                    .child(count.to_string()),
                            )
                    }),
                ),
            )
            .child(
                div()
                    .text_xs()
                    .child(format!("Local  {}", plan.pair.local_path)),
            )
            .child(
                div()
                    .text_xs()
                    .child(format!("Remote  {}", plan.pair.remote_path)),
            )
            .when(selected > 0, |el| {
                el.child(
                    div()
                        .text_xs()
                        .text_color(t.warning)
                        .child("Copying a selected file replaces any matching destination file."),
                )
            })
            .when_some(plan.status, |el, status| {
                el.child(div().text_xs().child(status))
            })
            .child(
                div()
                    .px_2()
                    .py_1()
                    .bg(t.bg_subtle)
                    .flex()
                    .gap_2()
                    .text_size(px(10.0))
                    .text_color(t.text_secondary)
                    .child(div().flex_1().child("ENTRY"))
                    .child(div().w(px(68.0)).child("LOCAL"))
                    .child(div().w(px(68.0)).child("REMOTE"))
                    .child(div().w(px(125.0)).child("COMPARISON"))
                    .child(div().w(px(160.0)).child("ACTION")),
            )
            .child(
                div()
                    .id("sftp-comparison-rows")
                    .max_h((dialog.height - px(250.0)).clamp(px(55.0), px(320.0)))
                    .overflow_y_scroll()
                    .children(plan.rows.into_iter().enumerate().map(|(index, row)| {
                        div()
                            .id(("compare-row", index))
                            .px_2()
                            .py_1()
                            .flex()
                            .gap_2()
                            .items_center()
                            .bg(t.bg_subtle)
                            .text_xs()
                            .child(
                                div()
                                    .flex_1()
                                    .truncate()
                                    .font_family("JetBrains Mono")
                                    .child(row.name),
                            )
                            .children([row.local.as_ref(), row.remote.as_ref()].into_iter().map(
                                |entry| {
                                    div()
                                        .w(px(68.0))
                                        .truncate()
                                        .text_color(t.text_secondary)
                                        .child(entry.map_or_else(
                                            || "—".into(),
                                            |e| {
                                                if e.is_dir {
                                                    "Folder".into()
                                                } else {
                                                    crate::theme::format_bytes(e.size)
                                                }
                                            },
                                        ))
                                },
                            ))
                            .child(
                                div()
                                    .w(px(125.0))
                                    .text_color(if row.selectable {
                                        t.accent
                                    } else {
                                        t.text_muted
                                    })
                                    .child(row.description),
                            )
                            .child(div().w(px(160.0)).flex().justify_end().gap_1().when(
                                row.selectable,
                                |el| {
                                    el.children(
                                        [
                                            (Some(Upload), "Upload", row.local.is_some()),
                                            (None, "Skip", true),
                                            (Some(Download), "Down", row.remote.is_some()),
                                        ]
                                        .into_iter()
                                        .filter(|(_, _, enabled)| *enabled)
                                        .map(
                                            |(choice, label, _)| {
                                                let active = row.direction == choice;
                                                div()
                                                    .id((label, index))
                                                    .tab_index(0)
                                                    .px_1()
                                                    .py_1()
                                                    .rounded_sm()
                                                    .bg(if active {
                                                        t.accent_soft
                                                    } else {
                                                        t.bg_card
                                                    })
                                                    .text_color(if active {
                                                        t.accent
                                                    } else {
                                                        t.text_secondary
                                                    })
                                                    .focus(|s| s.border_1().border_color(t.accent))
                                                    .cursor_pointer()
                                                    .on_click(
                                                        cx.listener(move |this, _, _, cx| {
                                                            if let Some(ActiveModal::SftpCompare(
                                                                plan,
                                                            )) = &mut this.modal
                                                                && let Some(row) =
                                                                    plan.rows.get_mut(index)
                                                            {
                                                                row.direction = choice;
                                                                cx.notify();
                                                            }
                                                        }),
                                                    )
                                                    .child(label)
                                            },
                                        ),
                                    )
                                },
                            ))
                    })),
            )
            .child(
                div()
                    .flex()
                    .justify_end()
                    .gap_2()
                    .child(self.cancel_modal_btn(t, cx))
                    .when(selected > 0, |el| {
                        el.child(
                            crate::studio::action_button("apply-compare", "Apply changes", t)
                                .on_click(
                                    cx.listener(|this, _, _, cx| this.copy_compared_files(cx)),
                                ),
                        )
                    }),
            )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn file(name: &str, size: u64) -> FileEntry {
        FileEntry {
            name: name.into(),
            path: format!("/{name}"),
            is_dir: false,
            is_symlink: false,
            size,
            modified_at: Some(100),
            permissions: None,
        }
    }

    #[test]
    fn comparison_marks_differences_and_blocks_ambiguous_writes() {
        let rows = compare_entries(
            vec![
                file("local", 2),
                file("DIFFERENT-CASE", 1),
                file("changed", 3),
                file("equal", 4),
            ],
            vec![
                file("remote", 5),
                file("different-case", 2),
                file("changed", 2),
                file("equal", 4),
            ],
        );
        assert_eq!(
            rows.iter()
                .filter(|row| row.selectable)
                .map(|row| row.name.as_str())
                .collect::<Vec<_>>(),
            ["changed", "local", "remote"]
        );
        assert!(rows.iter().all(|row| row.direction.is_none()));
    }
}
