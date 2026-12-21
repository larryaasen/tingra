//
//  ShortcutListingTests.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import Testing
import TingraAppPlugInKit
import TingraPlugInKit

@testable import TingraApp

@MainActor
@Suite("ShortcutListing")
struct ShortcutListingTests {
    /// Every row of the built-in sections.
    private var rows: [ShortcutListing] {
        ShortcutListingSection.builtIn.flatMap(\.rows)
    }

    @Test("the sections read Production, then the menus left to right, the app menu last")
    func sectionOrder() {
        #expect(
            ShortcutListingSection.builtIn.map(\.id) == [
                "production", "file", "view", "panelLayout", "tallyBorderWidth", "layer", "app",
            ])
    }

    @Test("every View menu window shortcut is listed")
    func everyViewMenuShortcutIsListed() {
        let symbols = Set(rows.map(\.symbol))
        for shortcut in ViewMenuShortcut.all {
            #expect(symbols.contains(shortcut.symbol), "\(shortcut.symbol) is not listed")
        }
    }

    @Test("every fixed menu shortcut and every production shortcut is listed")
    func everyMenuAndProductionShortcutIsListed() {
        let symbols = Set(rows.map(\.symbol))
        for shortcut in MenuShortcut.allCases {
            #expect(symbols.contains(shortcut.shortcut.symbol), "\(shortcut) is not listed")
        }
        for shortcut in ProductionShortcut.allCases {
            #expect(symbols.contains(shortcut.symbol), "\(shortcut) is not listed")
        }
    }

    @Test("the status bar is listed with the View menu, not the production controls")
    func statusBarIsInTheViewSection() {
        let sections = Dictionary(uniqueKeysWithValues: ShortcutListingSection.builtIn.map { ($0.id, $0) })
        #expect(sections["view"]?.rows.contains { $0.id == ProductionShortcut.toggleStatusBar.rawValue } == true)
        #expect(sections["production"]?.rows.contains { $0.id == ProductionShortcut.toggleStatusBar.rawValue } == false)
    }

    @Test("no two rows share an identity")
    func rowIdentitiesAreDistinct() {
        #expect(Set(rows.map(\.id)).count == rows.count)
    }

    @Test("Delete Layer is listed under the Delete key, which the layer list answers to")
    func deleteLayerIsListed() {
        let delete = rows.first { $0.id == "layer.\(LayerArrangeCommand.delete.rawValue)" }
        #expect(delete?.symbol == "⌫")
        #expect(delete?.detail != nil)
    }

    @Test("shortcuts print as macOS menus print them")
    func symbolsMatchTheMenuBar() {
        #expect(MenuShortcut.saveProjectAs.shortcut.symbol == "⇧⌘S")
        #expect(MenuShortcut.sidebar.shortcut.symbol == "⌃⌘S")
        #expect(MenuShortcut.settings.shortcut.symbol == "⌘,")
        #expect(ViewMenuShortcut.resetPanelLayout.symbol == "⌃⌥⌘0")
        #expect(KeyboardShortcut(.return, modifiers: .command).symbol == "⌘↩")
    }

    @Test("a plug-in command with a shortcut is listed under its plug-in; one without is not")
    func plugInCommandsWithShortcutsAreListed() throws {
        let withShortcut = Self.command(
            id: "show", shortcut: ShortcutDescriptor(key: "n", modifiers: [.command, .option]))
        let without = Self.command(id: "hide", shortcut: nil)

        let section = try #require(ShortcutListingSection.plugIns([withShortcut, without]))
        #expect(section.rows.map(\.id) == [withShortcut.id])
        #expect(section.rows.first?.symbol == "⌥⌘N")
        #expect(ShortcutListingSection.plugIns([without]) == nil)
    }

    /// A registered plug-in command.
    ///
    /// - Parameters:
    ///   - id: The command's identifier.
    ///   - shortcut: The shortcut it declares, or nil for none.
    /// - Returns: The command.
    private static func command(id: String, shortcut: ShortcutDescriptor?) -> RegisteredCommand {
        RegisteredCommand(
            plugIn: PlugInID(rawValue: "com.example.notes"), plugInName: "Notes",
            descriptor: CommandDescriptor(id: CommandID(rawValue: id), title: "Show Notes", shortcut: shortcut)
        )
    }
}
