//
//  RowActivationTests.swift
//  tingra-appTests
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Testing
import TingraComposition
import TingraEventBus

@testable import TingraApp

/// What a sidebar row's `tap` says about how the row was activated
/// (EVENTS.md, "The `tap` convention").
@Suite("Row activation")
struct RowActivationTests {
    /// The row every case activates.
    private func makeRow() throws -> SidebarRow {
        let preset = Preset(id: PresetID(rawValue: "main"), name: "Main", shots: [])
        return try #require(SidebarRow.rows(presets: [preset], active: nil).first)
    }

    @Test("Each way of activating a row is logged under its own name")
    func names() {
        #expect(RowActivation.allCases.map(\.rawValue) == ["click", "space", "accessibility"])
    }

    @Test("A row's tap reports its id, its name, and how it was activated", arguments: RowActivation.allCases)
    func params(activation: RowActivation) throws {
        let expected: [String: EventValue] = [
            "id": .string("main"), "name": .string("Main"), "via": .string(activation.rawValue),
        ]
        #expect(activation.tapParams(for: try makeRow()) == expected)
    }

    @Test("A row's id is reported under the key its section has always used")
    func idKey() throws {
        let params = RowActivation.space.tapParams(for: try makeRow(), idKey: "preset")
        #expect(params["preset"] == .string("main"))
        #expect(params["id"] == nil)
    }
}
