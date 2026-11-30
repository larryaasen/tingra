//
//  AudioMixer.swift
//  TingraAudio
//
//  Created by Larry Aasen on 2026-07-12.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

@preconcurrency import AVFoundation
import CoreMedia
import Synchronization
import TingraEventBus
import TingraPlugInKit

/// The mixer: the audio surface of the engine, combining every audio input
/// into the program mix (GLOSSARY.md, "Mixer") — one ``ChannelStrip`` per
/// input, each with a level and a mute. It replaces the single-microphone
/// pass-through the CLI era streamed with a real mixing stage, the audio
/// counterpart of the video side's `Compositor`.
///
/// A **mix tick** paced by the injected clock produces one mixed program
/// audio block per ``MixFormat/blockFrames`` (CLOCK.md's tick model applied
/// to audio): each tick sums every unmuted strip's queued samples — scaled
/// by its level and placed by its pan (the equal-power law normalized to
/// unity at center; see ``panGains(_:)``) — into a stereo block stamped with
/// the tick's master clock time.
/// Because tick deadlines are absolute positions on the master clock
/// (`T0 + n × blockDuration`), consecutive blocks form a perfectly
/// contiguous, monotonic PTS sequence — exactly what the compression sinks
/// want, mirroring the program video frame's tick-time rule.
///
/// Each strip's incoming audio is normalized once, at channel intake
/// (``ChannelNormalizer``): float32, deinterleaved, at the mix rate. Mono
/// sources spread equally into both program channels; stereo sources map
/// left/right; channels past the first two are dropped. Within a channel the
/// queue is a FIFO capped at one second — a stalled or disconnected input
/// contributes silence (a stalled input never stalls the program), and a
/// drifting-fast input drops its oldest samples at the cap rather than
/// growing latency without bound. The mix is a float sum with no bus clamp:
/// float32 has headroom, and delivery saturates at compression.
///
/// Each strip's consumed samples pass through its **effect chain** in
/// signal order before anything else touches them — post-intake,
/// pre-fader (``setEffects(_:forInput:)``; ARCHITECTURE.md, "Audio effect
/// chains") — so the chain shapes what the meter reads and what the fader
/// rides.
///
/// While a meter consumer is attached (``meterReadings()``), the same walk
/// also measures every channel's consumed samples — pre-fader, after the
/// effect chain but before level, pan, and mute — into one ``MeterBlock``
/// per tick: a byproduct of the mix, never a second pass, and per-block
/// data that never rides the event bus (EVENTS.md; ARCHITECTURE.md,
/// "Per-strip meters").
///
/// Downstream of every strip sits one master stage: the **master fade**
/// (``setMasterFade(_:duration:)``), the audio half of **fade to black**
/// (GLOSSARY.md) — a latching ramp of everything leaving the mixer, down to
/// silence and back. It applies after every chain, level, pan, and mute, and
/// before the master reading above, so a faded-down master meters as silence
/// while every strip meter keeps showing its input delivering. Its picture
/// half is `Compositor.setFadeToBlack(_:duration:)`, which a caller owning
/// both drives alongside it. Beside it sits the **master mute**
/// (``setMasterMuted(_:)``): the same stage, a one-block ramp to silence
/// and back that takes only the sound off air while the picture keeps
/// going. The two latch independently and their gains multiply, so neither
/// can undo the other.
///
/// Between the strips and the master sits each strip's **program presence**
/// (``setProgramPresence(_:forInput:rampDuration:)``), the engine half of
/// **audio follows video** (GLOSSARY.md): a per-input gain, post-fader and
/// multiplied with level and pan, that the caller ramps down while the
/// input's picture is off program and back up when it is taken — over a
/// transition's duration, or one block for a cut. The mixer knows nothing of
/// shots; the caller decides presence. An input never set is present.
///
/// Beside the program mix the same walk builds the **monitor feed**
/// (``monitorAudio(bufferingPolicy:)``), what the operator's headphones
/// play. With nothing soloed it is the program block itself. While any strip
/// is **soloed** (``setSoloed(_:forInput:)``; GLOSSARY.md, "Solo") it is
/// instead the sum of the soloed strips, **pre-fader**: after each strip's
/// effect chain and pan, before its level, mute, program presence, and the
/// master stage. Solo is a listen, never a cut: it changes only the monitor
/// feed, so the program mix, the stream, and the recording never hear it
/// (ARCHITECTURE.md, "Solo").
///
/// The mixer emits from its first tick — silence before any strip delivers —
/// so the program mix, like the program video, is a live canvas at the tick
/// rate from the moment it starts. Level, pan, and mute changes are gesture-rate
/// controls and deliberately report no events (the `updateShot` rule,
/// EVENTS.md); observability comes from the app's `tap` events, and only
/// ``start()``/``stop()`` report `mixer.started`/`mixer.stopped`.
///
/// Ownership (ARCHITECTURE.md, "Frame ownership across the `Input` seam"):
/// each strip's fill task is the one holder of that input's captured
/// buffers, consuming each buffer entirely as it normalizes it into the
/// channel queue; mixed blocks are freshly allocated, so the rule carries
/// over to every block the mixer yields.
///
/// The mutating controls (``setChannelStrips(_:)``, ``setLevel(_:forInput:)``,
/// ``setPan(_:forInput:)``, ``setMuted(_:forInput:)``,
/// ``setProgramPresence(_:forInput:rampDuration:)``, ``start()``,
/// ``stop()``) are meant to be driven
/// from one context (the app's main actor); they are internally locked but
/// not designed for concurrent callers racing each other — the same contract
/// as the `Compositor`.
public final class AudioMixer: Sendable {
    /// The clock whose tick paces the mix (the master clock in production, a
    /// synthetic clock in tests).
    private let clock: any EngineClock

    /// The mix sample rate and block size every block is produced at.
    private let format: MixFormat

    /// The host's event bus, carrying the mixer's control-plane events
    /// (never per-block traffic — EVENTS.md).
    private let eventBus: EventBus

    /// The most queued frames a channel may hold — one second at the mix
    /// rate. Beyond it the oldest samples are dropped, bounding the latency
    /// a drifting-fast input can accumulate.
    private let queueCapacity: Int

    /// The mixer's live state behind a mutex — the fill tasks, the mix task,
    /// and the program-audio consumer all touch it from different tasks.
    private let state = Mutex(State())

    /// The mutable mixer state.
    private struct State {
        /// The live channels, keyed by input id, in no particular order —
        /// mixing is commutative, so strip order carries no meaning.
        var channels: [InputID: ChannelState] = [:]

        /// The single active program-audio consumer, while attached.
        var programContinuation: AsyncStream<CapturedAudio>.Continuation?

