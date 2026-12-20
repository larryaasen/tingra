//
//  InputTallyDeliveryTests.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-08.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Testing
import TingraPlugInKit

@testable import TingraApp

/// Which tally changes the app hands to inputs through `Input.setTally`
/// (PLUGINS.md, Decision 63): only changes, red winning over green.
@Suite("Input tally delivery")
@MainActor
struct InputTallyDeliveryTests {
    /// An input identifier.
    private func id(_ raw: String) -> InputID {
        InputID(rawValue: raw)
    }

    @Test("an input newly on program or preview is handed its tally")
    func newlyLitInputsAreHandedTheirTally() {
        let changes = EngineModel.inputTallyChanges(
            program: [id("a")], preview: [id("b")], delivered: [:])
        #expect(changes.map(\.0) == [id("a"), id("b")])
        #expect(changes.map(\.1) == [.program, .preview])
    }

    @Test("an input on both buses is handed program")
    func programWinsOverPreview() {
        let changes = EngineModel.inputTallyChanges(program: [id("a")], preview: [id("a")], delivered: [:])
        #expect(changes.map(\.1) == [.program])
    }

    @Test("an unchanged tally is not handed again")
    func unchangedTallyIsNotRedelivered() {
        let changes = EngineModel.inputTallyChanges(
            program: [id("a")], preview: [id("b")], delivered: [id("a"): .program, id("b"): .preview])
        #expect(changes.isEmpty)
    }

    @Test("an input leaving both buses is handed unlit, and one never lit is not handed anything")
    func leavingInputIsHandedUnlit() {
        let changes = EngineModel.inputTallyChanges(program: [], preview: [], delivered: [id("a"): .program])
        #expect(changes.map(\.0) == [id("a")])
        #expect(changes.map(\.1) == [.unlit])
    }

    @Test("an input moving from preview to program is handed program")
    func previewToProgram() {
        let changes = EngineModel.inputTallyChanges(program: [id("a")], preview: [], delivered: [id("a"): .preview])
        #expect(changes.map(\.1) == [.program])
    }
}
