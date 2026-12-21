//
//  PanelCommands.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-29.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraEventBus

/// The View-menu items that arrange the main window's **panels**: Arrange
/// Panels, which enters Arrange mode, the Panel Layout submenu (the built-in
/// layouts and Reset to Standard), one Show or Hide item for the preview
/// monitor, and one for every panel but Monitors. They change only what the operator
/// sees, never the program, so they live in the View menu beside Hide Status
/// Bar rather than in Settings (ARCHITECTURE.md, "Main window panels").
///
/// Each Show/Hide title flips, Hide to Show, for the reason
/// ``StatusBarCommands`` records: a menu item says what choosing it will do.
/// Every item takes a shortcut from ``ViewMenuShortcut``, each held by two or
/// three modifiers so a stray key does not rearrange the window mid-show. The group opens the section Hide Status Bar closes; it is
/// registered just before ``StatusBarCommands`` and carries the section's
/// leading divider.
struct PanelCommands: Commands {
    /// The engine model, for the items' `tap` events.
    let model: EngineModel

    /// The main window's panel layout and Arrange mode, owned by the app
    /// scene.
    let panels: PanelArrangement

    /// The layout the items read.
    private var layout: PanelLayout {
        panels.layout
    }

    /// The submenu and the Show/Hide items, after a divider that opens their
    /// section.
    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Divider()

            Button {
                model.eventBus.tap(
                    "arrangePanels.menuItem", domain: .platform, params: ["arranging": .bool(!panels.isArranging)])
                if panels.isArranging {
                    panels.endArranging()
                } else {
                    panels.beginArranging()
                }
            } label: {
                if panels.isArranging {
                    Text("Stop Arranging Panels", comment: "View menu item that ends Arrange mode")
                } else {
                    Text(
                        "Arrange Panels",
                        comment: "View menu item that enters Arrange mode, where the main window's panels move")
                }
            }
            .keyboardShortcut(ViewMenuShortcut.arrangePanels)

            Menu {
                ForEach(BuiltInPanelLayout.allCases, id: \.self) { builtIn in
                    Toggle(isOn: arrangeBinding(builtIn)) {
                        Self.title(for: builtIn)
                    }
                    .keyboardShortcut(ViewMenuShortcut.panelLayout(builtIn))
                }

                Divider()

                Button {
                    model.eventBus.tap("panelLayoutReset.menuItem", domain: .platform)
                    panels.apply(.standard)
                } label: {
                    Text(
                        "Reset to Standard",
                        comment: "Panel Layout submenu item that restores the Standard layout and shows every panel")
                }
                .keyboardShortcut(ViewMenuShortcut.resetPanelLayout)
            } label: {
                Text("Panel Layout", comment: "View menu submenu choosing how the main window's panels are arranged")
            }

            // Its own choice, not the switching mode's: preview still holds
            // the staged shot in Take to Program, and the monitors must not
            // change size because a click's meaning did.
            Button {
                let isHidden = layout.isPreviewMonitorHidden
                model.eventBus.tap("previewMonitor.menuItem", domain: .platform, params: ["visible": .bool(isHidden)])
                var changed = layout
                changed.isPreviewMonitorHidden = !isHidden
                panels.apply(changed)
            } label: {
                if layout.isPreviewMonitorHidden {
                    Text(
                        "Show Preview Monitor",
                        comment: "View menu item that shows the main window's preview monitor beside program")
                } else {
                    Text(
                        "Hide Preview Monitor",
                        comment: "View menu item that hides the main window's preview monitor, enlarging program")
                }
            }
            .keyboardShortcut(ViewMenuShortcut.previewMonitor)

            ForEach(MainWindowPanel.allCases.filter(\.isHideable), id: \.self) { panel in
                Button {
                    let isHidden = layout.isHidden(panel)
                    model.eventBus.tap(
                        "panelVisibility.menuItem",
                        domain: .platform,
                        params: ["panel": .string(panel.rawValue), "visible": .bool(isHidden)]
                    )
                    var changed = layout
                    changed.setHidden(panel, !isHidden)
                    panels.apply(changed)
                } label: {
                    Self.visibilityTitle(for: panel, isHidden: layout.isHidden(panel))
                }
                .keyboardShortcut(ViewMenuShortcut.panelVisibility(panel))
            }
        }
    }

    /// A built-in layout's item: checked while the panels sit in its rows,
    /// and choosing it arranges them so, keeping hidden panels hidden.
    ///
    /// - Parameter builtIn: The built-in layout.
    /// - Returns: The item's binding.
    private func arrangeBinding(_ builtIn: BuiltInPanelLayout) -> Binding<Bool> {
        Binding {
            layout.isArranged(as: builtIn)
        } set: { _ in
            model.eventBus.tap("panelLayout.menuItem", domain: .platform, params: ["layout": .string(builtIn.rawValue)])
            var arranged = layout
            arranged.arrange(as: builtIn)
            panels.apply(arranged)
        }
    }

    /// The localized name of a built-in layout.
    ///
    /// - Parameter builtIn: The built-in layout.
    /// - Returns: Its name in the Panel Layout submenu.
    static func title(for builtIn: BuiltInPanelLayout) -> Text {
        switch builtIn {
        case .standard:
            Text("Standard", comment: "Panel Layout submenu item: one main window panel per row")
        case .sideBySide:
            Text("Side by Side", comment: "Panel Layout submenu item: the short main window panels in pairs")
        case .mixerFocus:
            Text("Mixer Focus", comment: "Panel Layout submenu item: the mixer on a full-width row of its own")
        case .tallMixer:
            Text(
                "Tall Mixer",
                comment: "Panel Layout submenu item: the mixer at full height beside the Shots and Layers panels")
        }
    }

    /// The Show or Hide title for a panel, saying what choosing it will do.
    /// Whole phrases rather than a verb and a name, so each language can
    /// order them its own way.
    ///
    /// - Parameters:
    ///   - panel: The panel.
    ///   - isHidden: Whether it is hidden now.
    /// - Returns: The item's title.
    private static func visibilityTitle(for panel: MainWindowPanel, isHidden: Bool) -> Text {
        switch (panel, isHidden) {
        case (.monitors, _):
            Text("Monitors", comment: "Title of the main window panel holding the preview and program monitors")
        case (.shots, false):
            Text("Hide Shots Panel", comment: "View menu item that hides the main window's Shots panel")
        case (.shots, true):
            Text("Show Shots Panel", comment: "View menu item that shows the main window's Shots panel")
        case (.transition, false):
            Text("Hide Transition Panel", comment: "View menu item that hides the main window's Transition panel")
        case (.transition, true):
            Text("Show Transition Panel", comment: "View menu item that shows the main window's Transition panel")
        case (.layers, false):
            Text("Hide Layers Panel", comment: "View menu item that hides the main window's Layers panel")
        case (.layers, true):
            Text("Show Layers Panel", comment: "View menu item that shows the main window's Layers panel")
        case (.mixer, false):
            Text("Hide Mixer Panel", comment: "View menu item that hides the main window's Mixer panel")
        case (.mixer, true):
            Text("Show Mixer Panel", comment: "View menu item that shows the main window's Mixer panel")
        }
    }
}