        /// The single active meter consumer, while attached — measurement
        /// only happens while this is non-nil, so an unwatched meter costs
        /// nothing.
        var meterContinuation: AsyncStream<MeterBlock>.Continuation?

        /// The **master fade** — the audio half of fade to black, open until
        /// the operator takes the program down (GLOSSARY.md, "Fade to
        /// black").
        var fade = MasterFade()

        /// The **master mute** — sound off air with the picture kept, open
        /// until the operator mutes the master (GLOSSARY.md, "Master
        /// mute"). A ``MasterFade`` whose travel is always one block: the
        /// same exact-endpoint ramp, short enough to read as instant and
        /// long enough not to click.
        var mute = MasterFade()

        /// Each input's **program presence** — whether its strip reaches the
        /// program mix under audio follows video (GLOSSARY.md, "Audio
        /// follows video") — keyed by input id **independently of
        /// ``channels``**, so a caller can set it before the strip joins the
        /// mix. An input with no entry is present; an entry that comes to
        /// rest present is dropped, so the map holds only what differs from
        /// the default. Survives ``AudioMixer/stop()``: it mirrors the
        /// program, which the caller owns.
        var presence: [InputID: PresenceRamp] = [:]

        /// The single active monitor-feed consumer, while attached.
        var monitorContinuation: AsyncStream<CapturedAudio>.Continuation?

        /// The soloed inputs, keyed independently of ``channels`` like
        /// ``presence``: soloing an input not on the mixer is harmless, it
        /// simply contributes nothing. Empty means the monitor feed is the
        /// program.
        var soloed: Set<InputID> = []

        /// The running mix task, while started.
        var mixTask: Task<Void, Never>?
    }

    /// One input's program-presence gain and its ramp, counted in mix blocks
    /// like the master fade (ARCHITECTURE.md, "Audio follows video").
    ///
    /// The gain travels from where it was when last retargeted
    /// (``startGain``) to the target (`0` or `1`) over a whole number of
    /// blocks, as an integer position over an integer total — divided, never
    /// accumulated, for ``MasterFade``'s reason. Unlike the master fade it
    /// re-times from the **current** gain rather than rescaling a fixed
    /// full-travel slope: a take made mid-crossfade is a new transition,
    /// which runs its own duration from wherever the sound had reached, and
    /// rescaling a long travel onto a one-block cut would round the gain to
    /// an endpoint — a jump, which clicks. At rest the gain *is* the target,
    /// returned rather than computed, so both endpoints are exact and a strip
    /// brought back up mixes byte-identically to one that never went down.
    struct PresenceRamp {
        /// The gain the current travel started from, `0`...`1`.
        var startGain: Double = 1

        /// The gain the travel is heading for: `1` (present) or `0`
        /// (absent). The **latch**.
        var targetGain: Double = 1

        /// The number of mix blocks the current travel spans, at least one.
        var totalBlocks: Int = 1

        /// How far along the current travel the gain sits,
        /// `0`...``totalBlocks``; at ``totalBlocks`` the ramp is at rest.
        var position: Int = 1

        /// The input's current presence gain — exactly the target at rest.
        var gain: Double {
            guard position < totalBlocks else { return targetGain }
            return startGain + (targetGain - startGain) * Double(position) / Double(totalBlocks)
        }

        /// The gain this block ends at — where ``gain`` will be once the
        /// block has been rendered, for per-sample interpolation across it.
        var endGain: Double {
            var next = self
            next.advance()
            return next.gain
        }

        /// Whether the input is present on program or on its way there.
        var isPresent: Bool { targetGain > 0 }

        /// Whether the ramp is at rest fully present — the default state,
        /// in which the presence stage leaves a strip untouched.
        var isRestingPresent: Bool { position >= totalBlocks && targetGain == 1 }

        /// Advances the ramp by one block, stopping at rest.
        mutating func advance() {
            if position < totalBlocks { position += 1 }
        }

        /// Points the ramp at present or absent over `totalBlocks` blocks,
        /// starting from the gain it has reached.
        ///
        /// - Parameters:
        ///   - present: `true` to head for unity, `false` for silence.
        ///   - newTotal: The block count the travel spans (at least 1).
        mutating func retarget(present: Bool, totalBlocks newTotal: Int) {
            startGain = gain
            targetGain = present ? 1 : 0
            totalBlocks = max(1, newTotal)
            position = 0
        }
    }

    /// The master fade's latching state and its ramp, counted in mix blocks
    /// the way the compositor's counts program ticks — two ramps on two
    /// cadences from one requested duration, landing within a block of each
    /// other (ARCHITECTURE.md, "Fade to black").
    /// The ramp is **counted in blocks and divided**, never accumulated as a
    /// running float, for the reason recorded on the compositor's twin:
    /// subtracting an uneven per-block step leaves a residue (`1` minus
    /// `1/3` three times lands on `1.1e-16`, not `0`), and a residue means
    /// ``isActive`` never goes false again — so after one fade cycle the mix
    /// would be scaled by `0.9999999999999999` on every block for the rest
    /// of the session instead of being left alone. Dividing an integer
    /// position by an integer total makes both endpoints exact, so bringing
    /// the master back up restores a **byte-identical** mix rather than an
    /// inaudibly-close one.
    struct MasterFade {
        /// The number of mix blocks a whole open-to-silent travel spans, at
        /// least one. Fixed for the travel, so a fade interrupted mid-ramp
        /// reverses at the same rate from wherever it had reached.
        var totalBlocks: Int = 1

        /// How far along that travel the master currently sits,
        /// `0`...`totalBlocks`.
        var position: Int = 0

        /// Where the ramp is heading — `totalBlocks` after a fade down, `0`
        /// after a fade up. The **latch**.
        var targetPosition: Int = 0

        /// The master's current linear gain, `1` (open) down to `0`
        /// (silent) — exact at both ends by construction.
        var gain: Double { 1 - Double(position) / Double(totalBlocks) }

        /// The gain this block ends at — where ``gain`` will be once the
        /// block has been rendered. Interpolating from `gain` to this across
        /// the block's samples is what keeps a scripted ramp free of the
        /// zipper a per-block step would produce; a strip's hand-ridden
        /// level needs no such thing.
        var endGain: Double {
            var next = self
            next.advance()
            return next.gain
        }

        /// Whether the master is anything other than fully open — the test
        /// for whether the fade pass has to run at all.
        var isActive: Bool { position != 0 || targetPosition != 0 }

        /// Whether the master is faded down or on its way there.
        var isFaded: Bool { targetPosition > 0 }

        /// Advances the ramp by one block, stopping on the target.
        mutating func advance() {
            if position < targetPosition {
                position += 1
            } else if position > targetPosition {
                position -= 1
            }
        }

