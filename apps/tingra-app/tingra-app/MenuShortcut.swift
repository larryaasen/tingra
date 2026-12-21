//
//  MenuShortcut.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI

/// The fixed keyboard shortcuts of the menu-bar items that are neither
/// production controls (``ProductionShortcut``) nor the View menu's window
/// items (``ViewMenuShortcut``): the File menu's, the app menu's, the
/// sidebar's, the inspector's, multiview's, and the layer list's Copy and
/// Paste.
///
/// Each item binds the case's ``shortcut`` and the Shortcuts settings pane
/// prints the same case (``ShortcutListingSection``), so a key the pane
/// lists is the key the item answers to. Every one is the macOS convention
/// for its item, or, for multiview, the secondary-window form ⌥⌘.
enum MenuShortcut: CaseIterable {
    /// File > New Project… — ⌘N.
    case newProject

    /// File > Open… — ⌘O.
    case openProject

    /// File > Save As… — ⇧⌘S.
    case saveProjectAs

    /// File > Close, for a window other than the main one — ⌘W.
    case closeWindow

    /// Tingra > Settings… — ⌘,.
    case settings

    /// Tingra > Quit Tingra — ⌘Q.
    case quit

    /// View > Show or Hide Sidebar — ⌃⌘S.
    case sidebar

    /// View > Show or Hide Inspector — ⌥⌘I.
    case inspector

    /// View > Multiview — ⌥⌘M.
    case multiview

    /// Copy Layer in the layer list — ⌘C, the Edit menu's Copy.
    case copyLayer

    /// Paste Layer in the layer list — ⌘V, the Edit menu's Paste.
    case pasteLayer

    /// The shortcut the item binds.
    var shortcut: KeyboardShortcut {
        switch self {
        case .newProject: KeyboardShortcut("n", modifiers: .command)
        case .openProject: KeyboardShortcut("o", modifiers: .command)
        case .saveProjectAs: KeyboardShortcut("s", modifiers: [.command, .shift])
        case .closeWindow: KeyboardShortcut("w", modifiers: .command)
        case .settings: KeyboardShortcut(",", modifiers: .command)
        case .quit: KeyboardShortcut("q", modifiers: .command)
        case .sidebar: KeyboardShortcut("s", modifiers: [.command, .control])
        case .inspector: KeyboardShortcut("i", modifiers: [.command, .option])
        case .multiview: KeyboardShortcut("m", modifiers: [.command, .option])
        case .copyLayer: KeyboardShortcut("c", modifiers: .command)
        case .pasteLayer: KeyboardShortcut("v", modifiers: .command)
        }
    }

    /// The item's name as the Shortcuts pane prints it: the menu item's own
    /// title, or, for an item whose title flips between Show and Hide, both.
    var name: Text {
        switch self {
        case .newProject:
            Text("New Project…", comment: "File menu item making a new project at a chosen location")
        case .openProject:
            Text("Open…", comment: "File menu item opening a project file")
        case .saveProjectAs:
            Text("Save As…", comment: "File menu item writing the open project to a new file and continuing there")
        case .closeWindow:
            Text("Close", comment: "File menu item closing the frontmost window, when it is not the main window")
        case .settings:
            Text("Settings…", comment: "App menu item that opens the settings window")
        case .quit:
            Text("Quit Tingra", comment: "App menu item that quits the app")
        case .sidebar:
            Text("Show or Hide Sidebar", comment: "Shortcuts settings: name of the View menu's sidebar item")
        case .inspector:
            Text("Show or Hide Inspector", comment: "Shortcuts settings: name of the View menu's inspector item")
        case .multiview:
            Text("Multiview", comment: "Title of the multiview monitoring window, and its View-menu command")
        case .copyLayer:
            Text("Copy Layer", comment: "Layer context menu item copying the layer to the pasteboard")
        case .pasteLayer:
            Text(
                "Paste Layer",
                comment: "Layer context menu item and undo action name: the copied layer is pasted into the shot")
        }
    }
}

extension KeyboardShortcut {
    /// The shortcut as macOS prints it in a menu: the modifier glyphs in the
    /// system's order (⌃⌥⇧⌘), then the key, a letter in capitals and the
    /// named keys by their glyphs.
    var symbol: String {
        let keyLabel =
            switch key {
            case .return: "↩"
            case .delete: "⌫"
            case .deleteForward: "⌦"
            case .escape: "⎋"
            case .tab: "⇥"
            case .space: "Space"
            case .upArrow: "↑"
            case .downArrow: "↓"
            case .leftArrow: "←"
            case .rightArrow: "→"
            default: String(key.character).uppercased()
            }
        return ProductionShortcut.symbol(modifiers: modifiers, keyLabel: keyLabel)
    }
}
