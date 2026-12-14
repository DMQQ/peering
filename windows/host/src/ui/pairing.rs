//! The pairing window (Windows only). Unverified: written against the egui 0.31 API and not run on Windows. It draws
//! the values `UiModel` gives and returns the commands the buttons chose.

use eframe::egui;

use super::model::{PairedListReset, PairingPanel, UiModel};
use super::qr::modules_for;
use super::theme;
use crate::runtime::RuntimeCommand;
use crate::strings;

const QR_SIDE: f32 = 240.0;
const QUIET_ZONE_MODULES: usize = 4;

pub fn show(ui: &mut egui::Ui, model: &UiModel, now_unix: u64, reset_asked: &mut bool, commands: &mut Vec<RuntimeCommand>) {
    theme::card(ui, |ui| {
        theme::title(ui, strings::PAIRING_TITLE);
        show_panel(ui, model);
    });
    if !model.approvals(now_unix).is_empty() {
        theme::card(ui, |ui| show_approvals(ui, model, now_unix, commands));
    }
    theme::card(ui, |ui| {
        show_devices(ui, model, now_unix, commands);
        show_reset(ui, model, reset_asked, commands);
    });
}

fn show_panel(ui: &mut egui::Ui, model: &UiModel) {
    match model.panel() {
        PairingPanel::NotHosting => {
            ui.label(theme::muted(strings::NEEDS_HOSTING));
        }
        PairingPanel::Ready { host_qr } => {
            ui.label(theme::muted(strings::SCAN_TO_FIND_HOST));
            centered(ui, |ui| draw_qr(ui, &host_qr));
        }
        PairingPanel::Pairing { code, client_name, code_qr, via_relay } => {
            ui.label(theme::muted(&strings::pairing_with(&client_name)));
            centered(ui, |ui| {
                ui.label(egui::RichText::new(code).size(44.0).strong().monospace().color(egui::Color32::WHITE));
            });
            theme::hint(ui, strings::CODE_HEADING);
            centered(ui, |ui| draw_qr(ui, &code_qr));
            if via_relay {
                theme::hint(ui, strings::RELAY_PAIRING_NOTE);
            }
        }
    }
}

fn centered(ui: &mut egui::Ui, add_contents: impl FnOnce(&mut egui::Ui)) {
    ui.vertical_centered(add_contents);
}

fn show_approvals(ui: &mut egui::Ui, model: &UiModel, now_unix: u64, commands: &mut Vec<RuntimeCommand>) {
    theme::title(ui, strings::APPROVALS_HEADING);
    // The countdown moves each second, and nothing else on this screen changes to repaint it.
    ui.ctx().request_repaint_after(std::time::Duration::from_secs(1));
    for approval in model.approvals(now_unix) {
        ui.label(approval.prompt);
        theme::hint(ui, &approval.countdown);
        ui.horizontal(|ui| {
            if theme::primary_button(ui, strings::APPROVE).clicked() {
                commands.push(approval.approve);
            }
            if ui.button(strings::DECLINE).clicked() {
                commands.push(approval.decline);
            }
        });
    }
}

fn show_devices(ui: &mut egui::Ui, model: &UiModel, now_unix: u64, commands: &mut Vec<RuntimeCommand>) {
    theme::title(ui, strings::DEVICES_HEADING);
    let devices = model.devices(now_unix);
    if devices.is_empty() {
        ui.label(theme::muted(strings::NO_DEVICES));
    }
    for device in devices {
        ui.horizontal(|ui| {
            ui.vertical(|ui| {
                ui.label(egui::RichText::new(device.name).color(egui::Color32::WHITE));
                theme::hint(ui, &device.last_seen);
            });
            ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                if ui.button(strings::FORGET).clicked() {
                    commands.push(device.forget);
                }
            });
        });
    }
}

fn show_reset(ui: &mut egui::Ui, model: &UiModel, asked: &mut bool, commands: &mut Vec<RuntimeCommand>) {
    match model.paired_list_reset(*asked) {
        PairedListReset::Hidden => *asked = false,
        PairedListReset::Offered => {
            if ui.button(strings::RESET_PAIRED_DEVICES).clicked() {
                *asked = true;
            }
        }
        PairedListReset::Confirming => {
            ui.label(strings::RESET_PAIRED_DEVICES_WARNING);
            if ui.button(strings::RESET_CONFIRM).clicked() {
                commands.push(RuntimeCommand::ResetPairedDevices);
                *asked = false;
            }
            if ui.button(strings::RESET_CANCEL).clicked() {
                *asked = false;
            }
        }
    }
}

fn draw_qr(ui: &mut egui::Ui, content: &str) {
    let Some(modules) = modules_for(content) else {
        ui.label(strings::CODE_TOO_LONG);
        return;
    };
    let span = modules.width + 2 * QUIET_ZONE_MODULES;
    let cell = QR_SIDE / span as f32;
    let (rect, _response) = ui.allocate_exact_size(egui::vec2(QR_SIDE, QR_SIDE), egui::Sense::hover());
    let painter = ui.painter_at(rect);
    painter.rect_filled(rect, 0.0, egui::Color32::WHITE);
    for y in 0..modules.width {
        for x in 0..modules.width {
            if !modules.is_dark(x, y) {
                continue;
            }
            let origin = rect.min
                + egui::vec2((x + QUIET_ZONE_MODULES) as f32 * cell, (y + QUIET_ZONE_MODULES) as f32 * cell);
            let module = egui::Rect::from_min_size(origin, egui::vec2(cell, cell));
            painter.rect_filled(module, 0.0, egui::Color32::BLACK);
        }
    }
}