        /// Points the ramp at silence or at unity over `totalBlocks` blocks,
        /// rescaling how far it has already travelled onto the new block
        /// count so an interrupted fade keeps the level it was at.
        ///
        /// - Parameters:
        ///   - faded: `true` to head for silence, `false` for unity.
        ///   - newTotal: The block count a whole travel spans (at least 1).
        mutating func retarget(faded: Bool, totalBlocks newTotal: Int) {
            if newTotal != totalBlocks {
                position = Int(((1 - gain) * Double(newTotal)).rounded())
                totalBlocks = newTotal
            }
            targetPosition = faded ? newTotal : 0
        }
    }

    /// One channel strip's live state: its controls and its queue.
    private struct ChannelState {
        /// The strip's linear gain (negative treated as `0`).
        var level: Double

        /// The strip's pan position (clamped to `-1`...`1` at the mix).
        var pan: Double

        /// Whether the strip is muted.
        var isMuted: Bool

        /// The strip's effect chain, in signal order (the chain *is* its
        /// array — GLOSSARY.md, "Channel strip"). Each tick's consumed
        /// samples pass through it in place, post-intake and pre-fader —
        /// before the meter and before level, pan, and mute — so the
        /// chain shapes what the fader rides and what the meter reads
        /// (ARCHITECTURE.md, "Audio effect chains").
        var effects: [any AudioEffect] = []

        /// Queued normalized samples, channel-major (one array per source
        /// channel, equal lengths) — the FIFO the mix tick consumes.
        var queue: [[Float]] = []

        /// The task draining the input's `audio()` stream into the queue.
        var fillTask: Task<Void, Never>?
    }

    /// Creates a mixer.
    ///
    /// - Parameters:
    ///   - clock: The clock whose tick paces the mix.
    ///   - format: The mix sample rate and block size (default 48 kHz,
    ///     1024-frame blocks).
    ///   - eventBus: The host's event bus.
    public init(
        clock: any EngineClock,
        format: MixFormat = MixFormat(),
        eventBus: EventBus
    ) {
        self.clock = clock
        self.format = format
        self.eventBus = eventBus
        self.queueCapacity = Int(format.sampleRate)
    }

    /// How many un-taken blocks ``programAudio(bufferingPolicy:)`` and
    /// ``meterReadings(bufferingPolicy:)`` hold by default: 48 blocks of
    /// 1024 frames at 48 kHz, one second — the same one-second cap each
    /// channel's intake queue already has, so a consumer that stalls loses
    /// what it could not have played on time anyway and the buffer can
    /// never grow past a second (ARCHITECTURE.md, "Bounded frame streams").
    public static let bufferedBlockCount = 48

    /// The program-audio stream: one mixed block per mix tick, PTS on the
    /// master clock. A new call replaces the previous consumer (finishing
    /// its stream), matching the one-consumer contract the media seams use.
    ///
    /// **Bounded by default** to the newest ``bufferedBlockCount`` blocks
    /// (one second): audio is continuous, so unlike a frame stream the
    /// newest block alone would drop sound whenever the consumer breathed,
    /// but an unbounded buffer behind a stalled consumer would grow without
    /// limit. A test that counts every block off a synthetic clock passes
    /// `.unbounded`.
    ///
    /// - Parameter bufferingPolicy: How many un-taken blocks the stream
    ///   holds. Defaults to the newest second.
    public func programAudio(
        bufferingPolicy: AsyncStream<CapturedAudio>.Continuation.BufferingPolicy = .bufferingNewest(
            bufferedBlockCount)
    ) -> AsyncStream<CapturedAudio> {
        AsyncStream(bufferingPolicy: bufferingPolicy) { continuation in
            let previous = state.withLock { state in
                let previous = state.programContinuation
                state.programContinuation = continuation
                return previous
            }
            previous?.finish()
        }
    }

    /// The monitor feed: one block per mix tick, stamped like the program's —
    /// the program block itself while nothing is soloed, and the pre-fader
    /// sum of the soloed strips while anything is (``setSoloed(_:forInput:)``).
    /// A new call replaces the previous consumer (finishing its stream), the
    /// one-consumer contract of ``programAudio(bufferingPolicy:)``, and the
    /// same one-second bound by default.
    ///
    /// A stream of its own rather than a branch on the program stream, so the
    /// stream and the recording can never receive the solo bus, whatever the
    /// consumer does.
    ///
    /// - Parameter bufferingPolicy: How many un-taken blocks the stream
    ///   holds. Defaults to the newest second.
    public func monitorAudio(
        bufferingPolicy: AsyncStream<CapturedAudio>.Continuation.BufferingPolicy = .bufferingNewest(
            bufferedBlockCount)
    ) -> AsyncStream<CapturedAudio> {
        AsyncStream(bufferingPolicy: bufferingPolicy) { continuation in
            let previous = state.withLock { state in
                let previous = state.monitorContinuation
                state.monitorContinuation = continuation
                return previous
            }
            previous?.finish()
        }
    }

    /// Solos or unsolos one input: while any input is soloed, the monitor
    /// feed carries only the soloed strips, pre-fader, instead of the
    /// program (``monitorAudio(bufferingPolicy:)``). Several inputs may be
    /// soloed at once, and they sum. The program mix is untouched either way.
    ///
    /// Gesture-rate like a mute, so it reports no event; the app's `tap`
    /// records it. The switch between program and solo happens on the next
    /// block boundary.
    ///
    /// - Parameters:
    ///   - soloed: Whether the input is soloed.
    ///   - id: The input.
    public func setSoloed(_ soloed: Bool, forInput id: InputID) {
        state.withLock { state in
            if soloed {
                state.soloed.insert(id)
            } else {
                state.soloed.remove(id)
            }
        }
    }

    /// The inputs currently soloed — empty while the monitor feed is the
    /// program.
    public var soloedInputs: Set<InputID> {
        state.withLock { $0.soloed }
    }

    /// The meter stream: one ``MeterBlock`` per mix tick while the mixer
    /// runs, measuring every strip's signal **pre-fader** — after the
    /// strip's effect chain, before level, pan, and mute; see
    /// ``MeterReading`` — as a byproduct of the same walk
    /// the tick already makes over every channel's samples, never a second
    /// pass. The same block carries the **post-fader** master reading
    /// (``StereoMeterReading``), measured on the summed program block once
    /// every strip has contributed. Readings are per-block data, so they ride this dedicated stream
    /// and never the event bus (EVENTS.md, control plane only). A new call
    /// replaces the previous consumer (finishing its stream) — the
    /// one-consumer contract of ``programAudio(bufferingPolicy:)``.
    ///
    /// Bounded by default to the newest ``bufferedBlockCount`` blocks, like
    /// the program audio: a peak hold folded from this stream misses nothing
    /// while its consumer is within a second of the mix, and a consumer
    /// further behind than that loses old readings rather than growing the
    /// buffer without limit.
    ///
    /// - Parameter bufferingPolicy: How many un-taken blocks the stream
    ///   holds. Defaults to the newest second.
    public func meterReadings(
        bufferingPolicy: AsyncStream<MeterBlock>.Continuation.BufferingPolicy = .bufferingNewest(bufferedBlockCount)
    ) -> AsyncStream<MeterBlock> {
        AsyncStream(bufferingPolicy: bufferingPolicy) { continuation in
            let previous = state.withLock { state in
                let previous = state.meterContinuation
                state.meterContinuation = continuation
                return previous
            }
            previous?.finish()
        }
    }

