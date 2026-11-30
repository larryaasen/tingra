//
//  MixerViewTests.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-09-27.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import AppKit
import Foundation
import Testing
import TingraAudio
import TingraPlugInKit

@testable import TingraApp

/// The room the mixer's strips leave under them for the scroller, so the
/// mutes at their foot stay clear of it while the strips scroll.
@Suite("MixerView scroller clearance")
struct MixerViewTests {
    @Test("an overlay scroller, drawn over the content, gets its own thickness of room under the strips")
    func overlayScrollerClearance() {
        let clearance = MixerView.scrollerClearance(for: .overlay)
        #expect(clearance == NSScroller.scrollerWidth(for: .regular, scrollerStyle: .overlay))
        #expect(clearance > 0)
    }

    @Test("a legacy scroller, which has its own row below the content, gets no room")
    func legacyScrollerClearance() {
        #expect(MixerView.scrollerClearance(for: .legacy) == 0)
    }
}

/// The master mute's model state: a session latch, independent of fade to
/// black, never read back from anywhere at launch.
@Suite("EngineModel master mute")
@MainActor
struct MasterMuteModelTests {
    /// A model over throwaway preferences and a silent monitor, so the test
    /// touches no device and none of the developer's settings.
    private func makeModel(suiteName: String) throws -> EngineModel {
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        return EngineModel(
            monitor: SilentMonitor(), snapshotPreferences: SnapshotPreferences(defaults: defaults),
            recordingPreferences: RecordingPreferences(defaults: defaults))
    }

    @Test("a new model starts with the master open")
    func aNewModelStartsOpen() throws {
        let suiteName = "MasterMuteModelTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        #expect(try makeModel(suiteName: suiteName).isMasterMuted == false)
    }

    @Test("muting and unmuting the master flips the latch")
    func mutingFlipsTheLatch() throws {
        let suiteName = "MasterMuteModelTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let model = try makeModel(suiteName: suiteName)

        model.setMasterMuted(true)
        #expect(model.isMasterMuted)

        model.setMasterMuted(false)
        #expect(model.isMasterMuted == false)
    }

    @Test("bringing the program up from black leaves a muted master muted")
    func fadeToBlackLeavesTheMuteAlone() throws {
        let suiteName = "MasterMuteModelTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let model = try makeModel(suiteName: suiteName)

        model.setMasterMuted(true)
        model.setFadeToBlack(true, duration: 0)
        model.setFadeToBlack(false, duration: 0)

        #expect(model.isMasterMuted)
        #expect(model.isFadedToBlack == false)
    }

    @Test("the mute is not carried over: a second model on the same preferences starts open")
    func theMuteIsNotPersisted() throws {
        let suiteName = "MasterMuteModelTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        try makeModel(suiteName: suiteName).setMasterMuted(true)

        #expect(try makeModel(suiteName: suiteName).isMasterMuted == false)
    }
}

/// Solo: a listen on the monitor, never a cut on the program. A plain click
/// adds to the solo, an Option-click solos one strip alone, and a strip that
/// leaves the mixer takes its solo with it.
@Suite("EngineModel solo")
@MainActor
struct SoloModelTests {
    /// Two strip ids used throughout.
    private let first = InputID(rawValue: "first")
    private let second = InputID(rawValue: "second")

    /// A model over throwaway preferences and a silent monitor, holding two
    /// strips.
    private func makeModel(suiteName: String) throws -> EngineModel {
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let model = EngineModel(
            monitor: SilentMonitor(), snapshotPreferences: SnapshotPreferences(defaults: defaults),
            recordingPreferences: RecordingPreferences(defaults: defaults))
        model.mixerStrips = [
            MixerStrip(id: first, name: "First", level: 1, pan: 0, isMuted: false),
            MixerStrip(id: second, name: "Second", level: 1, pan: 0, isMuted: true),
        ]
        return model
    }

