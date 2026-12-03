#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod app;
mod backend;
mod command_suggestions;
mod diagnostics;
mod icons;
mod keybindings;
mod local_shell;
mod modals;
mod motion;
mod operations;
mod settings_view;
mod sftp;
mod sftp_compare;
mod split_tree;
mod studio;
mod terminal;
mod text_field;
mod theme;
mod tooltip;
mod views;

use gpui::{
    App, Application, Bounds, TitlebarOptions, WindowBounds, WindowOptions, prelude::*, px, size,
};

use crate::app::StermAdminApp;
use crate::backend::BackendServices;
use crate::icons::StermAssets;

fn main() {
    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| "off,sterm_gpui=info".into()),
        )
        .init();

    let (services, ui_rx) = BackendServices::init();

    Application::new()
        .with_assets(StermAssets)
        .run(move |cx: &mut App| {
            if let Err(error) = cx.text_system().add_fonts(vec![
                std::borrow::Cow::Borrowed(include_bytes!("../assets/fonts/Inter.ttf")),
                std::borrow::Cow::Borrowed(include_bytes!("../assets/fonts/JetBrainsMono.ttf")),
            ]) {
                tracing::warn!(%error, "Could not load studio fonts");
            }
            let bounds = Bounds::centered(None, size(px(1320.0), px(840.0)), cx);
            let services_clone = services.clone();

            cx.open_window(
                WindowOptions {
                    window_bounds: Some(WindowBounds::Windowed(bounds)),
                    titlebar: Some(TitlebarOptions {
                        title: Some("STerm SSH — Admin Studio".into()),
                        appears_transparent: cfg!(target_os = "windows"),
                        traffic_light_position: None,
                    }),
                    ..Default::default()
                },
                move |_window, cx| cx.new(|cx| StermAdminApp::new(services_clone, ui_rx, cx)),
            )
            .expect("failed to open STerm GPUI window");

            cx.activate(true);
        });
}