    /// Sets the channel strips whose audio feeds the mix. Inputs must
    /// already be started (the mixer mixes; it does not own device
    /// lifecycle — the caller's policy decides whether a muted strip's
    /// device keeps capturing). Strips no longer present have their fill
    /// task cancelled and their queue cleared; newly present strips get a
    /// fill task normalizing their `audio()` into a queue; strips already
    /// present just take the new level and mute.
    ///
    /// - Parameter strips: The channel strips of the mix.
    public func setChannelStrips(_ strips: [ChannelStrip]) {
        let desiredIDs = Set(strips.map(\.input.id))
        // Snapshot the audio streams for genuinely new inputs outside the
        // lock: `audio()` finishes any previous consumer (one holder at a
        // time), so it must be called once per new input, never for one
        // already being drained.
        let trackedIDs = state.withLock { Set($0.channels.keys) }
        let newStreams = strips.filter { !trackedIDs.contains($0.input.id) }
            .map { ($0.input.id, $0.input.audio()) }
        let sampleRate = format.sampleRate

        let removedFillTasks: [Task<Void, Never>] = state.withLock { state in
            var removed: [Task<Void, Never>] = []
            for (id, channel) in state.channels where !desiredIDs.contains(id) {
                if let task = channel.fillTask { removed.append(task) }
                state.channels[id] = nil
            }
            for strip in strips {
                let id = strip.input.id
                if var existing = state.channels[id] {
                    existing.level = strip.level
                    existing.pan = strip.pan
                    existing.isMuted = strip.isMuted
                    state.channels[id] = existing
                }
            }
            for (id, stream) in newStreams {
                guard let strip = strips.first(where: { $0.input.id == id }) else { continue }
                var channel = ChannelState(level: strip.level, pan: strip.pan, isMuted: strip.isMuted)
                channel.fillTask = Task { [weak self] in
                    var normalizer = ChannelNormalizer(sampleRate: sampleRate)
                    for await audio in stream {
                        // Per-block pool, for the same reason as the mix
                        // tick: `AVAudioConverter` runs here, and a channel
                        // delivering a backlog is drained without suspending.
                        let normalized = autoreleasepool { normalizer.normalize(audio) }
                        guard let samples = normalized else { continue }
                        self?.enqueue(samples, for: id)
                    }
                }
                state.channels[id] = channel
            }
            return removed
        }
        for task in removedFillTasks {
            task.cancel()
        }
    }

    /// Sets one strip's level, applied from the next mix tick. Unknown ids
    /// are ignored (the strip was removed since the control was drawn — a
    /// stale gesture, not an error). Gesture-rate: deliberately reports no
    /// event (EVENTS.md; the `updateShot` rule).
    ///
    /// - Parameters:
    ///   - level: The strip's linear gain (negative treated as `0`).
    ///   - id: The strip's input id.
    public func setLevel(_ level: Double, forInput id: InputID) {
        state.withLock { $0.channels[id]?.level = level }
    }

    /// Sets one strip's pan position, applied from the next mix tick.
    /// Unknown ids are ignored, like ``setLevel(_:forInput:)``. Gesture-rate:
    /// deliberately reports no event (EVENTS.md; the `updateShot` rule).
    ///
    /// - Parameters:
    ///   - pan: The strip's pan position, `-1` (hard left) to `1` (hard
    ///     right); values outside that range are clamped.
    ///   - id: The strip's input id.
    public func setPan(_ pan: Double, forInput id: InputID) {
        state.withLock { $0.channels[id]?.pan = pan }
    }

    /// Sets one strip's mute, applied from the next mix tick. Unknown ids
    /// are ignored, like ``setLevel(_:forInput:)``.
    ///
    /// - Parameters:
    ///   - isMuted: Whether the strip is muted.
    ///   - id: The strip's input id.
    public func setMuted(_ isMuted: Bool, forInput id: InputID) {
        state.withLock { $0.channels[id]?.isMuted = isMuted }
    }

    /// Sets one strip's effect chain, applied from the next mix tick — a
    /// structural chain change (add, remove, reorder, or adopting a
    /// preset's authored chain), replacing the previous instances and
    /// their processing state. For a parameter edit on an existing slot
    /// use ``setEffectParameters(_:forEffectAt:forInput:)``, which keeps
    /// filter memory intact. Unknown ids are ignored, like
    /// ``setLevel(_:forInput:)``; deliberately reports no event (the
    /// `updateShot` rule — the app's `tap` events carry observability).
    ///
    /// - Parameters:
    ///   - effects: The strip's effect instances, in signal order.
    ///   - id: The strip's input id.
    public func setEffects(_ effects: [any AudioEffect], forInput id: InputID) {
        state.withLock { $0.channels[id]?.effects = effects }
    }

    /// Applies a parameter payload to one slot of a strip's effect chain,
    /// in place — the gesture-rate control for a dragging effect slider:
    /// the instance keeps its processing state (filter memory, envelopes),
    /// only its settings change from the next mix tick. Unknown ids and
    /// out-of-range slots are ignored (a stale gesture, not an error);
    /// deliberately reports no event, like ``setLevel(_:forInput:)``.
    ///
    /// - Parameters:
    ///   - parameters: The parameter values to apply.
    ///   - index: The effect's position in the strip's chain.
    ///   - id: The strip's input id.
    public func setEffectParameters(_ parameters: [String: JSONValue], forEffectAt index: Int, forInput id: InputID) {
        state.withLock { state in
            guard var channel = state.channels[id], channel.effects.indices.contains(index) else { return }
            channel.effects[index].setParameters(parameters)
            state.channels[id] = channel
        }
    }

