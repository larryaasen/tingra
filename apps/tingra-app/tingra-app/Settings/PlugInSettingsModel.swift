//
//  PlugInSettingsModel.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-19.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Foundation
import Observation
import TingraEventBus
import TingraHost
import TingraPlugInKit

/// The model behind the settings panes of host-tier plug-ins: which loaded
/// plug-ins declare settings of their own or carry attributions, and the
/// values the operator gave them (PLUGINS.md, Decisions 71, 72, and 74).
///
/// The app draws these panes itself from what each plug-in declares, unlike
/// an app-tier plug-in's, which is a remote view the plug-in draws.
@MainActor
@Observable
final class PlugInSettingsModel {
    /// One plug-in with a pane, as its pane needs it.
    struct Entry: Identifiable {
        /// The plug-in's id.
        let id: PlugInID

        /// The plug-in's name, the pane's title.
        let name: String

        /// The settings it declares, in display order. Empty for a plug-in
        /// whose pane shows only its attributions.
        let parameters: [Parameter]

        /// The notices the plug-in asks to be shown, in its own order.
        let attributions: [PlugInAttribution]
    }

    /// The loaded plug-ins that declare settings or carry attributions, by
    /// name.
    private(set) var entries: [Entry] = []

    /// Every plug-in's stored values, those of plug-ins not loaded this
    /// launch included, so a change never drops them.
    private(set) var values: [PlugInID: [String: JSONValue]] = [:]

    /// The plug-ins behind ``entries``, which the values are handed to.
    @ObservationIgnored private var plugIns: [PlugInID: any PlugIn] = [:]

    /// Each plug-in's latest handover. The next one waits for it, so a
    /// plug-in is told one payload at a time, in order.
    @ObservationIgnored private var handovers: [PlugInID: Task<Void, Never>] = [:]

    /// Where the values persist.
    @ObservationIgnored private let preferences: PlugInSettingsPreferences

    /// The host's event bus, for the `plugin.settings` error.
    @ObservationIgnored private let eventBus: EventBus

    /// Creates the model with no plug-ins.
    ///
    /// - Parameters:
    ///   - preferences: Where the values persist.
    ///   - eventBus: The host's event bus.
    init(preferences: PlugInSettingsPreferences, eventBus: EventBus) {
        self.preferences = preferences
        self.eventBus = eventBus
    }

    /// Takes the plug-ins that activated and hands each one with settings its
    /// stored values. Returns without waiting for them to be applied, so a
    /// slow plug-in never holds up the launch.
    ///
    /// Damaged values are a `plugin.settings` error, and every plug-in then
    /// runs on its defaults.
    ///
    /// - Parameter activated: The plug-ins that activated.
    func load(_ activated: [any PlugIn]) {
        do {
            values = try preferences.load()
        } catch {
            values = [:]
            report(error, message: "The stored plug-in settings could not be read, so every plug-in uses its defaults.")
        }
        entries = activated.compactMap { plugIn in
            let parameters = plugIn.parameters
            let attributions = plugIn.shownAttributions
            guard !parameters.isEmpty || !attributions.isEmpty else { return nil }
            plugIns[plugIn.id] = plugIn
            return Entry(id: plugIn.id, name: plugIn.name, parameters: parameters, attributions: attributions)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        // A plug-in listed for its attributions alone has no settings to take.
        for entry in entries where !entry.parameters.isEmpty {
            handOver(to: entry.id)
        }
    }

    /// Stores one setting's new value and hands the plug-in its whole payload.
    ///
    /// - Parameters:
    ///   - value: The new value.
    ///   - key: The parameter's key.
    ///   - id: The plug-in.
    func setValue(_ value: JSONValue, forKey key: String, of id: PlugInID) {
        guard values[id]?[key] != value else { return }
        values[id, default: [:]][key] = value
        do {
            try preferences.save(values)
        } catch {
            report(error, message: "A plug-in setting could not be saved, so it lasts only until Tingra quits.")
        }
        handOver(to: id)
    }

    /// Waits until every payload handed over so far has been applied.
    func settle() async {
        for handover in handovers.values {
            await handover.value
        }
    }

    /// Hands a plug-in its values once it has taken the ones before.
    ///
    /// - Parameter id: The plug-in.
    private func handOver(to id: PlugInID) {
        guard let plugIn = plugIns[id] else { return }
        let payload = values[id] ?? [:]
        let previous = handovers[id]
        handovers[id] = Task {
            await previous?.value
            await plugIn.setParameters(payload)
        }
    }

    /// Reports values that could not be read or written.
    ///
    /// - Parameters:
    ///   - error: The cause.
    ///   - message: What it means for the operator.
    private func report(_ error: any Error, message: String) {
        eventBus.error(
            "plugin.settings", domain: .plugIn,
            params: ["message": .string(message), "error": .string(String(describing: error))])
    }
}
