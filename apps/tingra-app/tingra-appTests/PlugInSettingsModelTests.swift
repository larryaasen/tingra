//
//  PlugInSettingsModelTests.swift
//  tingra-appTests
//
//  Created by Larry Aasen on 2026-12-19.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Foundation
import Synchronization
import Testing
import TingraEventBus
import TingraPlugInKit

@testable import TingraApp

/// A host-tier plug-in with the settings it is given, recording every payload
/// it receives.
private final class TunablePlugIn: PlugIn {
    let id: PlugInID
    let name: String
    let parameters: [Parameter]

    /// Every payload `setParameters` received, in order.
    let received = Mutex<[[String: JSONValue]]>([])

    /// Creates a plug-in.
    ///
    /// - Parameters:
    ///   - id: The id, in string form.
    ///   - name: The name.
    ///   - parameters: The settings it declares.
    init(
        id: String, name: String = "Tunable",
        parameters: [Parameter] = [Parameter(key: "isLoud", name: "Loud", defaultIsOn: false)]
    ) {
        self.id = PlugInID(rawValue: id)
        self.name = name
        self.parameters = parameters
    }

    func activate(in context: PlugInContext) async throws {}

    func setParameters(_ parameters: [String: JSONValue]) async {
        received.withLock { $0.append(parameters) }
    }
}

/// Exercises host-tier plug-ins' own settings: which get a pane, what is
/// stored, and what each plug-in is handed.
@MainActor
@Suite("PlugInSettingsModel")
struct PlugInSettingsModelTests {
    /// Runs a body over an empty defaults suite, removed afterwards.
    ///
    /// - Parameter body: The body.
    private func withDefaults(_ body: (UserDefaults) async throws -> Void) async throws {
        let name = "PlugInSettingsModelTests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try await body(defaults)
    }

    /// A model over a defaults suite.
    ///
    /// - Parameters:
    ///   - defaults: The suite.
    ///   - eventBus: The bus errors are reported on.
    /// - Returns: The model.
    private func model(_ defaults: UserDefaults, eventBus: EventBus = EventBus()) -> PlugInSettingsModel {
        PlugInSettingsModel(preferences: PlugInSettingsPreferences(defaults: defaults), eventBus: eventBus)
    }

    @Test("only plug-ins that declare settings get a pane, listed by name")
    func entriesAreThoseWithSettings() async throws {
        try await withDefaults { defaults in
            let model = model(defaults)

            model.load([
                TunablePlugIn(id: "com.example.b", name: "Beta"),
                TunablePlugIn(id: "com.example.none", name: "None", parameters: []),
                TunablePlugIn(id: "com.example.a", name: "Alpha"),
            ])

            #expect(model.entries.map(\.name) == ["Alpha", "Beta"])
            #expect(model.entries.first?.parameters.map(\.key) == ["isLoud"])
        }
    }

    @Test("a plug-in with nothing stored is handed an empty payload, so it runs on its defaults")
    func nothingStoredHandsOverNothing() async throws {
        try await withDefaults { defaults in
            let plugIn = TunablePlugIn(id: "com.example.a")
            let model = model(defaults)

            model.load([plugIn])
            await model.settle()

            #expect(plugIn.received.withLock { $0 } == [[:]])
        }
    }

    @Test("a change reaches the plug-in at once, in order, and a repeat of the same value does not")
    func changesAreHandedOverInOrder() async throws {
        try await withDefaults { defaults in
            let plugIn = TunablePlugIn(id: "com.example.a")
            let model = model(defaults)
            model.load([plugIn])

            model.setValue(.bool(true), forKey: "isLoud", of: plugIn.id)
            model.setValue(.bool(true), forKey: "isLoud", of: plugIn.id)
            model.setValue(.bool(false), forKey: "isLoud", of: plugIn.id)
            await model.settle()

            #expect(plugIn.received.withLock { $0 } == [[:], ["isLoud": .bool(true)], ["isLoud": .bool(false)]])
            #expect(model.values[plugIn.id] == ["isLoud": .bool(false)])
        }
    }

    @Test("a value is handed back at the next launch, and a plug-in that was not loaded keeps its own")
    func valuesPersist() async throws {
        try await withDefaults { defaults in
            let first = model(defaults)
            first.load([TunablePlugIn(id: "com.example.a"), TunablePlugIn(id: "com.example.b")])
            first.setValue(.bool(true), forKey: "isLoud", of: PlugInID(rawValue: "com.example.a"))
            let second = model(defaults)
            second.load([TunablePlugIn(id: "com.example.b")])
            second.setValue(.bool(true), forKey: "isLoud", of: PlugInID(rawValue: "com.example.b"))

            let plugIn = TunablePlugIn(id: "com.example.a")
            let third = model(defaults)
            third.load([plugIn])
            await third.settle()

            #expect(plugIn.received.withLock { $0 } == [["isLoud": .bool(true)]])
            #expect(third.values.count == 2)
        }
    }

    @Test("damaged values are reported and every plug-in runs on its defaults")
    func damagedValuesAreReported() async throws {
        try await withDefaults { defaults in
            defaults.set(Data("not json".utf8), forKey: PlugInSettingsPreferences.valuesKey)
            let bus = EventBus()
            let stream = bus.events()
            let plugIn = TunablePlugIn(id: "com.example.a")
            let model = model(defaults, eventBus: bus)

            model.load([plugIn])
            await model.settle()
            bus.shutdown()
            var events: [EventBusEvent] = []
            for await event in stream { events.append(event) }

            #expect(plugIn.received.withLock { $0 } == [[:]])
            let error = try #require(events.first { $0.name == "plugin.settings" })
            #expect(error.group == .error)
            #expect(error.domain == .plugIn)
        }
    }

    @Test("a host-tier plug-in's pane reports its id as the pane shown")
    func selectionTapValue() {
        let id = PlugInID(rawValue: "com.example.a")
        #expect(SettingsSelection.hostPlugIn(id).tapValue == "com.example.a")
        #expect(SettingsSelection.hostPlugIn(id) != .builtIn(.plugIns))
    }
}
