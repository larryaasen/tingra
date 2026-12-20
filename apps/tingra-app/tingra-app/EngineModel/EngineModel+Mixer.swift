//
//  EngineModel+Mixer.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-22.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Foundation
import TingraAudio
import TingraComposition
import TingraPlugInKit

/// The mixer: its channel strips' levels, pans, mutes, and solos, and which inputs are on it.
extension EngineModel {
    /// Rebuilds the mixer's strips against the refreshed audio inputs: a
    /// departed device's strip goes dormant, a returning one's comes back,
    /// and a device the preset never authored gets no strip (ARCHITECTURE.md,
    /// "Per-strip routing", the amendment of 2026-11-07). Syncs the active
    /// preset first, which keeps un-autosaved strip edits and hands the merge
    /// an authored channel list. A `nil` list would fall through to
    /// ``MixerStrip/seed(from:)``, a boot-time fallback that unmutes, and so
    /// starts, the first non-generator strip: a newly connected microphone
    /// could go live on the program mix unasked (ARCHITECTURE.md, "Live
    /// device lists in the app").
    func refreshMixerStrips() async {
        syncActivePreset()
        guard let channels = presets.first(where: { $0.id == activePresetID })?.audioChannels else { return }
        let strips = MixerStrip.strips(channels: channels, discovered: audioInputs)
        guard strips != mixerStrips else { return }
        mixerStrips = strips
        await reconfigureAudio()
    }

    /// Mutes or unmutes the master: the program's sound off air, its picture
    /// kept (GLOSSARY.md, "Master mute"). Everything fed from the program mix
    /// goes silent; the strips keep their settings and devices. Independent
    /// of ``setFadeToBlack(_:duration:)``: the mixer multiplies the two. The
    /// mixer reports `master.mute`; the toggle's own `tap` records the click.
    ///
    /// - Parameter isMuted: Whether the master is muted.
    func setMasterMuted(_ isMuted: Bool) {
        isMasterMuted = isMuted
        mixer.setMasterMuted(isMuted)
    }

    /// Sets one channel strip's level, applied from the next mix tick.
    /// Gesture-rate, so it reports nothing (the slider's drag-end `tap` does,
    /// EVENTS.md) and the debounced autosave coalesces a drag into one write
    /// to the active preset (ARCHITECTURE.md, "Per-strip routing").
    ///
    /// - Parameters:
    ///   - level: The strip's linear gain, `0`...`1`.
    ///   - id: The strip's input id.
    func setStripLevel(_ level: Double, forStrip id: InputID) {
        guard let index = mixerStrips.firstIndex(where: { $0.id == id }) else { return }
        mixerStrips[index].level = level
        mixer.setLevel(level, forInput: id)
        scheduleAutosave()
    }

    /// Sets one channel strip's pan position, applied from the next mix
    /// tick. Gesture-rate like ``setStripLevel(_:forStrip:)``. Pan never
    /// touches device lifecycle, so there is no reconfigure pass.
    ///
    /// - Parameters:
    ///   - pan: The pan position, `-1` (hard left) to `1` (hard right).
    ///   - id: The strip's input id.
    func setStripPan(_ pan: Double, forStrip id: InputID) {
        guard let index = mixerStrips.firstIndex(where: { $0.id == id }) else { return }
        mixerStrips[index].pan = pan
        mixer.setPan(pan, forInput: id)
        scheduleAutosave()
    }

    /// Mutes or unmutes one channel strip, and ties its device lifecycle to
    /// the mute: muting stops the device (a muted microphone is not
    /// captured), unmuting starts it, and the mix carries silence for the
    /// strip until frames flow (ARCHITECTURE.md, "The audio mixer").
    ///
    /// - Parameters:
    ///   - isMuted: Whether the strip is muted.
    ///   - id: The strip's input id.
    func setStripMuted(_ isMuted: Bool, forStrip id: InputID) async {
        guard let index = mixerStrips.firstIndex(where: { $0.id == id }) else { return }
        mixerStrips[index].isMuted = isMuted
        mixer.setMuted(isMuted, forInput: id)
        scheduleAutosave()
        await reconfigureAudio()
    }

    /// Solos or unsolos one channel strip to the monitor. A plain click
    /// adds to the solo, so several strips can be heard together; `exclusive`
    /// (an Option-click) solos this strip alone, clearing every other solo.
    /// Changes only what the monitor plays, never the program mix, the
    /// stream, or the recording, and touches no device. Session state, never
    /// autosaved; the button's own `tap` records the click.
    ///
    /// - Parameters:
    ///   - isSoloed: Whether the strip is soloed.
    ///   - id: The strip's input id.
    ///   - exclusive: Whether soloing this strip clears every other solo.
    func setStripSoloed(_ isSoloed: Bool, forStrip id: InputID, exclusive: Bool = false) {
        guard isOnMixer(id) else { return }
        let next = Self.soloedStrips(after: soloedStrips, setting: isSoloed, for: id, exclusive: exclusive)
        for cleared in soloedStrips.subtracting(next) {
            mixer.setSoloed(false, forInput: cleared)
        }
        for added in next.subtracting(soloedStrips) {
            mixer.setSoloed(true, forInput: added)
        }
        soloedStrips = next
    }