    @Test("a plain click adds to the solo and a second click takes its strip back off")
    func plainClicksAddAndRemove() {
        var soloed = EngineModel.soloedStrips(after: [], setting: true, for: first, exclusive: false)
        soloed = EngineModel.soloedStrips(after: soloed, setting: true, for: second, exclusive: false)
        #expect(soloed == [first, second])
        #expect(EngineModel.soloedStrips(after: soloed, setting: false, for: first, exclusive: false) == [second])
    }

    @Test("an Option-click solos its strip alone, and unsoloing with Option only removes that strip")
    func exclusiveClicks() {
        #expect(EngineModel.soloedStrips(after: [first], setting: true, for: second, exclusive: true) == [second])
        #expect(
            EngineModel.soloedStrips(after: [first, second], setting: false, for: second, exclusive: true) == [first])
    }

    @Test("soloing reaches the mixer, and the mixer's solo matches the model's")
    func soloReachesTheMixer() throws {
        let suiteName = "SoloModelTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let model = try makeModel(suiteName: suiteName)

        model.setStripSoloed(true, forStrip: first)
        model.setStripSoloed(true, forStrip: second)
        #expect(model.soloedStrips == [first, second])
        #expect(model.mixer.soloedInputs == [first, second])

        model.setStripSoloed(true, forStrip: second, exclusive: true)
        #expect(model.soloedStrips == [second])
        #expect(model.mixer.soloedInputs == [second])
    }

    @Test("an input that is not on the mixer cannot be soloed")
    func offMixerInputIsNotSoloed() throws {
        let suiteName = "SoloModelTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let model = try makeModel(suiteName: suiteName)

        model.setStripSoloed(true, forStrip: InputID(rawValue: "elsewhere"))
        #expect(model.soloedStrips.isEmpty)
        #expect(model.mixer.soloedInputs.isEmpty)
    }

    @Test("a strip leaving the mixer takes its solo with it, on the model and the mixer")
    func leavingStripReleasesItsSolo() throws {
        let suiteName = "SoloModelTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let model = try makeModel(suiteName: suiteName)
        model.setStripSoloed(true, forStrip: first)
        model.setStripSoloed(true, forStrip: second)

        model.mixerStrips.removeAll { $0.id == first }

        #expect(model.soloedStrips == [second])
        #expect(model.mixer.soloedInputs == [second])
    }

    @Test("solo is session state: a new model starts with nothing soloed")
    func aNewModelStartsUnsoloed() throws {
        let suiteName = "SoloModelTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        #expect(try makeModel(suiteName: suiteName).soloedStrips.isEmpty)
    }
}

/// The decibel scale beside each meter: its marks must sit where the meter
/// draws those levels.
@Suite("MeterScale")
struct MeterScaleTests {
    @Test("the scale marks every 12 dB from full scale down to the meter's floor")
    func marksSpanTheMeter() {
        #expect(MeterScale.marks == [0, -12, -24, -36, -48, -60])
        #expect(MeterScale.marks.last == MeterBallistics.floorDecibels)
    }

    @Test("full scale sits at the top, the floor at the bottom, and -30 dB halfway")
    func marksSitWhereTheMeterDraws() {
        #expect(MeterScale.offset(forDecibels: 0) == 0)
        #expect(MeterScale.offset(forDecibels: MeterBallistics.floorDecibels) == MasterMeter.length)
        #expect(MeterScale.offset(forDecibels: -30) == MasterMeter.length / 2)
    }

    @Test("the scale is exactly as tall as the meters and faders it stands beside")
    func scaleMatchesTheMeterLength() {
        #expect(MeterScale.length == MasterMeter.length)
    }
}

/// The room around the meter scale: the end figures overhang the meter by
/// half a line, and the scale keeps that much clear above and below.
@Suite("MeterScale overhang")
struct MeterScaleOverhangTests {
    @Test("the scale keeps half a 9-point figure's line clear at each end")
    func overhangCoversHalfAFigure() {
        #expect(MeterScale.overhang >= 9 / 2)
    }
}
