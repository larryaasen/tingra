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
    let attributions: [PlugInAttribution]

    /// Every payload `setParameters` received, in order.
    let received = Mutex<[[String: JSONValue]]>([])

    /// Creates a plug-in.
    ///
    /// - Parameters:
    ///   - id: The id, in string form.
    ///   - name: The name.
    ///   - parameters: The settings it declares.
    ///   - attributions: The notices it asks to be shown.
    init(
        id: String, name: String = "Tunable",
        parameters: [Parameter] = [Parameter(key: "isLoud", name: "Loud", defaultIsOn: false)],
        attributions: [PlugInAttribution] = []
    ) {
        self.id = PlugInID(rawValue: id)
        self.name = name
        self.parameters = parameters
        self.attributions = attributions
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
            #expect(model.entries.allSatisfy { $0.attributions.isEmpty })
        }
    }

    @Test("a plug-in's attributions ride on its pane in its own order, each with its link or without one")
    func entriesCarryAttributions() async throws {
        try await withDefaults { defaults in
            let model = model(defaults)
            let linked = PlugInAttribution(
                text: "Example® is a trademark of Example Corp.", url: URL(string: "https://example.com"))
            let textOnly = PlugInAttribution(text: "Uses Example.")

            model.load([
                TunablePlugIn(id: "com.example.a", name: "Alpha", attributions: [linked]),
                TunablePlugIn(id: "com.example.b", name: "Beta", attributions: [textOnly, linked]),
            ])

            #expect(model.entries.map(\.attributions) == [[linked], [textOnly, linked]])
            #expect(model.entries.first?.attributions.map(\.url?.absoluteString) == ["https://example.com"])
            #expect(model.entries.last?.attributions.first?.url == nil)
            #expect(model.entries.map(\.parameters.count) == [1, 1])
        }
    }

    @Test("a plug-in with an attribution and no settings still gets a pane, and is handed no payload")
    func attributionAloneGetsAPane() async throws {
        try await withDefaults { defaults in
            let credited = TunablePlugIn(
                id: "com.example.credited", name: "Credited", parameters: [],
                attributions: [PlugInAttribution(text: "Uses Example.")])
            let blank = TunablePlugIn(
                id: "com.example.blank", name: "Blank", parameters: [], attributions: [PlugInAttribution(text: " \n")])
            let model = model(defaults)

            model.load([credited, blank])
            await model.settle()

            #expect(model.entries.map(\.name) == ["Credited"])
            #expect(model.entries.first?.parameters.isEmpty == true)
            #expect(model.entries.first?.attributions.map(\.text) == ["Uses Example."])
            #expect(credited.received.withLock { $0 }.isEmpty)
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
