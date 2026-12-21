//
//  WindowLayoutPreferencesTests.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-07.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Foundation
import Testing

@testable import TingraApp

/// The main window's column visibility and panel layout, persisted per Mac.
@Suite("WindowLayoutPreferences")
struct WindowLayoutPreferencesTests {
    /// What the visibility keys the panel layout replaced held, and the
    /// panels that should come out hidden.
    struct LegacyVisibility: Sendable {
        /// The stored shot bank visibility.
        let shotBank: Bool

        /// The stored mixer visibility.
        let mixer: Bool

        /// The panels the migrated layout hides.
        let hidden: Set<MainWindowPanel>
    }

    /// A store over a throwaway defaults suite, so no test touches the
    /// developer's own window layout.
    private static func makeStore(suiteName: String) throws -> WindowLayoutPreferences {
        WindowLayoutPreferences(defaults: try #require(UserDefaults(suiteName: suiteName)))
    }

    @Test("the inspector column is shown on a fresh install")
    func inspectorShownByDefault() throws {
        let suiteName = "WindowLayoutPreferencesTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        #expect(try Self.makeStore(suiteName: suiteName).isInspectorPresented)
    }

    @Test("a hidden inspector column stays hidden for the next launch")
    func hiddenInspectorPersists() throws {
        let suiteName = "WindowLayoutPreferencesTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        try Self.makeStore(suiteName: suiteName).setInspectorPresented(false)

        // A second store over the same suite stands in for the next launch.
        #expect(try Self.makeStore(suiteName: suiteName).isInspectorPresented == false)
    }

    @Test("showing the inspector column again is remembered too")
    func shownInspectorPersists() throws {
        let suiteName = "WindowLayoutPreferencesTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let store = try Self.makeStore(suiteName: suiteName)

        store.setInspectorPresented(false)
        store.setInspectorPresented(true)

        #expect(try Self.makeStore(suiteName: suiteName).isInspectorPresented)
    }

    @Test("the panel layout is Standard with every panel shown on a fresh install")
    func panelLayoutStandardByDefault() throws {
        let suiteName = "WindowLayoutPreferencesTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        #expect(try Self.makeStore(suiteName: suiteName).loadPanelLayout() == .standard)
    }

    @Test("a stored panel layout comes back for the next launch")
    func panelLayoutPersists() throws {
        let suiteName = "WindowLayoutPreferencesTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        var layout = PanelLayout(.sideBySide)
        layout.setHidden(.layers, true)

        try Self.makeStore(suiteName: suiteName).setPanelLayout(layout)

        #expect(try Self.makeStore(suiteName: suiteName).loadPanelLayout() == layout)
    }

    @Test(
        "a shot bank or mixer hidden before panel layouts stays hidden, each on its own",
        arguments: [
            LegacyVisibility(shotBank: false, mixer: true, hidden: [.shots]),
            LegacyVisibility(shotBank: true, mixer: false, hidden: [.mixer]),
            LegacyVisibility(shotBank: false, mixer: false, hidden: [.shots, .mixer]),
            LegacyVisibility(shotBank: true, mixer: true, hidden: []),
        ]
    )
    func legacyVisibilityMigrates(scenario: LegacyVisibility) throws {
        let suiteName = "WindowLayoutPreferencesTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.set(scenario.shotBank, forKey: WindowLayoutPreferences.legacyShotBankVisibleKey)
        defaults.set(scenario.mixer, forKey: WindowLayoutPreferences.legacyMixerVisibleKey)

        let layout = try Self.makeStore(suiteName: suiteName).loadPanelLayout()

        #expect(layout.rows == PanelLayout.standard.rows)
        #expect(layout.hidden == scenario.hidden)
    }

    @Test("writing the panel layout retires the old visibility keys")
    func writingRetiresLegacyKeys() throws {
        let suiteName = "WindowLayoutPreferencesTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.set(false, forKey: WindowLayoutPreferences.legacyShotBankVisibleKey)
        defaults.set(false, forKey: WindowLayoutPreferences.legacyMixerVisibleKey)
        let store = try Self.makeStore(suiteName: suiteName)

        store.setPanelLayout(try store.loadPanelLayout())

        #expect(defaults.object(forKey: WindowLayoutPreferences.legacyShotBankVisibleKey) == nil)
        #expect(defaults.object(forKey: WindowLayoutPreferences.legacyMixerVisibleKey) == nil)
        #expect(try store.loadPanelLayout().hidden == [.shots, .mixer])
    }

    @Test("a damaged stored layout throws, and the window falls back to Standard")
    func damagedLayoutFallsBack() throws {
        let suiteName = "WindowLayoutPreferencesTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.set(Data("not a layout".utf8), forKey: WindowLayoutPreferences.panelLayoutKey)
        let store = try Self.makeStore(suiteName: suiteName)

        #expect(throws: DecodingError.self) { try store.loadPanelLayout() }
        #expect(store.panelLayout == .standard)
    }

    @Test("a stored layout from another build is repaired on loading")
    func storedLayoutIsRepaired() throws {
        let suiteName = "WindowLayoutPreferencesTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let json = """
            {"rows":[{"panels":["mixer","clock"],"leadingFraction":0.5}],"hidden":["monitors"]}
            """
        defaults.set(Data(json.utf8), forKey: WindowLayoutPreferences.panelLayoutKey)

        let layout = try Self.makeStore(suiteName: suiteName).loadPanelLayout()

        #expect(layout.rows.map(\.panels) == [[.mixer], [.monitors], [.shots], [.transition], [.layers]])
        #expect(layout.hidden.isEmpty)
    }

    @Test("no shot tile height is chosen on a fresh install, so the tiles follow the panel's width")
    func shotTileHeightStartsUnchosen() throws {
        let suiteName = "WindowLayoutPreferencesTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        #expect(try Self.makeStore(suiteName: suiteName).shotTileHeight == nil)
    }

    @Test("a chosen shot tile height is kept for the next launch, and forgetting it clears it")
    func shotTileHeightPersists() throws {
        let suiteName = "WindowLayoutPreferencesTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        try Self.makeStore(suiteName: suiteName).setShotTileHeight(120)
        #expect(try Self.makeStore(suiteName: suiteName).shotTileHeight == 120)
        try Self.makeStore(suiteName: suiteName).setShotTileHeight(nil)
        #expect(try Self.makeStore(suiteName: suiteName).shotTileHeight == nil)
    }

    @Test("a shot tile height outside the slider's range is clamped to it, written or read")
    func shotTileHeightIsClamped() throws {
        let suiteName = "WindowLayoutPreferencesTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let store = try Self.makeStore(suiteName: suiteName)

        store.setShotTileHeight(4000)
        #expect(store.shotTileHeight == ShotBankView.chosenHeightRange.upperBound)
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.set(1.0, forKey: WindowLayoutPreferences.shotTileHeightKey)
        #expect(store.shotTileHeight == ShotBankView.chosenHeightRange.lowerBound)
    }
}