    /// Points one input's **program presence** at present or absent, ramping
    /// over `rampDuration` — the engine half of **audio follows video**
    /// (GLOSSARY.md; ARCHITECTURE.md, "Audio follows video").
    ///
    /// The presence gain applies **post-fader**, multiplied with the strip's
    /// level and pan: a strip whose input is absent from program contributes
    /// nothing to the mix, while its pre-fader strip meter keeps reading what
    /// the input delivers. Mute still wins — a muted strip is silent whatever
    /// its presence. The mixer has no idea what a shot is (`TingraAudio` does
    /// not import `TingraComposition`): the caller decides which inputs are
    /// on program and drives this, and an input whose presence was never set
    /// is present, so a caller that never uses audio follows video mixes
    /// exactly as before.
    ///
    /// The ramp is linear, counted in mix blocks, and interpolated per
    /// sample: a transition's crossfade passes its duration; a **cut** passes
    /// zero and gets the one-block minimum — instant to the ear, with no
    /// click. A call while a ramp is in flight re-times from the gain it has
    /// reached. An input not on the mix yet lands on its presence at once —
    /// there is nothing audible to ramp — so a strip added absent never
    /// mixes a single block. Presence is **latching state**: a call with the presence
    /// already in effect does nothing — not even re-timing an in-flight
    /// ramp — so the caller can re-assert it freely. Keyed by input id
    /// independently of the strips, so it may be set before
    /// ``setChannelStrips(_:)`` adds the input and survives its removal and
    /// ``stop()``. Gesture-rate, like ``setLevel(_:forInput:)``: reports no
    /// event.
    ///
    /// - Parameters:
    ///   - present: Whether the input's strip should reach the program mix.
    ///   - id: The strip's input id.
    ///   - rampDuration: The ramp length in seconds (default `0`: a cut).
    ///     Clamped to at least one block.
    public func setProgramPresence(_ present: Bool, forInput id: InputID, rampDuration: TimeInterval = 0) {
        let blocks = Self.blockCount(for: rampDuration, format: format)
        state.withLock { state in
            var ramp = state.presence[id] ?? PresenceRamp()
            guard ramp.isPresent != present else { return }
            guard state.channels[id] != nil else {
                // Not on the mix, so nothing is audible to ramp: land on the
                // target at once, so a strip added absent never mixes even
                // the one declick block a cut would give it.
                state.presence[id] = present ? nil : PresenceRamp(startGain: 0, targetGain: 0)
                return
            }
            ramp.retarget(present: present, totalBlocks: blocks)
            state.presence[id] = ramp
        }
    }

    /// Whether an input is present on program or on its way there — the
    /// latch ``setProgramPresence(_:forInput:rampDuration:)`` sets, not the
    /// ramp's current position. An input never set is present.
    ///
    /// - Parameter id: The input to ask about.
    /// - Returns: Whether the input's strip reaches, or is heading to reach,
    ///   the program mix.
    public func isPresentOnProgram(_ id: InputID) -> Bool {
        state.withLock { $0.presence[id]?.isPresent ?? true }
    }

    /// Fades the **master** — everything leaving the mixer once every channel
    /// strip has contributed (GLOSSARY.md, "Master") — down to silence over
    /// `duration`, or back up, and **latches** there.
    ///
    /// This is the audio half of **fade to black** (GLOSSARY.md), and it is
    /// deliberately not named for black: at the master there is no picture,
    /// only silence. The picture half is
    /// `Compositor.setFadeToBlack(_:duration:)`; the two engine libraries do
    /// not depend on each other, so a caller taking the whole program off air
    /// drives both (ARCHITECTURE.md, "Fade to black").
    ///
    /// It sits downstream of every strip's effect chain, level, pan, and
    /// mute, and upstream of the post-fader **master meter** — so while the
    /// master is faded down the master meter reads silence while every strip
    /// meter keeps showing its input delivering, pre-fader. That asymmetry is
    /// the point: the operator can see their microphone is live *and* see
    /// that nobody can hear it.
    ///
    /// Fading changes nothing about the strips and stops no device: a muted
    /// strip stays muted, an open one stays open, and bringing the master
    /// back up restores exactly the mix that was there.
    ///
    /// - Parameters:
    ///   - faded: `true` to fade the master to silence, `false` to bring it
    ///     back up. Calling it again with the value already in effect
    ///     re-times the ramp toward the same target and is otherwise
    ///     harmless.
    ///   - duration: The ramp length in seconds, for a full open-to-silent
    ///     travel (default: half a second, the broadcast-typical length a
    ///     dissolve uses). Clamped to at least one block, so a zero or
    ///     negative duration still completes on the next mix tick.
    public func setMasterFade(_ faded: Bool, duration: TimeInterval = AudioMixer.defaultMasterFadeDuration) {
        let blocks = Self.blockCount(for: duration, format: format)
        state.withLock { state in
            state.fade.retarget(faded: faded, totalBlocks: blocks)
        }
        eventBus.event(
            "master.fade",
            domain: .audio,
            params: [
                "state": .string(faded ? "silent" : "open"),
                "durationSeconds": .double(duration),
            ]
        )
    }

    /// Whether the master is faded down or on its way there — the latch
    /// ``setMasterFade(_:duration:)`` sets, not the ramp's current position.
    public var isMasterFaded: Bool {
        state.withLock { $0.fade.isFaded }
    }

    /// Mutes or unmutes the **master** — everything leaving the mixer — and
    /// **latches** there: the stream and the recording go silent while the
    /// program's picture keeps going (GLOSSARY.md, "Master mute").
    ///
    /// The same master stage as ``setMasterFade(_:duration:)`` — downstream
    /// of every strip, upstream of the post-fader master meter — so a muted
    /// master meters silence while every strip meter keeps reading its
    /// input. It ramps over **one block** (about 21 ms at the default
    /// format) rather than cutting on a sample, which would click, and it
    /// latches independently of the fade: the two gains multiply, so
    /// unmuting a faded-down master leaves it silent, and bringing the fade
    /// up leaves a muted master muted.
    ///
    /// It changes nothing about the strips and stops no device, so
    /// unmuting restores exactly the mix that was there. Reports
    /// `master.mute` when the latch changes; a call with the value already
    /// in effect does nothing.
    ///
    /// - Parameter muted: `true` to silence the master, `false` to open it.
    public func setMasterMuted(_ muted: Bool) {
        let changed = state.withLock { state in
            guard state.mute.isFaded != muted else { return false }
            state.mute.retarget(faded: muted, totalBlocks: 1)
            return true
        }
        guard changed else { return }
        eventBus.event(
            "master.mute",
            domain: .audio,
            params: ["state": .string(muted ? "muted" : "open")]
        )
    }

    /// Whether the master is muted — the latch ``setMasterMuted(_:)`` sets,
    /// not the ramp's current position.
    public var isMasterMuted: Bool {
        state.withLock { $0.mute.isFaded }
    }

