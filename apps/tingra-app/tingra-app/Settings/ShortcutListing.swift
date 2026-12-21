//
//  ShortcutListing.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraAppPlugInKit

/// One row of the Shortcuts settings pane: what a shortcut does and its keys.
struct ShortcutListing: Identifiable {
    /// A stable identity for the row, which tests read.
    let id: String

    /// The action's name: the menu item's title, or both titles of an item
    /// that flips between Show and Hide.
    let name: Text

    /// A line beneath the name saying more, or nil for a name that says
    /// enough on its own.
    let detail: Text?

    /// The keys as macOS prints them.
    let symbol: String
}

/// A titled group of the Shortcuts settings pane's rows, by the menu or the
/// control that binds them.
///
/// **Every shortcut the app binds is listed, and each row is read from the
/// same value its item binds** (``ProductionShortcut``,
/// ``ViewMenuShortcut``, ``MenuShortcut``, ``LayerArrangeCommand``, and a
/// plug-in's declared command), so the pane cannot print a key that does
/// nothing or miss one that works. The system's own items (Enter Full
/// Screen, Show Toolbar, Hide Tingra) are macOS's to bind and are left out.
struct ShortcutListingSection: Identifiable {
    /// A stable identity for the section, which tests read.
    let id: String

    /// The section's heading: the menu the items are in, or Production for
    /// the switching and output controls.
    let title: Text

    /// The rows, in menu order.
    let rows: [ShortcutListing]

    /// The built-in sections, in the order the pane prints them: the
    /// production controls first, then the menus left to right, the app
    /// menu last.
    static var builtIn: [ShortcutListingSection] {
        [production, file, view, panelLayout, tallyBorderWidth, layer, app]
    }

    /// The Plug-ins section: every plug-in command that declares a shortcut,
    /// named by the command with its plug-in beneath, or nil when none does.
    ///
    /// - Parameter commands: The registered plug-in commands.
    /// - Returns: The section, or nil for no rows.
    static func plugIns(_ commands: [RegisteredCommand]) -> ShortcutListingSection? {
        let rows = commands.compactMap { command -> ShortcutListing? in
            guard let shortcut = command.descriptor.shortcut.flatMap(PlugInShortcut.keyboardShortcut) else {
                return nil
            }
            return ShortcutListing(
                id: command.id,
                name: Text(verbatim: command.descriptor.title),
                detail: Text(verbatim: command.plugInName),
                symbol: shortcut.symbol
            )
        }
        guard !rows.isEmpty else { return nil }
        return ShortcutListingSection(
            id: "plugIns",
            title: Text("Plug-ins", comment: "Title of the Plug-ins menu, one submenu per plug-in with commands"),
            rows: rows
        )
    }

    /// The production controls: staging, taking, fading, going live,
    /// recording, and the snapshot.
    private static var production: ShortcutListingSection {
        ShortcutListingSection(
            id: "production",
            title: Text(
                "Production",
                comment: "Shortcuts settings: heading over the switching, streaming, and recording shortcuts"),
            rows: ProductionShortcut.allCases.filter { $0 != .toggleStatusBar }.map(row)
        )
    }

    /// The File menu's items.
    private static var file: ShortcutListingSection {
        ShortcutListingSection(
            id: "file",
            title: Text("File", comment: "Shortcuts settings: heading over the File menu's shortcuts"),
            rows: [.newProject, .openProject, .saveProjectAs, .closeWindow].map(row)
        )
    }

    /// The View menu's items, outside its two submenus.
    private static var view: ShortcutListingSection {
        var rows = [row(.sidebar), row(.inspector)]
        rows.append(
            ShortcutListing(
                id: "arrangePanels",
                name: Text(
                    "Arrange Panels",
                    comment: "View menu item that enters Arrange mode, where the main window's panels move"),
                detail: nil,
                symbol: ViewMenuShortcut.arrangePanels.symbol
            )
        )
        rows.append(
            ShortcutListing(
                id: "previewMonitor",
                name: Text(
                    "Show or Hide Preview Monitor",
                    comment: "Shortcuts settings: name of the View menu's preview monitor item"),
                detail: nil,
                symbol: ViewMenuShortcut.previewMonitor.symbol
            )
        )
        rows += MainWindowPanel.allCases.compactMap { panel in
            ViewMenuShortcut.panelVisibility(panel).map { shortcut in
                ShortcutListing(
                    id: "panel.\(panel.rawValue)",
                    name: visibilityName(for: panel),
                    detail: nil,
                    symbol: shortcut.symbol
                )
            }
        }
        rows.append(row(.toggleStatusBar))
        rows.append(row(.multiview))
        return ShortcutListingSection(
            id: "view",
            title: Text("View", comment: "Shortcuts settings: heading over the View menu's shortcuts"),
            rows: rows
        )
    }

