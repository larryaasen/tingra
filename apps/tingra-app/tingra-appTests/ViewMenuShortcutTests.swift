//
//  ViewMenuShortcutTests.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import Testing

@testable import TingraApp

@MainActor
@Suite("ViewMenuShortcut")
struct ViewMenuShortcutTests {
    /// A shortcut as one comparable string: its modifiers and its key.
    ///
    /// - Parameter shortcut: The shortcut.
    /// - Returns: The string two equal shortcuts share.
    private func combination(_ shortcut: KeyboardShortcut) -> String {
        "\(shortcut.modifiers.rawValue)-\(shortcut.key.character)"
    }

    /// The shortcuts the rest of the menu bar binds, the system's own View
    /// menu items (Enter Full Screen, Show Toolbar) among them.
    private var otherMenuShortcuts: [KeyboardShortcut] {
        var shortcuts = ProductionShortcut.allCases.compactMap(\.shortcut)
        shortcuts += (0..<ProductionShortcut.stageShotLimit).compactMap(ProductionShortcut.stageShotShortcut)
        shortcuts += LayerArrangeCommand.allCases.compactMap(\.shortcut)
        shortcuts += [
            KeyboardShortcut("m", modifiers: [.command, .option]),
            KeyboardShortcut("s", modifiers: [.command, .control]),
            KeyboardShortcut("i", modifiers: [.command, .option]),
            KeyboardShortcut("q", modifiers: .command),
            KeyboardShortcut(",", modifiers: .command),
            KeyboardShortcut("n", modifiers: .command),
            KeyboardShortcut("o", modifiers: .command),
            KeyboardShortcut("s", modifiers: [.command, .shift]),
            KeyboardShortcut("w", modifiers: .command),
            KeyboardShortcut("c", modifiers: .command),
            KeyboardShortcut("v", modifiers: .command),
            KeyboardShortcut("f", modifiers: [.command, .control]),
            KeyboardShortcut("t", modifiers: [.command, .option]),
        ]
        return shortcuts
    }

    @Test("every View menu window item has a shortcut, and no two share one")
    func everyItemHasADistinctShortcut() {
        let hideable = MainWindowPanel.allCases.filter(\.isHideable)
        let expectedCount = 4 + hideable.count + BuiltInPanelLayout.allCases.count + TallyBorderCommands.widths.count
        #expect(ViewMenuShortcut.all.count == expectedCount)
        #expect(Set(ViewMenuShortcut.all.map(combination)).count == expectedCount)
        for width in TallyBorderCommands.widths {
            #expect(ViewMenuShortcut.tallyBorderWidth(width) != nil)
        }
        for builtIn in BuiltInPanelLayout.allCases {
            #expect(ViewMenuShortcut.panelLayout(builtIn) != nil)
        }
    }

    @Test("no View menu shortcut takes a key the rest of the menu bar binds")
    func noShortcutCollidesWithTheMenuBar() {
        let taken = Set(otherMenuShortcuts.map(combination))
        for shortcut in ViewMenuShortcut.all {
            #expect(!taken.contains(combination(shortcut)), "\(combination(shortcut)) is already bound")
        }
    }

    @Test("every shortcut holds at least two modifiers and never Shift")
    func everyShortcutHoldsTwoModifiersWithoutShift() {
        for shortcut in ViewMenuShortcut.all {
            #expect(shortcut.modifiers.contains(.command))
            #expect(!shortcut.modifiers.contains(.shift))
            #expect(shortcut.modifiers != .command)
        }
    }

    @Test("the preview monitor and the panels take ⌃⌘ and their place in the Standard layout")
    func panelsTakeTheirPlace() {
        #expect(ViewMenuShortcut.previewMonitor == KeyboardShortcut("1", modifiers: [.command, .control]))
        #expect(ViewMenuShortcut.panelVisibility(.shots) == KeyboardShortcut("2", modifiers: [.command, .control]))
        #expect(ViewMenuShortcut.panelVisibility(.mixer) == KeyboardShortcut("5", modifiers: [.command, .control]))
        #expect(ViewMenuShortcut.panelVisibility(.monitors) == nil)
    }

    @Test("the layouts take ⌃⌥⌘ and their place in the submenu, Reset to Standard ⌃⌥⌘0")
    func layoutsTakeTheirPlace() {
        let modifiers: EventModifiers = [.command, .control, .option]
        #expect(ViewMenuShortcut.panelLayout(.standard) == KeyboardShortcut("1", modifiers: modifiers))
        #expect(ViewMenuShortcut.panelLayout(.tallMixer) == KeyboardShortcut("4", modifiers: modifiers))
        #expect(ViewMenuShortcut.resetPanelLayout == KeyboardShortcut("0", modifiers: modifiers))
    }

    @Test("a tally border width takes ⌥⌘ and its points, Hairline ⌥⌘0")
    func tallyWidthsTakeTheirPoints() {
        #expect(ViewMenuShortcut.tallyBorderWidth(6) == KeyboardShortcut("6", modifiers: [.command, .option]))
        #expect(ViewMenuShortcut.tallyBorderHairline == KeyboardShortcut("0", modifiers: [.command, .option]))
    }

    @Test("a width that is not a whole number from 1 through 9 has no shortcut")
    func otherWidthsHaveNone() {
        #expect(ViewMenuShortcut.tallyBorderWidth(1.5) == nil)
        #expect(ViewMenuShortcut.tallyBorderWidth(0) == nil)
        #expect(ViewMenuShortcut.tallyBorderWidth(10) == nil)
    }

    @Test("Arrange Panels is ⌃⌘A")
    func arrangePanelsIsControlCommandA() {
        #expect(ViewMenuShortcut.arrangePanels == KeyboardShortcut("a", modifiers: [.command, .control]))
    }
}
