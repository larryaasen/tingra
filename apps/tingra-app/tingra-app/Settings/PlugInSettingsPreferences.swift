//
//  PlugInSettingsPreferences.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-19.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Foundation
import TingraPlugInKit

/// The values the operator gave the host-tier plug-ins' own settings:
/// **machine-local preferences**, for the ``SnapshotPreferences`` reasons
/// (PLUGINS.md, Decision 72). Not the document, so opening someone's project
/// never changes what a plug-in does on this Mac.
///
/// Kept in the app's own domain, which no other front end reads: the CLI and
/// the daemon run every plug-in on its declared defaults.
struct PlugInSettingsPreferences {
    /// The defaults key the values persist under, as JSON: a payload of
    /// parameter values per plug-in id.
    static let valuesKey = "plugIn.settings"

    /// The defaults database the values live in (injectable, so tests run
    /// against their own suite rather than the user's).
    private let defaults: UserDefaults

    /// Creates a store over a defaults database.
    ///
    /// - Parameter defaults: The database to read and write (the standard one
    ///   by default).
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Reads every plug-in's stored values, those of plug-ins not loaded now
    /// included.
    ///
    /// - Returns: The payloads by plug-in; empty when nothing is stored.
    /// - Throws: A decoding error when the stored value is damaged.
    func load() throws -> [PlugInID: [String: JSONValue]] {
        guard let data = defaults.data(forKey: Self.valuesKey) else { return [:] }
        let stored = try JSONDecoder().decode([String: [String: JSONValue]].self, from: data)
        return Dictionary(uniqueKeysWithValues: stored.map { (PlugInID(rawValue: $0.key), $0.value) })
    }

    /// Records every plug-in's values.
    ///
    /// - Parameter values: The payloads by plug-in.
    /// - Throws: An encoding error, for a number JSON cannot hold; what was
    ///   stored before stays.
    func save(_ values: [PlugInID: [String: JSONValue]]) throws {
        let stored = Dictionary(uniqueKeysWithValues: values.map { ($0.key.rawValue, $0.value) })
        defaults.set(try JSONEncoder().encode(stored), forKey: Self.valuesKey)
    }
}
