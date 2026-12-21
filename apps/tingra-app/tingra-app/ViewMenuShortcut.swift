//
//  ViewMenuShortcut.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI

/// The keyboard shortcuts of the View menu's window items: Arrange Panels,
/// the Show/Hide items for the preview monitor and each panel, the Panel
/// Layout submenu, and the Tally Border Width submenu.
///
/// Every View-menu item takes a shortcut, however many modifiers that needs,
/// except the items of a list built at run time (a plug-in's panes). The
/// assignments are families, so one key teaches the rest:
///
/// | Items | Keys |
/// | --- | --- |
/// | Arrange Panels | ⌃⌘A |
/// | Show/Hide preview monitor and each panel | ⌃⌘1 – ⌃⌘5, the panel's place in the Standard layout |
/// | Panel layouts | ⌃⌥⌘1 – ⌃⌥⌘4, Reset to Standard ⌃⌥⌘0 |
/// | Tally border widths | ⌥⌘ and the width in points, Hairline ⌥⌘0 |
///
/// None is ⌘ and a digit alone, which stages a shot (``ProductionShortcut``),
/// and none holds Shift with a digit, which AppKit reads as the shifted
/// character on most keyboards. Each is held by two or three modifiers, so a
/// stray key does not rearrange the window mid-show.
enum ViewMenuShortcut {
    /// Arrange Panels, and Stop Arranging Panels while arranging — ⌃⌘A.
    static let arrangePanels = KeyboardShortcut("a", modifiers: [.command, .control])

    /// Show or Hide Preview Monitor — ⌃⌘1, the Monitors panel's place.
    static let previewMonitor = KeyboardShortcut("1", modifiers: panelModifiers)

    /// Reset to Standard in the Panel Layout submenu — ⌃⌥⌘0.
    static let resetPanelLayout = KeyboardShortcut("0", modifiers: layoutModifiers)

    /// Hairline in the Tally Border Width submenu — ⌥⌘0, the width below
    /// one point.
    static let tallyBorderHairline = KeyboardShortcut("0", modifiers: tallyModifiers)

    /// The modifiers of the Show/Hide items: Control and Command.
    private static let panelModifiers: EventModifiers = [.command, .control]

    /// The modifiers of the panel layouts: Control, Option, and Command.
    private static let layoutModifiers: EventModifiers = [.command, .control, .option]

    /// The modifiers of the tally border widths: Option and Command.
    private static let tallyModifiers: EventModifiers = [.command, .option]

    /// A panel's Show or Hide item, keyed by its place in the Standard
    /// layout — ⌃⌘2 Shots through ⌃⌘5 Mixer — or nil for Monitors, which
    /// is never hidden; its place, 1, goes to ``previewMonitor``.
    ///
    /// - Parameter panel: The panel.
    /// - Returns: The item's shortcut, or nil for a panel with no item.
    static func panelVisibility(_ panel: MainWindowPanel) -> KeyboardShortcut? {
        guard panel.isHideable else { return nil }
        return digitShortcut(position(of: panel), modifiers: panelModifiers)
    }

    /// A built-in layout's item, keyed by its place in the submenu —
    /// ⌃⌥⌘1 Standard through ⌃⌥⌘4 Tall Mixer.
    ///
    /// - Parameter builtIn: The built-in layout.
    /// - Returns: The item's shortcut, or nil past a ninth layout.
    static func panelLayout(_ builtIn: BuiltInPanelLayout) -> KeyboardShortcut? {
        guard let index = BuiltInPanelLayout.allCases.firstIndex(of: builtIn) else { return nil }
        return digitShortcut(index + 1, modifiers: layoutModifiers)
    }

    /// A tally border width's item, keyed by the width itself — ⌥⌘1 for
    /// 1 pt through ⌥⌘8 for 8 pt.
    ///
    /// - Parameter width: The width in points.
    /// - Returns: The item's shortcut, or nil for a width that is not a whole
    ///   number from 1 through 9.
    static func tallyBorderWidth(_ width: Double) -> KeyboardShortcut? {
        guard width.rounded() == width, (1...9).contains(width) else { return nil }
        return digitShortcut(Int(width), modifiers: tallyModifiers)
    }

    /// Every shortcut the View menu's window items bind, so a test can hold
    /// them distinct from one another and from the rest of the menu bar.
    static var all: [KeyboardShortcut] {
        [arrangePanels, previewMonitor, resetPanelLayout, tallyBorderHairline]
            + MainWindowPanel.allCases.compactMap(panelVisibility)
            + BuiltInPanelLayout.allCases.compactMap(panelLayout)
            + TallyBorderCommands.widths.compactMap(tallyBorderWidth)
    }

    /// A panel's one-based place in the Standard layout's reading order.
    ///
    /// - Parameter panel: The panel.
    /// - Returns: Its place, 1 for Monitors.
    private static func position(of panel: MainWindowPanel) -> Int {
        (MainWindowPanel.allCases.firstIndex(of: panel) ?? 0) + 1
    }

    /// A digit key held with the given modifiers.
    ///
    /// - Parameters:
    ///   - digit: The digit, 0 through 9.
    ///   - modifiers: The modifiers held with it.
    /// - Returns: The shortcut, or nil for a number that is not one digit.
    private static func digitShortcut(_ digit: Int, modifiers: EventModifiers) -> KeyboardShortcut? {
        guard (0...9).contains(digit), let character = String(digit).first else { return nil }
        return KeyboardShortcut(KeyEquivalent(character), modifiers: modifiers)
    }
}
