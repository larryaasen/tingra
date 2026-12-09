//
//  DeviceList.swift
//  tingra-cli
//
//  Created by Larry Aasen on 2026-07-03.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import TingraPlugInKit

/// One input in `devices` output: a camera, a microphone, or a network feed.
///
/// The JSON keys are a stable scripting contract (CLI.md; the `devices_list`
/// MCP tool reuses the same shape) — camelCase, mapped explicitly, never
/// renamed.
struct Device: Codable, Equatable {
    /// The position in the listing (0-based), usable as an index selector
    /// (`--camera 1`).
    let index: Int

    /// The user-facing device name, usable as a unique-substring selector
    /// (`--camera BRIO`).
    let name: String

    /// The stable identifier (see `InputID`), the exact selector form.
    let id: String

    /// The stable JSON keys.
    private enum CodingKeys: String, CodingKey {
        case index
        case name
        case id
    }
}

/// The `devices --json` document: the discovered inputs grouped by kind.
///
/// A section is absent when `--type` excludes it, and an empty array when
/// it was requested but nothing is connected — scripts can rely on the
/// distinction.
struct DeviceList: Codable, Equatable {
    /// The discovered cameras; absent unless `--type` is `camera` or `all`.
    let cameras: [Device]?

    /// The discovered microphones; absent unless `--type` is `mic` or `all`.
    let microphones: [Device]?

    /// The discovered network feeds, such as NDI sources a plug-in finds;
    /// absent unless `--type` is `network` or `all` (PLUGINS.md, Decision
    /// 59). An added key in the scripting contract, so a script reading only
    /// the first two sections is unaffected.
    let network: [Device]?

    /// The stable JSON keys.
    private enum CodingKeys: String, CodingKey {
        case cameras
        case microphones
        case network
    }

    /// Creates a listing from already-built sections (tests and decoding).
    init(cameras: [Device]?, microphones: [Device]?, network: [Device]? = nil) {
        self.cameras = cameras
        self.microphones = microphones
        self.network = network
    }
}

extension DeviceList {
    /// Builds the listing from the registered inputs: filters each section
    /// by kind, sorts by name (then identifier, for devices sharing a
    /// name), and assigns the presentation indexes.
    init(inputs: [any Input], type: DeviceType) {
        /// The sorted, indexed section for one input kind.
        func section(_ kind: InputKind) -> [Device] {
            inputs
                .filter { $0.kind == kind }
                .sorted { ($0.name, $0.id.rawValue) < ($1.name, $1.id.rawValue) }
                .enumerated()
                .map { Device(index: $0.offset, name: $0.element.name, id: $0.element.id.rawValue) }
        }
        /// Whether `--type` asks for the section of one kind.
        func includes(_ requested: DeviceType) -> Bool {
            type == .all || type == requested
        }
        self.init(
            cameras: includes(.camera) ? section(.camera) : nil,
            microphones: includes(.mic) ? section(.microphone) : nil,
            network: includes(.network) ? section(.network) : nil
        )
    }

    /// The human readable table, in the CLI.md format: one section per
    /// requested kind, names column-aligned, identifiers in parentheses.
    var table: String {
        var sections: [String] = []
        if let cameras {
            sections.append(Self.section(titled: "CAMERAS", devices: cameras))
        }
        if let microphones {
            sections.append(Self.section(titled: "MICROPHONES", devices: microphones))
        }
        if let network {
            sections.append(Self.section(titled: "NETWORK", devices: network))
        }
        return sections.joined(separator: "\n")
    }

    /// One table section: the title line, then an indented row per device,
    /// or `(none)` when nothing of that kind is connected.
    private static func section(titled title: String, devices: [Device]) -> String {
        guard !devices.isEmpty else {
            return "\(title)\n  (none)"
        }
        let nameWidth = devices.map(\.name.count).max() ?? 0
        let rows = devices.map { device in
            let padding = String(repeating: " ", count: nameWidth - device.name.count + 2)
            return "  \(device.index)  \(device.name)\(padding)(id: \(device.id))"
        }
        return ([title] + rows).joined(separator: "\n")
    }
}
