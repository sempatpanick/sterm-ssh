use gpui::{Context, Div, FontWeight, Hsla, div, prelude::*, px};

use crate::app::{AdminPage, StermAdminApp};
use crate::icons::{Icon, icon_svg};
use crate::theme::{ThemePalette, env_badge_for_host};

pub fn action_button(
    id: impl Into<gpui::ElementId>,
    label: &'static str,
    t: &ThemePalette,
) -> gpui::Stateful<Div> {
    let accent = t.accent;
    div()
        .id(id)
        .tab_index(0)
        .px_3()
        .py_1p5()
        .rounded_md()
        .border_1()
        .border_color(t.border)
        .bg(t.bg_card)
        .text_xs()
        .text_color(accent)
        .cursor_pointer()
        .focus(move |style| style.border_color(accent))
        .hover(|style| style.bg(t.bg_hover))
        .child(label)
}

pub fn page_heading(section: &'static str, title: &'static str, t: &ThemePalette) -> Div {
    div()
        .flex()
        .flex_col()
        .flex_shrink_0()
        .gap_1()
        .child(
            div()
                .text_size(px(10.0))
                .font_weight(FontWeight::SEMIBOLD)
                .text_color(t.accent)
                .child(section),
        )
        .child(
            div()
                .text_size(px(22.0))
                .font_weight(FontWeight::SEMIBOLD)
                .text_color(t.text_primary)
                .child(title),
        )
}

fn card(t: &ThemePalette) -> Div {
    div()
        .min_w_0()
        .rounded_xl()
        .bg(t.bg_card)
        .border_1()
        .border_color(t.border)
        .p_4()
}

fn section_title(title: &'static str, t: &ThemePalette) -> Div {
    div()
        .text_sm()
        .font_weight(FontWeight::SEMIBOLD)
        .text_color(t.text_primary)
        .child(title)
}

pub fn metric(
    label: &'static str,
    value: String,
    icon: Icon,
    color: Hsla,
    t: &ThemePalette,
) -> Div {
    card(t)
        .flex_1()
        .flex()
        .flex_col()
        .gap_2()
        .child(
            div()
                .flex()
                .items_center()
                .justify_between()
                .gap_1()
                .child(
                    div()
                        .text_size(px(10.0))
                        .font_weight(FontWeight::SEMIBOLD)
                        .text_color(t.text_secondary)
                        .child(label),
                )
                .child(icon_svg(icon, 16.0, color)),
        )
        .child(
            div()
                .text_size(px(30.0))
                .font_weight(FontWeight::SEMIBOLD)
                .child(value),
        )
        .child(div().h(px(3.0)).w_full().rounded_full().bg(color))
}

fn sample_chart(
    samples: &std::collections::VecDeque<Option<u64>>,
    scale: Option<u64>,
    t: &ThemePalette,
) -> Div {
    let peak = scale
        .or_else(|| samples.iter().flatten().max().copied())
        .unwrap_or(1)
        .max(1) as f32;
    div()
        .h(px(32.0))
        .flex()
        .items_end()
        .gap(px(2.0))
        .children(samples.iter().map(|sample| {
            let height = sample.map_or(3.0, |ms| (ms as f32 / peak * 30.0).max(2.0));
            div()
                .flex_1()
                .max_w(px(10.0))
                .h(px(height))
                .rounded_sm()
                .bg(if sample.is_some() {
                    t.accent
                } else if scale.is_some() {
                    t.border
                } else {
                    t.danger
                })
        }))
}

fn empty_note(message: &'static str, t: &ThemePalette) -> Div {
    div()
        .p_3()
        .rounded_lg()
        .bg(t.bg_subtle)
        .text_xs()
        .text_color(t.text_secondary)
        .child(message)
}

