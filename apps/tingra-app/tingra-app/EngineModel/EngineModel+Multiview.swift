//
//  EngineModel+Multiview.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-22.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import CoreVideo
import Foundation
import TingraAudio
import TingraComposition
import TingraHost
import TingraPlugInKit

/// The monitors' latest frames, and the tally that marks what is on program and preview.
extension EngineModel {
    /// One input's latest frame, for a multiview tile to draw: the slot
    /// ``Compositor/latestFrame(forInput:)`` holds, shared read-only for one
    /// draw (ARCHITECTURE.md, "Frame ownership across the `Input` seam",
    /// clause 4). The tile pulls it on its own draw, so a multiview window
    /// nobody has open costs the engine nothing.
    ///
    /// - Parameter id: The input to read.
    /// - Returns: The input's most recent pixel buffer, or nil when it is
    ///   not running or has not delivered one yet.
    func latestFrame(forInput id: InputID) -> CVPixelBuffer? {
        compositor.latestFrame(forInput: id)?.pixelBuffer
    }

    /// The stamp of one input's latest frame, for a monitor to tell a new
    /// frame from the one it last drew (``MonitorFrameStamp``) — read from
    /// the same slot as ``latestFrame(forInput:)``, holding nothing.
    ///
    /// - Parameter id: The input to read.
    /// - Returns: The stamp, or nil when the input is not running or has
    ///   not delivered a frame yet.
    func latestFrameStamp(forInput id: InputID) -> MonitorFrameStamp? {
        compositor.latestFrame(forInput: id).map(MonitorFrameStamp.init)
    }

    /// The latest frame of every input a shot's layers are bound to, for the
    /// shot bank's tiles (``ShotThumbnailSource``). Shared from the
    /// compositor's latest-wins slots, never copied (ownership clause 4). An
    /// input that has not delivered is absent, so its layer contributes
    /// nothing, as on program.
    ///
    /// - Parameter shot: The shot whose layers' inputs to read.
    /// - Returns: The frames, keyed by input.
    func latestFrames(for shot: Shot) -> [InputID: CapturedFrame] {
        var frames: [InputID: CapturedFrame] = [:]
        for layer in shot.layers where frames[layer.input] == nil {
            frames[layer.input] = compositor.latestFrame(forInput: layer.input)
        }
        return frames
    }

    /// Re-reads the tally from the compositor: which inputs are on program,
    /// and which are on the staged shot. Called wherever the app changes the
    /// program, the staged shot, or a shot's layer bindings, so the tally is
    /// read from the engine. A transition finishing is the one change not
    /// seen this way; ``scheduleTallyRefresh(after:)`` covers it. Also the
    /// choke point for audio follows video: every program change passes
    /// through here, so it brings the mixer's program presence in line
    /// (``syncProgramPresence(rampDuration:)``), ramping over a take's
    /// transition and cutting otherwise (ARCHITECTURE.md, "Audio follows
    /// video").
    ///
    /// - Parameter transition: The transition the program changed with: a
    ///   take's; every other change is a cut (the default).
    func syncTally(changingProgramWith transition: Transition = .cut) {
        programInputIDs = compositor.programInputIDs
        previewInputIDs = Set(compositor.previewShot?.layers.map(\.input) ?? [])
        syncProgramPresence(rampDuration: transition.duration)
        deliverInputTallies()
    }

    /// Hands each input whose tally changed its new tally, so an input that
    /// can light its device's own lamp does: a camera's red light while
    /// it is on air (PLUGINS.md, Decision 63). Called with every tally
    /// re-read, and through ``redeliverInputTallies()`` with every
    /// device-list rebuild; an input with no lamp ignores the call
    /// (`Input.setTally`'s default).
    func deliverInputTallies() {
        let changes = Self.inputTallyChanges(
            program: programInputIDs, preview: previewInputIDs, delivered: deliveredInputTallies)
        guard !changes.isEmpty else { return }
        for (id, tally) in changes {
            deliveredInputTallies[id] = tally == .unlit ? nil : tally
        }
        let previous = inputTallyTask
        inputTallyTask = Task { [registry] in
            await previous?.value
            for (id, tally) in changes {
                guard let input = await registry.input(withID: id) else { continue }
                await input.setTally(tally)
            }
        }
    }