    /// The master fade's default ramp length, matching the compositor's
    /// `Transition.defaultDissolveDuration` — the broadcast-typical half
    /// second — rather than inventing a second convention. It is declared
    /// here rather than imported because `TingraAudio` and
    /// `TingraComposition` are siblings that do not depend on each other.
    public static let defaultMasterFadeDuration: TimeInterval = 0.5

    /// Converts a fade duration in seconds to the whole number of mix blocks
    /// it spans — at least one, so a zero or negative duration still
    /// completes on the next tick rather than never finishing (the
    /// compositor's `tickCount(for:frameRate:)` rule, one cadence over).
    ///
    /// - Parameters:
    ///   - duration: The requested ramp length in seconds.
    ///   - format: The mix format whose block size and sample rate set the
    ///     cadence.
    /// - Returns: The block count the ramp spans.
    static func blockCount(for duration: TimeInterval, format: MixFormat) -> Int {
        let blocksPerSecond = format.sampleRate / Double(format.blockFrames)
        return max(1, Int((duration * blocksPerSecond).rounded()))
    }

    /// Starts the mix tick: the mixer sums and yields one block per tick
    /// until ``stop()`` — silence before any strip delivers. Idempotent — a
    /// second call while running does nothing.
    public func start() {
        let blockDuration = CMTime(
            value: CMTimeValue(format.blockFrames),
            timescale: CMTimeScale(format.sampleRate)
        )
        let clock = self.clock
        let format = self.format

        state.withLock { state in
            guard state.mixTask == nil else { return }
            state.mixTask = Task { [weak self] in
                // Catch up, never skip: a skipped mix tick is a hole in the
                // program audio, and the samples it would have consumed stay
                // queued, so monitor and stream latency would creep up by
                // every skipped block (CLOCK.md, "Late ticks").
                for await tickTime in clock.tick(every: blockDuration, lateTicks: .catchUp) {
                    guard !Task.isCancelled, let self else { break }
                    // One autorelease pool per block: the mixed block is
                    // built through AVFoundation, and a loop that has fallen
                    // behind is handed buffered ticks back to back without
                    // ever suspending, so nothing else drains the thread's
                    // pool (the compositor's tick loop leaked this way).
                    autoreleasepool {
                        self.mixBlock(at: tickTime, format: format)
                    }
                }
            }
        }
        eventBus.event(
            "mixer.started",
            domain: .audio,
            params: [
                "sampleRate": .int(Int(format.sampleRate)),
                "blockFrames": .int(format.blockFrames),
            ]
        )
    }

    /// Stops the mix tick, cancels every fill task, finishes the program and
    /// meter streams, and clears the channels. Safe to call more than once.
    public func stop() {
        let (mixTask, fillTasks, continuation, meterContinuation, monitorContinuation) = state.withLock { state in
            let taken = (
                state.mixTask, state.channels.values.compactMap(\.fillTask), state.programContinuation,
                state.meterContinuation, state.monitorContinuation
            )
            state.mixTask = nil
            state.channels.removeAll()
            state.programContinuation = nil
            state.meterContinuation = nil
            state.monitorContinuation = nil
            // Solo is session state and never persisted: a forgotten solo
            // leaves the operator hearing one strip and believing it is the
            // show.
            state.soloed.removeAll()
            // The master fade is session state, so a stopped mixer never
            // comes back up silent — a show must not reopen faded down.
            state.fade = MasterFade()
            // The master mute too: it is never persisted, for the same
            // reason — a forgotten mute is a silent show.
            state.mute = MasterFade()
            return taken
        }
        mixTask?.cancel()
        for task in fillTasks {
            task.cancel()
        }
        continuation?.finish()
        meterContinuation?.finish()
        monitorContinuation?.finish()
        eventBus.event("mixer.stopped", domain: .audio)
    }