impl StermAdminApp {
    pub fn render_dashboard(
        &self,
        t: &ThemePalette,
        narrow: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let hosts = &self.snapshot.hosts;
        let mut latencies: Vec<_> = hosts
            .iter()
            .filter_map(|host| self.host_latencies.get(&host.id).copied().flatten())
            .collect();
        latencies.sort_unstable();
        let median = match latencies.len() {
            0 => "—".to_owned(),
            n => format!("{} ms", latencies[(n - 1) / 2].midpoint(latencies[n / 2])),
        };
        let active = self
            .terminal_tabs
            .iter()
            .filter(|p| p.connected && !p.is_local)
            .count();
        let failed = self
            .terminal_tabs
            .iter()
            .filter(|p| !p.is_local && !p.connected && p.last_error.is_some())
            .count();
        let online: std::collections::HashSet<_> = self
            .terminal_tabs
            .iter()
            .filter(|t| t.connected && !t.is_local)
            .filter_map(|t| t.host_id.as_deref())
            .collect();
        let mut health_hosts: Vec<_> = hosts.iter().collect();
        health_hosts.sort_by_key(|h| {
            (
                !online.contains(h.id.as_str()),
                !h.favorite,
                std::cmp::Reverse(h.last_connected_at),
            )
        });
        let per_page = if narrow { 2 } else { 3 };
        let pages = health_hosts.len().div_ceil(per_page).max(1);
        let page = self.telemetry_page.min(pages - 1);
        let pinned: Vec<_> = hosts.iter().filter(|h| h.favorite).collect();

        div()
            .id("dashboard-scroll")
            .size_full()
            .overflow_y_scroll()
            .child(
                div()
                    .w_full()
                    .flex()
                    .flex_col()
                    .gap_4()
                    .child(
                        div()
                            .text_2xl()
                            .font_weight(FontWeight::SEMIBOLD)
                            .child("Dashboard"),
                    )
                    .child(
                        div()
                            .grid()
                            .grid_cols(if narrow { 2 } else { 4 })
                            .gap_3()
                            .child(metric(
                                "ACTIVE SSH SESSIONS",
                                active.to_string(),
                                Icon::Terminal,
                                t.accent,
                                t,
                            ))
                            .child(metric(
                                "MANAGED HOSTS",
                                hosts.len().to_string(),
                                Icon::Server,
                                t.accent,
                                t,
                            ))
                            .child(metric(
                                "MEDIAN LATENCY",
                                median,
                                Icon::Network,
                                t.success,
                                t,
                            ))
                            .child(metric(
                                "FAILED SESSIONS",
                                failed.to_string(),
                                Icon::Shield,
                                t.danger,
                                t,
                            )),
                    )
                    .child(
                        div()
                            .flex()
                            .flex_col()
                            .gap_2()
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .justify_between()
                                    .child(
                                        div()
                                            .flex()
                                            .gap_2()
                                            .items_center()
                                            .child(section_title("Server Health & Telemetry", t))
                                            .when(pages > 1, |el| {
                                                el.child(
                                                    div()
                                                        .id("next-health-hosts")
                                                        .px_2()
                                                        .py_1()
                                                        .rounded_md()
                                                        .text_xs()
                                                        .text_color(t.accent)
                                                        .cursor_pointer()
                                                        .hover(|s| s.bg(t.accent_soft))
                                                        .on_click(cx.listener(
                                                            move |this, _, _, cx| {
                                                                this.telemetry_page =
                                                                    (page + 1) % pages;
                                                                cx.notify();
                                                            },
                                                        ))
                                                        .child(format!("{} / {pages} →", page + 1)),
                                                )
                                            }),
                                    )
                                    .child(
                                        div().flex().gap_1().children(
                                            [(15, "15m"), (60, "1h"), (1440, "24h")]
                                                .into_iter()
                                                .enumerate()
                                                .map(|(index, (minutes, label))| {
                                                    let selected =
                                                        self.telemetry_minutes == minutes;
                                                    div()
                                                        .id(("telemetry-window", index))
                                                        .px_2()
                                                        .py_1()
                                                        .rounded_md()
                                                        .cursor_pointer()
                                                        .text_xs()
                                                        .bg(if selected {
                                                            t.accent_soft
                                                        } else {
                                                            t.bg_card
                                                        })
                                                        .text_color(if selected {
                                                            t.accent
                                                        } else {
                                                            t.text_secondary
                                                        })
                                                        .on_click(cx.listener(
                                                            move |this, _, _, cx| {
                                                                this.telemetry_minutes = minutes;
                                                                cx.notify();
                                                            },
                                                        ))
                                                        .child(label)
                                                }),
                                        ),
                                    )
                                    .when(!hosts.is_empty(), |el| {
                                        el.child(
                                            div()
                                                .id("dashboard-probe")
                                                .px_3()
                                                .py_1()
                                                .rounded_lg()
                                                .text_xs()
                                                .bg(t.accent_soft)
                                                .text_color(t.accent)
                                                .when(!self.latency_probing, |el| {
                                                    el.cursor_pointer().on_click(cx.listener(
                                                        |this, _, _, cx| {
                                                            this.probe_all_host_latencies(cx)
                                                        },
                                                    ))
                                                })
                                                .child(if self.latency_probing {
                                                    "Checking latency…"
                                                } else {
                                                    "Check latency"
                                                }),
                                        )
                                    }),
                            )
                            .when(hosts.is_empty(), |el| {
                                el.child(empty_note(
                                    "Add a host to check its connection and latency.",
                                    t,
                                ))
                            })
                            .when(!hosts.is_empty(), |el| {
                                el.child(
                                    div()
                                        .grid()
                                        .grid_cols(if narrow { 2 } else { 3 })
                                        .gap_3()
                                        .children(
                                            health_hosts
                                                .iter()
                                                .skip(page * per_page)
                                                .take(per_page)
                                                .map(|host| {
                                                    let group =
                                                        self.snapshot.groups.iter().find(|g| {
                                                            Some(&g.id) == host.group_id.as_ref()
                                                        });
                                                    let rtt =
                                                        match self.host_latencies.get(&host.id) {
                                                            Some(Some(ms)) => format!("{ms} ms"),
                                                            Some(None) => "Unreachable".into(),
                                                            None => "Unchecked".into(),
                                                        };
                                                    let count = self
                                                        .terminal_tabs
                                                        .iter()
                                                        .filter(|p| {
                                                            p.connected
                                                                && p.host_id.as_ref()
                                                                    == Some(&host.id)
                                                        })
                                                        .count();
                                                    card(t)
                                                        .flex()
                                                        .flex_col()
                                                        .gap_2()
                                                        .child(
                                                            div()
                                                                .flex()
                                                                .items_center()
                                                                .gap_2()
                                                                .child(
                                                                    div()
                                                                        .min_w_0()
                                                                        .truncate()
                                                                        .text_sm()
                                                                        .font_weight(
                                                                            FontWeight::SEMIBOLD,
                                                                        )
                                                                        .child(host.label.clone()),
                                                                )
                                                                .when_some(
                                                                    env_badge_for_host(
                                                                        &host.tags,
                                                                        group.map(|g| {
                                                                            g.name.as_str()
                                                                        }),
                                                                        t,
                                                                    ),
                                                                    |el, (color, label)| {
                                                                        el.child(
                                                                            div()
                                                                                .px_1()
                                                                                .rounded_sm()
                                                                                .bg(color
                                                                                    .opacity(0.12))
                                                                                .text_size(px(10.0))
                                                                                .text_color(color)
                                                                                .child(label),
                                                                        )
                                                                    },
                                                                ),
                                                        )
                                                        .child(
                                                            div()
                                                                .truncate()
                                                                .text_xs()
                                                                .font_family("JetBrains Mono")
                                                                .text_color(t.text_muted)
                                                                .child(format!(
                                                                    "{}:{}",
                                                                    host.hostname, host.port
                                                                )),
                                                        )
                                                        .child(self.host_health(&host.id, count, t))
                                                        .when_some(
                                                            self.latency_history.get(&host.id),
                                                            |el, samples| {
                                                                el.child(
                                                                    div()
                                                                        .text_size(px(10.0))
                                                                        .text_color(
                                                                            t.text_secondary,
                                                                        )
                                                                        .child("TCP latency"),
                                                                )
                                                                .child(sample_chart(
                                                                    samples, None, t,
                                                                ))
                                                            },
                                                        )
                                                        .child(
                                                            div()
                                                                .rounded_lg()
                                                                .bg(t.bg_subtle)
                                                                .p_2()
                                                                .flex()
                                                                .justify_between()
                                                                .text_xs()
                                                                .child(format!("{count} sessions"))
                                                                .child(rtt),
                                                        )
                                                }),
                                        ),
                                )
                            }),
                    )
                    .child(
                        div()
                            .flex()
                            .flex_col()
                            .gap_2()
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .justify_between()
                                    .child(section_title("Pinned Infrastructure", t))
                                    .child(
                                        div()
                                            .id("dashboard-hosts")
                                            .text_xs()
                                            .px_2()
                                            .py_1()
                                            .rounded_md()
                                            .text_color(t.accent)
                                            .cursor_pointer()
                                            .hover(|s| s.bg(t.accent_soft))
                                            .on_click(cx.listener(|this, _, _, cx| {
                                                this.navigate_to(AdminPage::Hosts, cx)
                                            }))
                                            .child("View all hosts →"),
                                    ),
                            )
                            .when(pinned.is_empty(), |el| {
                                el.child(empty_note(
                                    "Star a host in Hosts & Servers to pin it here.",
                                    t,
                                ))
                            })
                            .when(!pinned.is_empty(), |el| {
                                el.child(
                                    div()
                                        .grid()
                                        .grid_cols(if narrow { 2 } else { 4 })
                                        .gap_3()
                                        .children(pinned.into_iter().take(8).enumerate().map(
                                            |(ix, host)| {
                                                let id = host.id.clone();
                                                card(t)
                                                    .flex()
                                                    .flex_col()
                                                    .gap_2()
                                                    .child(
                                                        div()
                                                            .truncate()
                                                            .font_weight(FontWeight::SEMIBOLD)
                                                            .text_sm()
                                                            .child(host.label.clone()),
                                                    )
                                                    .child(
                                                        div()
                                                            .truncate()
                                                            .text_xs()
                                                            .text_color(t.text_secondary)
                                                            .font_family("JetBrains Mono")
                                                            .child(format!(
                                                                "{}@{}",
                                                                host.username, host.hostname
                                                            )),
                                                    )
                                                    .child(
                                                        div()
                                                            .id(("pinned-connect", ix))
                                                            .bg(t.accent_solid)
                                                            .rounded_md()
                                                            .px_2()
                                                            .py_1()
                                                            .text_xs()
                                                            .text_center()
                                                            .text_color(gpui::white())
                                                            .cursor_pointer()
                                                            .hover(|s| s.opacity(0.9))
                                                            .on_click(cx.listener(
                                                                move |this, _, window, cx| {
                                                                    this.connect_host_ssh(
                                                                        id.clone(),
                                                                        window,
                                                                        cx,
                                                                    )
                                                                },
                                                            ))
                                                            .child("Open Terminal"),
                                                    )
                                            },
                                        )),
                                )
                            }),
                    )
                    .child(
                        card(t)
                            .flex()
                            .flex_col()
                            .gap_2()
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .justify_between()
                                    .child(section_title("Recent SSH Session & Audit Activity", t))
                                    .when(self.audit.len() > 5, |el| {
                                        el.child(
                                            div()
                                                .id("audit-history")
                                                .text_xs()
                                                .text_color(t.accent)
                                                .cursor_pointer()
                                                .on_click(cx.listener(|this, _, _, cx| {
                                                    this.audit_expanded = !this.audit_expanded;
                                                    cx.notify();
                                                }))
                                                .child(if self.audit_expanded {
                                                    "Show latest five".into()
                                                } else {
                                                    format!("View all {} events", self.audit.len())
                                                }),
                                        )
                                    }),
                            )
                            .when(self.audit.is_empty(), |el| {
                                el.child(empty_note("SSH session events will appear here.", t))
                            })
                            .when(!self.audit.is_empty(), |el| {
                                el.child(
                                    div()
                                        .grid()
                                        .grid_cols(5)
                                        .gap_2()
                                        .p_2()
                                        .bg(t.bg_subtle)
                                        .text_size(px(10.0))
                                        .child("TIMESTAMP")
                                        .child("HOST")
                                        .child("USER / ENDPOINT")
                                        .child("DURATION")
                                        .child("EVENT"),
                                )
                                .child(
                                    div()
                                        .id("session-audit-scroll")
                                        .max_h(px(320.0))
                                        .overflow_y_scroll()
                                        .children(
                                            self.audit
                                                .iter()
                                                .take(if self.audit_expanded {
                                                    self.audit.len()
                                                } else {
                                                    5
                                                })
                                                .map(|entry| {
                                                    let time =
                                                        chrono::DateTime::from_timestamp_millis(
                                                            entry.time,
                                                        )
                                                        .map(|t| {
                                                            t.with_timezone(&chrono::Local)
                                                                .format("%Y-%m-%d %H:%M:%S")
                                                                .to_string()
                                                        })
                                                        .unwrap_or_default();
                                                    div()
                                                .grid()
                                                .grid_cols(5)
                                                .gap_2()
                                                .p_2()
                                                .border_b_1()
                                                .border_color(t.border)
                                                .text_xs()
                                                .child(time)
                                                .child(div().truncate().child(entry.host.clone()))
                                                .child(
                                                    div()
                                                        .truncate()
                                                        .font_family("JetBrains Mono")
                                                        .child(entry.destination.clone()),
                                                )
                                                .child(
                                                    entry
                                                        .duration_secs
                                                        .map(|s| {
                                                            format!("{}m {:02}s", s / 60, s % 60)
                                                        })
                                                        .unwrap_or_else(|| "—".into()),
                                                )
                                                .child(
                                                    div()
                                                        .text_color(match entry.event.as_str() {
                                                            "Connected" => t.success,
                                                            "Connection failed"
                                                            | "Authentication failed" => t.danger,
                                                            _ => t.text_secondary,
                                                        })
                                                        .child(entry.event.clone()),
                                                )
                                                }),
                                        ),
                                )
                            }),
                    ),
            )
    }

    fn host_health(&self, id: &str, connected: usize, t: &ThemePalette) -> Div {
        let panel = div()
            .rounded_lg()
            .p_2()
            .bg(t.bg_subtle)
            .flex()
            .flex_col()
            .gap_1()
            .text_xs();
        if connected == 0 {
            return panel.child("Connect an SSH session for host telemetry.");
        }
        let health = self.health.get(id);
        let Some((h, sample)) = health.and_then(|h| h.sample.as_ref().map(|s| (h, s))) else {
            return panel.child(if health.is_some_and(|h| h.unavailable) {
                "Host telemetry unavailable · Linux /proc required"
            } else {
                "Sampling host counters…"
            });
        };
        let uptime = sample.uptime as u64;
        panel
            .child(format!(
                "Memory   {} / {}",
                crate::theme::format_bytes(sample.used_bytes),
                crate::theme::format_bytes(sample.memory_bytes)
            ))
            .child(div().h(px(3.0)).w_full().rounded_full().bg(t.border).child(
                div().h_full().rounded_full().bg(t.accent).w(gpui::relative(
                    sample.used_bytes as f32 / sample.memory_bytes as f32,
                )),
            ))
            .child(format!(
                "Uptime   {}d {}h {}m",
                uptime / 86400,
                uptime / 3600 % 24,
                uptime / 60 % 60
            ))
            .when_some(h.rates, |el, (cpu, rx, tx)| {
                el.child(format!("CPU usage   {cpu:.1}%"))
                    .child(sample_chart(
                        &h.cpu_chart(chrono::Utc::now().timestamp(), self.telemetry_minutes),
                        Some(100),
                        t,
                    ))
                    .child(format!(
                        "Network I/O   ↓ {}/s   ↑ {}/s",
                        crate::theme::format_bytes(rx as u64),
                        crate::theme::format_bytes(tx as u64)
                    ))
            })
            .when(h.rates.is_none(), |el| {
                el.child("Collecting CPU and network rates…")
            })
    }

    pub fn render_terminal_landing(
        &self,
        t: &ThemePalette,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        div()
            .flex()
            .flex_col()
            .gap_3()
            .child(page_heading("OPERATIONS", "SSH Terminal", t))
            .child(
                card(t)
                    .flex()
                    .flex_col()
                    .gap_3()
                    .child(section_title("Start a session", t))
                    .child(
                        div()
                            .text_sm()
                            .text_color(t.text_secondary)
                            .child("Connect to an SSH server or open a shell on this computer."),
                    )
                    .child(
                        div()
                            .flex()
                            .gap_2()
                            .child(
                                div()
                                    .id("terminal-connect")
                                    .px_3()
                                    .py_2()
                                    .rounded_lg()
                                    .text_xs()
                                    .bg(t.accent_solid)
                                    .text_color(gpui::white())
                                    .cursor_pointer()
                                    .on_click(cx.listener(|this, _, _, cx| {
                                        this.open_quick_connect_modal(cx)
                                    }))
                                    .child("Quick Connect"),
                            )
                            .child(
                                div()
                                    .id("terminal-local")
                                    .px_3()
                                    .py_2()
                                    .rounded_lg()
                                    .text_xs()
                                    .bg(t.bg_subtle)
                                    .text_color(t.accent)
                                    .cursor_pointer()
                                    .on_click(cx.listener(|this, _, window, cx| {
                                        this.open_local_shell(None, None, Some(window), cx)
                                    }))
                                    .child("Open local shell"),
                            ),
                    ),
            )
    }
}