    /// Hands every lit input its tally again after the input registry
    /// changed. Keyed by identifier alone, the app cannot tell a returning
    /// device's fresh instance from the one it replaced (a disconnect and a
    /// reconnect can both land before one rebuild reads the registry), so it
    /// forgets every delivery and lets ``deliverInputTallies()`` send each
    /// lit tally anew. An input treats a repeated tally as no change.
    func redeliverInputTallies() {
        deliveredInputTallies = [:]
        deliverInputTallies()
    }

    /// The tally changes to deliver: every input whose tally, red winning
    /// over green, differs from the one it was last handed (none counting as
    /// unlit), in identifier order so delivery is deterministic.
    ///
    /// - Parameters:
    ///   - program: The inputs on program.
    ///   - preview: The inputs on the staged shot.
    ///   - delivered: The tallies last delivered, absent for unlit.
    /// - Returns: Each changed input with its new tally.
    nonisolated static func inputTallyChanges(
        program: Set<InputID>,
        preview: Set<InputID>,
        delivered: [InputID: InputTally]
    ) -> [(InputID, InputTally)] {
        let candidates = program.union(preview).union(delivered.keys)
        return candidates.sorted { $0.rawValue < $1.rawValue }.compactMap { id in
            let tally = InputTally(isOnProgram: program.contains(id), isOnPreview: preview.contains(id))
            return (delivered[id] ?? .unlit) == tally ? nil : (id, tally)
        }
    }

    /// Sets the mixer's program presence for every strip: the app half of
    /// audio follows video, since `TingraAudio` knows nothing of shots
    /// (ARCHITECTURE.md, "Audio follows video"). Reads the incoming shot
    /// (``Compositor/programShot``), not ``programInputIDs``, which unions
    /// the outgoing shot during a transition: outgoing AFV strips ramp down
    /// as incoming ones ramp up, and an input in both stays up
    /// (``MixerStrip/programPresence(of:onProgram:)``). Strips with AFV off
    /// are always present. Presence is a latch in the mixer, so re-applying
    /// it never disturbs a crossfade in flight.
    ///
    /// - Parameter rampDuration: The crossfade length in seconds; `0` is a cut.
    func syncProgramPresence(rampDuration: TimeInterval = 0) {
        let programInputs = Set(compositor.programShot.layers.map(\.input))
        for (id, present) in MixerStrip.programPresence(of: mixerStrips, onProgram: programInputs) {
            mixer.setProgramPresence(present, forInput: id, rampDuration: rampDuration)
        }
    }

    /// Schedules the one tally refresh the app cannot otherwise learn about:
    /// a transition completing, when the outgoing shot's inputs leave the
    /// air. A transition ends on a compositor tick with nothing observable
    /// attached, so a take schedules a single refresh for its own duration.
    /// Not a poll: it fires once, and a second take cancels it. A cut
    /// schedules nothing.
    ///
    /// - Parameter transition: The transition the take was made with.
    func scheduleTallyRefresh(after transition: Transition) {
        tallyRefreshTask?.cancel()
        let duration: TimeInterval
        switch transition {
        case .cut: return
        case .dissolve(let seconds): duration = seconds
        case .wipe(_, let seconds): duration = seconds
        case .shader(_, let seconds): duration = seconds
        }
        // A tick of margin, so the refresh lands after the compositor's final
        // blend tick: a tally lit a frame too long is honest, one that
        // darkens early is not.
        let margin = 1.0 / Double(format.frameRate)
        tallyRefreshTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, duration) + margin))
            guard !Task.isCancelled else { return }
            self?.syncTally()
        }
    }
}
