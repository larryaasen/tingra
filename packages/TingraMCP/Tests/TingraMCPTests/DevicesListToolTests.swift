//
//  DevicesListToolTests.swift
//  TingraMCP
//
//  Created by Larry Aasen on 2026-12-08.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Testing
import TingraHost
import TingraPlugInKit

@testable import TingraMCP

/// The `devices_list` tool's sections, which mirror `tingra-cli devices
/// --json`, including the `network` section a network feed plug-in fills
/// (PLUGINS.md, Decision 59).
@Suite("devices_list")
struct DevicesListToolTests {
    /// A tool over a registry holding one camera, one microphone, and two
    /// network feeds.
    ///
    /// - Returns: The tool.
    private func makeTool() async throws -> DevicesListTool {
        let inputs = InputRegistry()
        try await inputs.register(StubInput(id: "cam-1", name: "FaceTime HD Camera", kind: .camera))
        try await inputs.register(StubInput(id: "mic-1", name: "MacBook Pro Microphone", kind: .microphone))
        try await inputs.register(StubInput(id: "ndi:STUDIO (Cam 2)", name: "STUDIO (Cam 2)", kind: .network))
        try await inputs.register(StubInput(id: "ndi:BOOTH (Program)", name: "BOOTH (Program)", kind: .network))
        return DevicesListTool(inputs: inputs)
    }

    @Test("all lists cameras, microphones, and network feeds in their own sections")
    func allListsEverySection() async throws {
        let result = try await makeTool().call(.object([:]))
        #expect(result["cameras"]?.arrayValue?.count == 1)
        #expect(result["microphones"]?.arrayValue?.count == 1)
        let network = try #require(result["network"]?.arrayValue)
        #expect(network.map { $0["name"]?.stringValue } == ["BOOTH (Program)", "STUDIO (Cam 2)"])
        #expect(network.map { $0["index"] } == [.int(0), .int(1)])
    }

    @Test("type network lists only the network section")
    func typeNetworkListsOnlyNetwork() async throws {
        let result = try await makeTool().call(.object(["type": .string("network")]))
        #expect(result["cameras"] == nil)
        #expect(result["microphones"] == nil)
        #expect(result["network"]?.arrayValue?.count == 2)
    }

    @Test("type camera omits the network section")
    func typeCameraOmitsNetwork() async throws {
        let result = try await makeTool().call(.object(["type": .string("camera")]))
        #expect(result["cameras"]?.arrayValue?.count == 1)
        #expect(result["microphones"] == nil)
        #expect(result["network"] == nil)
    }

    @Test("an unknown type returns an invalidArgument error")
    func unknownTypeReturnsAnError() async throws {
        let tool = try await makeTool()
        await #expect(throws: ToolError.self) {
            _ = try await tool.call(.object(["type": .string("display")]))
        }
    }
}