    /// Unsolos every soloed input that is no longer a strip, so the monitor
    /// never stays on a solo bus with nothing left to hear and no button to
    /// turn it off. Called whenever ``mixerStrips`` changes.
    func releaseSolosOffMixer() {
        let gone = soloedStrips.subtracting(mixerStrips.map(\.id))
        guard !gone.isEmpty else { return }
        for id in gone {
            mixer.setSoloed(false, forInput: id)
        }
        soloedStrips.subtract(gone)
    }

    /// The soloed strips after one solo click, as a pure function: a plain
    /// click adds or removes its strip, and an exclusive one soloing a strip
    /// leaves that strip alone soloed. An exclusive click unsoloing a strip
    /// just removes it.
    ///
    /// - Parameters:
    ///   - current: The soloed strips before the click.
    ///   - isSoloed: Whether the click solos the strip.
    ///   - id: The clicked strip's input id.
    ///   - exclusive: Whether the click was exclusive (Option-click).
    /// - Returns: The soloed strips after the click.
    nonisolated static func soloedStrips(
        after current: Set<InputID>, setting isSoloed: Bool, for id: InputID, exclusive: Bool
    ) -> Set<InputID> {
        guard isSoloed else { return current.subtracting([id]) }
        return exclusive ? [id] : current.union([id])
    }

    /// Turns one channel strip's audio follows video on or off (GLOSSARY.md,
    /// "Audio follows video"): with it on, the strip feeds the program mix
    /// only while its input is in the program shot. Applied at once, as a
    /// cut, and persisted in the active preset. No device lifecycle change,
    /// so no reconfigure pass; the toggle's own `tap` records the click.
    ///
    /// - Parameters:
    ///   - followsProgram: Whether the strip's audio follows video.
    ///   - id: The strip's input id.
    func setStripFollowsProgram(_ followsProgram: Bool, forStrip id: InputID) {
        guard let index = mixerStrips.firstIndex(where: { $0.id == id }) else { return }
        mixerStrips[index].followsProgram = followsProgram
        syncProgramPresence()
        scheduleAutosave()
    }

    /// The discovered audio inputs that are **not** on the mixer, in listing
    /// order — what the Add Channel menu offers. An absent device that is
    /// not yet a strip cannot be offered: the list draws from discovery.
    var audioInputsOffMixer: [InputChoice] {
        audioInputs.filter { !isOnMixer($0.id) }
    }

    /// Whether an input has a channel strip on the mixer — dormant or not.
    ///
    /// - Parameter id: The input to ask about.
    /// - Returns: Whether the active preset's mix holds a strip for it.
    func isOnMixer(_ id: InputID) -> Bool {
        mixerStrips.contains { $0.id == id }
    }

    /// Whether an input's strip is feeding the program mix now: on the mixer,
    /// unmuted, its device discovered, and on program when its audio follows
    /// video. Lights an audio row's program tally in the sidebar.
    ///
    /// - Parameter id: The input to ask about.
    /// - Returns: Whether the input is live in the mix.
    func isLiveInMix(_ id: InputID) -> Bool {
        mixerStrips.contains { $0.id == id && !$0.isMuted && $0.isPresent(onProgram: programInputIDs) }
            && audioInputs.contains { $0.id == id }
    }

    /// Adds a channel strip for a discovered audio input at the end of the
    /// row, muted at unity and centered (``MixerStrip/added(_:)``), so it
    /// starts no device and changes nothing on air. An input already on the
    /// mixer, or one discovery does not hold, changes nothing
    /// (ARCHITECTURE.md, "Per-strip routing", the amendment of 2026-11-07).
    ///
    /// - Parameter id: The audio input to add.
    /// - Returns: Whether a strip was added.
    @discardableResult
    func addStrip(for id: InputID) -> Bool {
        guard !isOnMixer(id), let input = audioInputs.first(where: { $0.id == id }) else { return false }
        // An audio file or a sound-only feed produces no video, so it is in
        // no shot and its strip must not follow one (``MixerStrip/defaultFollowsProgram(for:hasPicture:)``).
        let hasPicture = videoInputs.contains { $0.id == id }
        mixerStrips.append(MixerStrip.added(input, hasPicture: hasPicture))
        scheduleAutosave()
        return true
    }

    /// Removes a channel strip from the mixer, and so from the active
    /// preset's authored channels, with its level, pan, and effect chain. A
    /// running device stops (the audio pass reports `input.stopped`, reason
    /// `stripMutedOrRemoved`). The input stays discovered, ready to add again.
    ///
    /// - Parameter id: The strip's input id.
    func removeStrip(_ id: InputID) async {
        guard let index = mixerStrips.firstIndex(where: { $0.id == id }) else { return }
        mixerStrips.remove(at: index)
        scheduleAutosave()
        await reconfigureAudio()
    }

    /// Adds the muted strip for a **video file with sound** just placed in a
    /// shot, when it is not on the mixer yet (``MixerStrip/mediaStrip(for:strips:discovered:)``).
    /// Placing the file is the use, so its sound needs no separate add;
    /// removing the layer later leaves the strip, whose settings are the
    /// operator's work. Called from every edit that binds an input to a shot.
    ///
    /// - Parameter input: The input just placed in a shot.
    func addStripForMediaSound(_ input: InputID) {
        guard let strip = MixerStrip.mediaStrip(for: input, strips: mixerStrips, discovered: audioInputs) else {
            return
        }
        mixerStrips.append(strip)
        scheduleAutosave()
    }
}