    /// Runs one mix tick: consumes up to one block from every channel's
    /// queue (muted strips drain too, so unmuting never replays stale
    /// audio), passes each channel's consumed samples through its effect
    /// chain in signal order, sums the audible ones into a stereo block,
    /// and yields it stamped with the tick time. Missing samples are
    /// silence — an underrunning channel never stalls the block, and a
    /// channel that delivered nothing skips its chain (v1 effects are
    /// processors, not generators). While a meter consumer is attached,
    /// the same walk also measures each channel's consumed samples
    /// pre-fader — after the chain, before level, pan, and mute — and
    /// yields the tick's ``MeterBlock``. Each strip's contribution is also
    /// scaled by its **program presence** while that is anything but at rest
    /// present — interpolated per sample, and skipped entirely while absent
    /// at rest — and every presence ramp advances once. Last of all, while the **master
    /// fade** or the **master mute** is anything but fully open, the summed
    /// block is scaled by the master's ramping gain — the two multiplied — downstream of every strip and upstream of the
    /// post-fader master reading, both of which read the same summed arrays.
    private func mixBlock(at tickTime: CMTime, format: MixFormat) {
        let frames = format.blockFrames
        let output:
            (
                program: (left: [Float], right: [Float], continuation: AsyncStream<CapturedAudio>.Continuation)?,
                meters: (block: MeterBlock, continuation: AsyncStream<MeterBlock>.Continuation)?,
                monitor: (left: [Float], right: [Float], continuation: AsyncStream<CapturedAudio>.Continuation)?
            ) =
                state.withLock { state in
                    let metering = state.meterContinuation != nil
                    var readings: [InputID: MeterReading] = [:]
                    var left = [Float](repeating: 0, count: frames)
                    var right = [Float](repeating: 0, count: frames)
                    // The solo bus, summed only while a monitor is attached
                    // and something is soloed — otherwise the monitor feed
                    // is the program block and this costs nothing.
                    let soloing = state.monitorContinuation != nil && !state.soloed.isEmpty
                    var soloLeft = [Float](repeating: 0, count: soloing ? frames : 0)
                    var soloRight = [Float](repeating: 0, count: soloing ? frames : 0)
                    for id in Array(state.channels.keys) {
                        // A channel with nothing queued this tick meters at the
                        // floor — a consumer sees the floor, never a gap.
                        if metering { readings[id] = .floor }
                        guard var channel = state.channels[id], !channel.queue.isEmpty else { continue }
                        let available = channel.queue[0].count
                        let take = min(frames, available)
                        guard take > 0 else { continue }
                        // Consume the tick's samples out of the queue into a
                        // working block the strip's effect chain processes in
                        // place — post-intake, pre-fader, so the chain shapes
                        // what the meter reads and what the fader rides.
                        var block = channel.queue.map { Array($0.prefix(take)) }
                        for c in channel.queue.indices {
                            channel.queue[c].removeFirst(take)
                        }
                        for index in channel.effects.indices {
                            channel.effects[index].process(&block, sampleRate: format.sampleRate)
                        }
                        // An effect must preserve the block's shape; clamping
                        // to what actually came out keeps a misbehaving
                        // third-party effect from ever crashing the mix
                        // (the never-crash rule).
                        let use = min(take, block.map(\.count).min() ?? 0)
                        if metering, use > 0 {
                            readings[id] = Self.meterReading(over: block, frames: use)
                        }
                        // Solo listens pre-fader: the chain's output, placed
                        // by the strip's pan, ahead of its level, mute, and
                        // program presence — so a strip with its fader down
                        // or off program can be checked before it goes up.
                        if soloing, use > 0, state.soloed.contains(id) {
                            let pan = Self.panGains(channel.pan)
                            let sourceLeft = block[0]
                            let sourceRight = block.count == 1 ? block[0] : block[1]
                            for i in 0..<use {
                                soloLeft[i] += sourceLeft[i] * pan.left
                                soloRight[i] += sourceRight[i] * pan.right
                            }
                        }
                        let gain = channel.isMuted ? 0 : Float(max(0, channel.level))
                        // Program presence (audio follows video), post-fader:
                        // nil while the strip is at rest present — the
                        // default — so a strip that never left program mixes
                        // byte-identically to one with no presence at all.
                        let presence = state.presence[id].flatMap { ramp -> (first: Float, slope: Float)? in
                            guard !ramp.isRestingPresent else { return nil }
                            let first = Float(ramp.gain)
                            return (first, Float(ramp.endGain - ramp.gain) / Float(frames))
                        }
                        let isAbsent = presence.map { $0.first == 0 && $0.slope == 0 } ?? false
                        if gain > 0, use > 0, !isAbsent {
                            let pan = Self.panGains(channel.pan)
                            let leftGain = gain * pan.left
                            let rightGain = gain * pan.right
                            // Mono spreads into both program channels through
                            // the pan gains — a constant-power panner. Stereo
                            // (and wider) maps its first two channels through
                            // them — a balance: each channel is scaled, never
                            // folded into the other; the rest are dropped at
                            // the mix.
                            let sourceLeft = block[0]
                            let sourceRight = block.count == 1 ? block[0] : block[1]
                            if let presence {
                                // Interpolated per sample across the block,
                                // like the master fade, so a crossfade has no
                                // zipper.
                                for i in 0..<use {
                                    let ramp = presence.first + presence.slope * Float(i)
                                    left[i] += sourceLeft[i] * leftGain * ramp
                                    right[i] += sourceRight[i] * rightGain * ramp
                                }
                            } else {
                                for i in 0..<use {
                                    left[i] += sourceLeft[i] * leftGain
                                    right[i] += sourceRight[i] * rightGain
                                }
                            }
                        }
                        state.channels[id] = channel
                    }
                    // Every presence ramp advances once per block, whether or
                    // not its input is on the mixer this tick — time passes
                    // for a crossfade either way — and one at rest present is
                    // dropped, since that is the default.
                    for id in Array(state.presence.keys) {
                        state.presence[id]?.advance()
                        if state.presence[id]?.isRestingPresent == true {
                            state.presence[id] = nil
                        }
                    }
                    // The master fade, last: downstream of every strip's
                    // chain, level, pan, and mute, and — because it runs
                    // before both the program yield and the master reading
                    // below, which read these same arrays — upstream of the
                    // post-fader master meter by construction, so the meter
                    // shows silence with no metering change at all
                    // (ARCHITECTURE.md, "Fade to black"). The master mute
                    // rides the same pass, its gain multiplied in: an open
                    // ramp's gains are exactly 1, so either one alone scales
                    // the block exactly as it would by itself, and with both
                    // open the pass never runs and the mix is untouched.
                    if state.fade.isActive || state.mute.isActive {
                        Self.applyMasterFade(
                            &left, &right,
                            from: state.fade.gain * state.mute.gain,
                            to: state.fade.endGain * state.mute.endGain,
                            frames: frames)
                    }
                    state.fade.advance()
                    state.mute.advance()
                    let program = state.programContinuation.map { (left, right, $0) }
                    // The master reading is taken here, on the summed block —
                    // after every strip's chain, level, pan, and mute, which
                    // is what makes it post-fader. Any master stage added
                    // later sits upstream of this point by construction.
                    let meters = state.meterContinuation.map { continuation in
                        (
                            MeterBlock(
                                time: tickTime,
                                strips: readings,
                                master: Self.masterReading(left: left, right: right)
                            ),
                            continuation
                        )
                    }
                    // The monitor feed, after the master stage so that with
                    // nothing soloed it is exactly the program block — fade
                    // and master mute included — and otherwise the solo bus,
                    // which the master stage never touches.
                    let monitor = state.monitorContinuation.map { continuation in
                        soloing ? (soloLeft, soloRight, continuation) : (left, right, continuation)
                    }
                    return (program, meters, monitor)
                }
        if let meters = output.meters {
            meters.continuation.yield(meters.block)
        }
        if let monitor = output.monitor,
            let monitored = Self.capturedAudio(
                left: monitor.left, right: monitor.right, at: tickTime, sampleRate: format.sampleRate)
        {
            monitor.continuation.yield(monitored)
        }
        guard let block = output.program else { return }
        guard
            let mixed = Self.capturedAudio(
                left: block.left, right: block.right, at: tickTime, sampleRate: format.sampleRate)
        else { return }
        block.continuation.yield(mixed)
    }

    /// Applies the master fade across one block, interpolating the gain
    /// linearly from `start` to `end` sample by sample.
    ///
    /// Per **sample**, not per block, deliberately: a channel strip's level
    /// is a hand-ridden gesture where a per-block constant gain is right, but
    /// a scripted half-second ramp stepping once per block is a zipper — and
    /// the interpolation is one multiply-add on a block already being walked
    /// (ARCHITECTURE.md, "Fade to black").
    ///
    /// - Parameters:
    ///   - left: The summed left channel, faded in place.
    ///   - right: The summed right channel, faded in place.
    ///   - start: The master gain at the first sample.
    ///   - end: The master gain the block ends at.
    ///   - frames: The block's frame count (at least 1).
    static func applyMasterFade(
        _ left: inout [Float],
        _ right: inout [Float],
        from start: Double,
        to end: Double,
        frames: Int
    ) {
        guard frames > 0 else { return }
        let first = Float(start)
        let slope = Float(end - start) / Float(frames)
        for i in 0..<frames {
            let gain = first + slope * Float(i)
            left[i] *= gain
            right[i] *= gain
        }
    }