    /// The View menu's Panel Layout submenu.
    private static var panelLayout: ShortcutListingSection {
        var rows = BuiltInPanelLayout.allCases.compactMap { builtIn in
            ViewMenuShortcut.panelLayout(builtIn).map { shortcut in
                ShortcutListing(
                    id: "panelLayout.\(builtIn.rawValue)",
                    name: PanelCommands.title(for: builtIn),
                    detail: nil,
                    symbol: shortcut.symbol
                )
            }
        }
        rows.append(
            ShortcutListing(
                id: "panelLayout.reset",
                name: Text(
                    "Reset to Standard",
                    comment: "Panel Layout submenu item that restores the Standard layout and shows every panel"),
                detail: nil,
                symbol: ViewMenuShortcut.resetPanelLayout.symbol
            )
        )
        return ShortcutListingSection(
            id: "panelLayout",
            title: Text(
                "Panel Layout", comment: "View menu submenu choosing how the main window's panels are arranged"),
            rows: rows
        )
    }

    /// The View menu's Tally Border Width submenu.
    private static var tallyBorderWidth: ShortcutListingSection {
        var rows = [
            ShortcutListing(
                id: "tallyBorderWidth.hairline",
                name: Text(
                    "Hairline",
                    comment:
                        "View menu: the thinnest tally border, one pixel on any display, in the Tally Border Width submenu"
                ),
                detail: nil,
                symbol: ViewMenuShortcut.tallyBorderHairline.symbol
            )
        ]
        rows += TallyBorderCommands.widths.compactMap { width in
            ViewMenuShortcut.tallyBorderWidth(width).map { shortcut in
                ShortcutListing(
                    id: "tallyBorderWidth.\(Int(width))",
                    name: Text(
                        "\(Int(width)) pt",
                        comment: "View menu: a tally border width in points, in the Tally Border Width submenu"),
                    detail: nil,
                    symbol: shortcut.symbol
                )
            }
        }
        return ShortcutListingSection(
            id: "tallyBorderWidth",
            title: Text(
                "Tally Border Width",
                comment:
                    "View menu: the submenu of widths for every tally border, on the monitors, the shot bank, and the multiview"
            ),
            rows: rows
        )
    }

    /// The Layer menu's items, then the layer list's Copy and Paste.
    /// Delete Layer has no key in the menu bar, but the layer list answers
    /// to Delete, so the row prints that with where it works.
    private static var layer: ShortcutListingSection {
        var rows = LayerArrangeCommand.allCases.compactMap { command -> ShortcutListing? in
            guard let shortcut = command.shortcut(on: .contextMenu) else { return nil }
            return ShortcutListing(
                id: "layer.\(command.rawValue)",
                name: command.title,
                detail: command == .delete
                    ? Text("In the layer list", comment: "Shortcuts settings: where the Delete key deletes a layer")
                    : nil,
                symbol: shortcut.symbol
            )
        }
        rows += [row(.copyLayer), row(.pasteLayer)]
        return ShortcutListingSection(
            id: "layer",
            title: Text("Layer", comment: "Title of the Layer menu, arranging the selected layer"),
            rows: rows
        )
    }

    /// The app menu's items, under the app's name.
    private static var app: ShortcutListingSection {
        ShortcutListingSection(id: "app", title: Text(verbatim: "Tingra"), rows: [row(.settings), row(.quit)])
    }

    /// A production shortcut's row, with its line of detail.
    ///
    /// - Parameter shortcut: The production shortcut.
    /// - Returns: The row.
    private static func row(_ shortcut: ProductionShortcut) -> ShortcutListing {
        ShortcutListing(id: shortcut.rawValue, name: shortcut.name, detail: shortcut.detail, symbol: shortcut.symbol)
    }

    /// A menu item's row.
    ///
    /// - Parameter shortcut: The menu item's shortcut.
    /// - Returns: The row.
    private static func row(_ shortcut: MenuShortcut) -> ShortcutListing {
        ShortcutListing(
            id: "\(shortcut)", name: shortcut.name, detail: nil, symbol: shortcut.shortcut.symbol)
    }

    /// The name a panel's Show or Hide item is listed under.
    ///
    /// - Parameter panel: A hideable panel.
    /// - Returns: The name.
    private static func visibilityName(for panel: MainWindowPanel) -> Text {
        switch panel {
        case .monitors:
            Text("Monitors", comment: "Title of the main window panel holding the preview and program monitors")
        case .shots:
            Text("Show or Hide Shots Panel", comment: "Shortcuts settings: name of the View menu's Shots panel item")
        case .transition:
            Text(
                "Show or Hide Transition Panel",
                comment: "Shortcuts settings: name of the View menu's Transition panel item")
        case .layers:
            Text("Show or Hide Layers Panel", comment: "Shortcuts settings: name of the View menu's Layers panel item")
        case .mixer:
            Text("Show or Hide Mixer Panel", comment: "Shortcuts settings: name of the View menu's Mixer panel item")
        }
    }
}
