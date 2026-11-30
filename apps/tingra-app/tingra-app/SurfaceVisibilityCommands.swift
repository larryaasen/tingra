//
//  SurfaceVisibilityCommands.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-29.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraEventBus

/// The View-menu items that show or hide the main window's **shot bank** and
/// **mixer**. They change only what the operator sees, never the program, so
/// they live in the View menu beside Hide Status Bar rather than in Settings.
///
/// Each title flips, Hide to Show, for the reason ``StatusBarCommands``
/// records: a menu item says what choosing it will do. Neither takes a
/// keyboard shortcut, so a stray key never hides a surface mid-show. The
/// group opens the section Hide Status Bar closes; it is registered just
/// before ``StatusBarCommands`` and carries the section's leading divider.
struct SurfaceVisibilityCommands: Commands {
    /// The engine model, for the items' `tap` events.
    let model: EngineModel

    /// Whether the main window shows the shot bank.
    @Binding var isShotBankVisible: Bool

    /// Whether the main window shows the mixer.
    @Binding var isMixerVisible: Bool

    /// The two items, after a divider that opens their section.
    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Divider()

            Button {
                model.eventBus.tap(
                    "shotBank.menuItem", domain: .platform, params: ["visible": .bool(!isShotBankVisible)])
                isShotBankVisible.toggle()
            } label: {
                if isShotBankVisible {
                    Text("Hide Shot Bank", comment: "View menu item that hides the shot bank under the monitors")
                } else {
                    Text("Show Shot Bank", comment: "View menu item that shows the shot bank under the monitors")
                }
            }

            Button {
                model.eventBus.tap("mixer.menuItem", domain: .platform, params: ["visible": .bool(!isMixerVisible)])
                isMixerVisible.toggle()
            } label: {
                if isMixerVisible {
                    Text("Hide Mixer", comment: "View menu item that hides the main window's mixer")
                } else {
                    Text("Show Mixer", comment: "View menu item that shows the main window's mixer")
                }
            }
        }
    }
}