    /// Measures one strip's meter reading over the samples a tick consumed:
    /// the peak is the largest absolute sample across the strip's source
    /// channels, the RMS the hotter channel's root-mean-square — both over
    /// exactly the `frames` consumed samples, so an underrunning strip
    /// meters the signal it delivered, never the silence that pads the
    /// block. Pre-fader by construction: it measures the working block
    /// after intake normalization and the strip's effect chain, before the
    /// strip's level, pan, and mute have touched it.
    ///
    /// - Parameters:
    ///   - queue: The strip's consumed samples, channel-major.
    ///   - frames: The frame count the tick consumed (at least 1).
    /// - Returns: The strip's reading.
    static func meterReading(over queue: [[Float]], frames: Int) -> MeterReading {
        var peak: Float = 0
        var maxMeanSquare: Float = 0
        for channel in queue {
            var sumOfSquares: Float = 0
            for sample in channel.prefix(frames) {
                peak = max(peak, abs(sample))
                sumOfSquares += sample * sample
            }
            maxMeanSquare = max(maxMeanSquare, sumOfSquares / Float(frames))
        }
        return MeterReading(peak: peak, rms: maxMeanSquare.squareRoot())
    }

    /// Measures the master's reading over one tick's summed program block:
    /// each program channel's peak and RMS, kept **separate** rather than
    /// collapsed the way a strip's channels are — the master is where the
    /// operator judges the stereo image (ARCHITECTURE.md, "The monitor
    /// path"). Post-fader by construction: it measures the sum after every
    /// strip's effect chain, level, pan, and mute.
    ///
    /// - Parameters:
    ///   - left: The left program channel's samples.
    ///   - right: The right program channel's samples (same length).
    /// - Returns: The master's stereo reading.
    static func masterReading(left: [Float], right: [Float]) -> StereoMeterReading {
        StereoMeterReading(left: channelReading(over: left), right: channelReading(over: right))
    }

    /// Measures one program channel's peak and RMS over a whole block.
    /// A block of exact silence reads ``MeterReading/floor``.
    ///
    /// - Parameter samples: The channel's samples.
    /// - Returns: The channel's reading.
    private static func channelReading(over samples: [Float]) -> MeterReading {
        guard !samples.isEmpty else { return .floor }
        var peak: Float = 0
        var sumOfSquares: Float = 0
        for sample in samples {
            peak = max(peak, abs(sample))
            sumOfSquares += sample * sample
        }
        return MeterReading(peak: peak, rms: (sumOfSquares / Float(samples.count)).squareRoot())
    }

    /// The per-program-channel gains of a pan position: the equal-power
    /// (sine/cosine) law, normalized to unity at center (ARCHITECTURE.md,
    /// "Per-strip pan"). Center yields `(1, 1)` — a centered strip mixes
    /// exactly as it did before pan existed — and a hard-panned strip
    /// carries the law's +3 dB (√2) on its remaining channel, inside the
    /// float sum's headroom the same way a second unity strip is. Positions
    /// outside `-1`...`1` are clamped, the negative-level rule's sibling.
    ///
    /// - Parameter pan: The pan position, `-1` (hard left) to `1` (hard
    ///   right).
    /// - Returns: The left and right program-channel gains.
    static func panGains(_ pan: Double) -> (left: Float, right: Float) {
        // The symmetric sine form of the law: `sin(0)` is exactly zero where
        // `cos(π/2)` is not, so a hard-panned strip's silent channel is
        // exact silence, not a rounding residue.
        let clamped = min(1, max(-1, pan))
        let scale = 2.0.squareRoot()
        return (
            Float(scale * sin((1 - clamped) * .pi / 4)),
            Float(scale * sin((1 + clamped) * .pi / 4))
        )
    }

    /// Appends one intake's normalized samples to its channel's queue,
    /// dropping the oldest samples past the one-second cap. A chunk whose
    /// channel count differs from what is queued (a device format change)
    /// resets the queue to the new shape.
    private func enqueue(_ samples: [[Float]], for id: InputID) {
        state.withLock { state in
            guard var channel = state.channels[id] else { return }
            if channel.queue.count != samples.count {
                channel.queue = samples
            } else {
                for c in samples.indices {
                    channel.queue[c].append(contentsOf: samples[c])
                }
            }
            let overflow = (channel.queue.first?.count ?? 0) - queueCapacity
            if overflow > 0 {
                for c in channel.queue.indices {
                    channel.queue[c].removeFirst(overflow)
                }
            }
            state.channels[id] = channel
        }
    }

    /// Wraps one mixed stereo block as pipeline audio: a canonical (float32,
    /// deinterleaved) sample buffer whose PTS is the mix tick's master clock
    /// time. Returns nil when Core Media rejects the buffer — that block is
    /// skipped, never fatal.
    ///
    /// - Parameters:
    ///   - left: The left program channel's samples.
    ///   - right: The right program channel's samples (same length).
    ///   - time: The mix tick's time on the master clock.
    ///   - sampleRate: The mix sample rate.
    /// - Returns: The mixed block as ``CapturedAudio``, or nil.
    static func capturedAudio(
        left: [Float],
        right: [Float],
        at time: CMTime,
        sampleRate: Double
    ) -> CapturedAudio? {
        let frames = AVAudioFrameCount(left.count)
        guard
            frames > 0, left.count == right.count,
            let pcmFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
            let buffer = AVAudioPCMBuffer(pcmFormat: pcmFormat, frameCapacity: frames),
            let channelData = buffer.floatChannelData
        else { return nil }
        buffer.frameLength = frames
        left.withUnsafeBufferPointer { source in
            guard let base = source.baseAddress else { return }
            channelData[0].update(from: base, count: source.count)
        }
        right.withUnsafeBufferPointer { source in
            guard let base = source.baseAddress else { return }
            channelData[1].update(from: base, count: source.count)
        }

        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: CMTimeScale(sampleRate)),
            presentationTimeStamp: time,
            decodeTimeStamp: .invalid
        )
        var sampleBufferOut: CMSampleBuffer?
        guard
            CMSampleBufferCreate(
                allocator: kCFAllocatorDefault,
                dataBuffer: nil,
                dataReady: false,
                makeDataReadyCallback: nil,
                refcon: nil,
                formatDescription: buffer.format.formatDescription,
                sampleCount: CMItemCount(frames),
                sampleTimingEntryCount: 1,
                sampleTimingArray: &timing,
                sampleSizeEntryCount: 0,
                sampleSizeArray: nil,
                sampleBufferOut: &sampleBufferOut
            ) == noErr,
            let sampleBuffer = sampleBufferOut,
            CMSampleBufferSetDataBufferFromAudioBufferList(
                sampleBuffer,
                blockBufferAllocator: kCFAllocatorDefault,
                blockBufferMemoryAllocator: kCFAllocatorDefault,
                flags: 0,
                bufferList: buffer.audioBufferList
            ) == noErr
        else { return nil }
        return CapturedAudio(sampleBuffer: sampleBuffer)
    }
}
