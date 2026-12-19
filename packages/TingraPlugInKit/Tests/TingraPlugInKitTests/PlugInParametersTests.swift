//
//  PlugInParametersTests.swift
//  TingraPlugInKit
//
//  Created by Larry Aasen on 2026-12-19.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Synchronization
import Testing

@testable import TingraPlugInKit

/// A plug-in written before plug-ins had settings: it declares none and
/// leaves `setParameters` to its default.
private struct PlainPlugIn: PlugIn {
    let id = PlugInID(rawValue: "com.example.plain")
    let name = "Plain"

    func activate(in context: PlugInContext) async throws {}
}

/// A plug-in with one switch of its own, recording each payload it is handed.
private final class TunablePlugIn: PlugIn {
    let id = PlugInID(rawValue: "com.example.tunable")
    let name = "Tunable"
    let parameters = [Parameter(key: "isLoud", name: "Loud", defaultIsOn: false)]

    /// Every payload `setParameters` received, in order.
    let received = Mutex<[[String: JSONValue]]>([])

    func activate(in context: PlugInContext) async throws {}

    func setParameters(_ parameters: [String: JSONValue]) async {
        received.withLock { $0.append(parameters) }
    }
}

@Suite("A plug-in's own settings")
struct PlugInParametersTests {
    @Test("a plug-in declares no settings and ignores values unless it says otherwise")
    func defaultsToNone() async {
        let plugIn: any PlugIn = PlainPlugIn()

        await plugIn.setParameters(["anything": .bool(true)])

        #expect(plugIn.parameters.isEmpty)
    }

    @Test("a plug-in that declares settings reports them and receives their values through the protocol")
    func declaresAndReceives() async {
        let tunable = TunablePlugIn()
        let plugIn: any PlugIn = tunable

        await plugIn.setParameters([:])
        await plugIn.setParameters(["isLoud": .bool(true)])

        #expect(plugIn.parameters.map(\.key) == ["isLoud"])
        #expect(tunable.received.withLock { $0 } == [[:], ["isLoud": .bool(true)]])
    }
}
