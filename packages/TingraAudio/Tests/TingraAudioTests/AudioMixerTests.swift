//
//  AudioMixerTests.swift
//  TingraAudio
//
//  Created by Larry Aasen on 2026-07-12.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

@preconcurrency import AVFoundation
import CoreMedia
import Synchronization
import Testing
import TingraEventBus
import TingraPlugInKit

@testable import TingraAudio

/// A deterministic clock for tests, per CLOCK.md's substitution rule: the
/// tick stream yields exactly the scripted times, then finishes.
private struct SyntheticClock: EngineClock {
    /// The times the tick stream yields, in order.
    let tickTimes: [CMTime]

    /// Yields the scripted times regardless of the requested duration — the
    /// test decides the timeline.
    func tick(every duration: CMTime) -> AsyncStream<CMTime> {
        AsyncStream { continuation in
            for time in tickTimes {
                continuation.yield(time)
            }
            continuation.finish()
        }
    }

    var now: CMTime { tickTimes.first ?? .zero }
}

/// A trivial audio input that yields scripted PCM buffers then finishes,
/// standing in for a microphone under a synthetic clock — no hardware, no
/// TCC.
private final class FakeAudioInput: Input, Sendable {
    let id: InputID
    let name: String
    let kind: InputKind = .microphone

    /// The buffers `audio()` yields, in order.
    private let buffers: [CapturedAudio]

    init(id: String, buffers: [CapturedAudio]) {
        self.id = InputID(rawValue: id)
        self.name = id
        self.buffers = buffers
    }

    func start() async throws {}
    func stop() async {}

    func audio() -> AsyncStream<CapturedAudio> {
        let buffers = self.buffers
        return AsyncStream { continuation in
            for buffer in buffers {
                continuation.yield(buffer)
            }
            continuation.finish()
        }
    }
}

/// Builds one captured PCM buffer from channel-major float samples in the
/// platform's standard (float32, deinterleaved) format at the given rate.
private func makeAudio(channels: [[Float]], sampleRate: Double, time: CMTime = .zero) -> CapturedAudio? {
    guard
        let firstChannel = channels.first,
        let format = AVAudioFormat(
            standardFormatWithSampleRate: sampleRate, channels: AVAudioChannelCount(channels.count)),
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(firstChannel.count)),
        let channelData = buffer.floatChannelData
    else { return nil }
    buffer.frameLength = AVAudioFrameCount(firstChannel.count)
    for channel in channels.indices {
        channels[channel].withUnsafeBufferPointer { source in
            guard let base = source.baseAddress else { return }
            channelData[channel].update(from: base, count: source.count)
        }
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
            sampleCount: CMItemCount(buffer.frameLength),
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

/// Reads a mixed block's samples back out, channel-major, via the intake
/// normalizer's fast path (the block is already canonical at the mix rate).
private func samples(of audio: CapturedAudio, sampleRate: Double) -> [[Float]]? {
    var normalizer = ChannelNormalizer(sampleRate: sampleRate)
    return normalizer.normalize(audio)
}

/// Drains up to `limit` mixed blocks from the stream.
private func collect(_ stream: AsyncStream<CapturedAudio>, limit: Int) async -> [CapturedAudio] {
    var blocks: [CapturedAudio] = []
    for await block in stream {
        blocks.append(block)
        if blocks.count == limit { break }
    }
    return blocks
}

/// Drains up to `limit` meter blocks from the stream.
private func collectMeters(_ stream: AsyncStream<MeterBlock>, limit: Int) async -> [MeterBlock] {
    var blocks: [MeterBlock] = []
    for await block in stream {
        blocks.append(block)
        if blocks.count == limit { break }
    }
    return blocks
}

/// Waits long enough for the mixer's fill tasks to drain scripted inputs
/// into their channel queues (the pattern the compositor tests use).
private func letFillTasksDrain() async {
    try? await Task.sleep(nanoseconds: 20_000_000)
}

/// A deterministic test effect that scales every sample by a settable
/// factor, so chain placement is observable in the mix and the meter.
private struct ScalingEffect: AudioEffect {
    /// The factor each sample is multiplied by.
    var factor: Float

    /// Reads a new `factor` from the payload, keeping the current one when
    /// the key is absent or non-numeric.
    mutating func setParameters(_ parameters: [String: JSONValue]) {
        if let factor = parameters["factor"]?.doubleValue {
            self.factor = Float(factor)
        }
    }

    /// Multiplies every sample by the factor, in place.
    func process(_ channels: inout [[Float]], sampleRate: Double) {
        for c in channels.indices {
            for i in channels[c].indices {
                channels[c][i] *= factor
            }
        }
    }
}

/// A deterministic test effect that adds a constant offset to every sample —
/// paired with ``ScalingEffect``, the two make chain order observable.
private struct OffsetEffect: AudioEffect {
    /// The offset added to each sample.
    var offset: Float

    /// Ignores every payload.
    func setParameters(_ parameters: [String: JSONValue]) {}

    /// Adds the offset to every sample, in place.
    func process(_ channels: inout [[Float]], sampleRate: Double) {
        for c in channels.indices {
            for i in channels[c].indices {
                channels[c][i] += offset
            }
        }
    }
}

/// A contract-breaking test effect that shrinks the block — what a
/// misbehaving third-party effect could do; the mix must clamp, never
/// crash (the never-crash rule).
private struct TruncatingEffect: AudioEffect {
    /// Ignores every payload.
    func setParameters(_ parameters: [String: JSONValue]) {}

    /// Halves every channel's sample count, breaking the shape contract.
    func process(_ channels: inout [[Float]], sampleRate: Double) {
        for c in channels.indices {
            channels[c].removeLast(channels[c].count / 2)
        }
    }
}

/// An ``AudioMonitor`` double recording what it was handed: the seam stands
/// in for the real `AVAudioEngine` path so the tee can be tested with no
/// audio hardware — exactly what the seam exists for.
private actor RecordingMonitor: AudioMonitor {
    /// Every block handed to ``play(_:)``, in order.
    private(set) var played: [CapturedAudio] = []

    /// The last level set.
    private(set) var level: Double = 1

    func availableDevices() async -> [AudioMonitorDevice] { [] }

    func deviceUpdates() async -> AsyncStream<[AudioMonitorDevice]> {
        AsyncStream { $0.finish() }
    }

    func start(device: AudioMonitorDevice, format: MixFormat) async throws {}

    func stop() async {}

    func play(_ audio: CapturedAudio) async { played.append(audio) }

    func setLevel(_ level: Double) async { self.level = level }
}

@Suite("AudioMixer")
struct AudioMixerTests {
    /// The mix format the tests run at: the production rate with the
    /// production block size.
    private let format = MixFormat()

    /// Contiguous tick times at the mix block cadence.
    private func ticks(_ count: Int) -> [CMTime] {
        (0..<count).map {
            CMTime(
                value: CMTimeValue($0 * format.blockFrames),
                timescale: CMTimeScale(format.sampleRate)
            )
        }
    }

    /// A mixer over a synthetic clock scripted with the given ticks.
    private func makeMixer(tickTimes: [CMTime], format: MixFormat? = nil) -> AudioMixer {
        AudioMixer(
            clock: SyntheticClock(tickTimes: tickTimes),
            format: format ?? self.format,
            eventBus: EventBus()
        )
    }

    @Test("one mixed block per tick, stamped with the tick's time — silence before any strip delivers")
    func silenceBlocksFromFirstTick() async throws {
        let tickTimes = ticks(2)
        let mixer = makeMixer(tickTimes: tickTimes)

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let blocks = await collect(program, limit: 2)

        #expect(blocks.map(\.presentationTime) == tickTimes)
        for block in blocks {
            let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
            #expect(channels.count == 2)
            #expect(channels.allSatisfy { $0.count == format.blockFrames })
            #expect(channels.allSatisfy { $0.allSatisfy { $0 == 0 } })
        }
    }

    @Test("a mono strip's samples reach both program channels, scaled by its level")
    func monoStripScaledByLevel() async throws {
        let source = [Float](repeating: 0.5, count: format.blockFrames)
        let audio = try #require(makeAudio(channels: [source], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]), level: 0.5)])
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(abs((channels[0].first ?? 0) - 0.25) < 0.0001)
        #expect(channels[0] == channels[1])
    }

    @Test("a stereo strip maps its left and right channels through the mix")
    func stereoStripMapsLeftAndRight() async throws {
        let left = [Float](repeating: 0.2, count: format.blockFrames)
        let right = [Float](repeating: 0.4, count: format.blockFrames)
        let audio = try #require(makeAudio(channels: [left, right], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "stereo", buffers: [audio]))])
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(abs((channels[0].first ?? 0) - 0.2) < 0.0001)
        #expect(abs((channels[1].first ?? 0) - 0.4) < 0.0001)
    }

    @Test("two strips sum into the program mix")
    func twoStripsSum() async throws {
        let first = try #require(
            makeAudio(channels: [[Float](repeating: 0.25, count: format.blockFrames)], sampleRate: format.sampleRate))
        let second = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([
            ChannelStrip(input: FakeAudioInput(id: "a", buffers: [first])),
            ChannelStrip(input: FakeAudioInput(id: "b", buffers: [second])),
        ])
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(abs((channels[0].first ?? 0) - 0.75) < 0.0001)
    }

    @Test("a muted strip contributes silence regardless of its level")
    func mutedStripContributesSilence() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([
            ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]), level: 1, isMuted: true)
        ])
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(channels.allSatisfy { $0.allSatisfy { $0 == 0 } })
    }

    @Test("setLevel and setMuted apply to the strips of the mix")
    func settersApplyToStrips() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input, level: 1, isMuted: true)])
        mixer.setMuted(false, forInput: input.id)
        mixer.setLevel(0.5, forInput: input.id)
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(abs((channels[0].first ?? 0) - 0.25) < 0.0001)
    }

    @Test("a negative level is treated as silent, never inverted")
    func negativeLevelIsSilent() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]), level: -1)])
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(channels.allSatisfy { $0.allSatisfy { $0 == 0 } })
    }

    @Test("a mono strip panned hard left reaches only the left program channel, at the law's √2 gain")
    func monoStripPannedHardLeft() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]), pan: -1)])
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(abs((channels[0].first ?? 0) - 0.5 * Float(2.0.squareRoot())) < 0.0001)
        #expect(channels[1].allSatisfy { $0 == 0 })
    }

    @Test("a mono strip panned hard right reaches only the right program channel, scaled by its level")
    func monoStripPannedHardRight() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([
            ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]), level: 0.5, pan: 1)
        ])
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(channels[0].allSatisfy { $0 == 0 })
        #expect(abs((channels[1].first ?? 0) - 0.25 * Float(2.0.squareRoot())) < 0.0001)
    }

    @Test("a centered pan mixes exactly as the pre-pan spread — unity into both program channels")
    func centeredPanPreservesTheSpread() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]), pan: 0)])
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(channels[0].first == 0.5)
        #expect(channels[0] == channels[1])
    }

    @Test("a stereo strip's pan is a balance: hard right keeps only the source's right channel, never folds the left")
    func stereoStripPannedHardRightIsABalance() async throws {
        let left = [Float](repeating: 0.2, count: format.blockFrames)
        let right = [Float](repeating: 0.4, count: format.blockFrames)
        let audio = try #require(makeAudio(channels: [left, right], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "stereo", buffers: [audio]), pan: 1)])
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(channels[0].allSatisfy { $0 == 0 })
        #expect(abs((channels[1].first ?? 0) - 0.4 * Float(2.0.squareRoot())) < 0.0001)
    }

    @Test("setPan applies to the strips of the mix")
    func setPanAppliesToStrips() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input)])
        mixer.setPan(-1, forInput: input.id)
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(abs((channels[0].first ?? 0) - 0.5 * Float(2.0.squareRoot())) < 0.0001)
        #expect(channels[1].allSatisfy { $0 == 0 })
    }

    @Test("a pan beyond the range is clamped to hard, never over-rotated")
    func panBeyondRangeIsClamped() {
        let hardLeft = AudioMixer.panGains(-5)
        let hardRight = AudioMixer.panGains(5)
        #expect(abs(hardLeft.left - Float(2.0.squareRoot())) < 0.0001)
        #expect(hardLeft.right == 0)
        #expect(hardRight.left == 0)
        #expect(abs(hardRight.right - Float(2.0.squareRoot())) < 0.0001)
    }

    @Test("a strip at another sample rate is converted to the mix rate at intake")
    func sampleRateConversionAtIntake() async throws {
        // Two blocks' worth of a constant signal at half the mix rate: the
        // second block sits past the resampler's startup transient.
        let source = [Float](repeating: 0.5, count: format.blockFrames * 2)
        let audio = try #require(makeAudio(channels: [source], sampleRate: format.sampleRate / 2))
        let mixer = makeMixer(tickTimes: ticks(2))
        mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]))])
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let blocks = await collect(program, limit: 2)

        let second = try #require(blocks.last)
        let channels = try #require(samples(of: second, sampleRate: format.sampleRate))
        let middle = channels[0][format.blockFrames / 2]
        #expect(abs(middle - 0.5) < 0.05)
    }

    @Test("a channel's queue is capped: the oldest samples drop, the newest mix")
    func queueCapDropsOldestSamples() async throws {
        // A tiny mix format so the one-second cap is observable: capacity
        // 1000 samples, blocks of 100.
        let tiny = MixFormat(sampleRate: 1000, blockFrames: 100)
        let source = (0..<1200).map { Float($0) / 2400 }
        let audio = try #require(makeAudio(channels: [source], sampleRate: tiny.sampleRate))
        let tickTimes = [CMTime(value: 0, timescale: CMTimeScale(tiny.sampleRate))]
        let mixer = makeMixer(tickTimes: tickTimes, format: tiny)
        mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]))])
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        // 1200 queued into a 1000 cap: samples 0..<200 dropped, so the first
        // block starts at source sample 200.
        let channels = try #require(samples(of: block, sampleRate: tiny.sampleRate))
        #expect(abs(channels[0][0] - source[200]) < 0.0001)
        #expect(abs(channels[0][99] - source[299]) < 0.0001)
    }

    @Test("a removed strip no longer reaches the mix")
    func removedStripLeavesTheMix() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]))])
        await letFillTasksDrain()
        mixer.setChannelStrips([])

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(channels.allSatisfy { $0.allSatisfy { $0 == 0 } })
    }

    @Test("stop finishes the program-audio stream")
    func stopFinishesProgramStream() async {
        let mixer = makeMixer(tickTimes: ticks(1))
        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        _ = await collect(program, limit: 1)

        mixer.stop()
        // The finished stream ends this loop; reaching the expectation is
        // the assertion.
        for await _ in program {}
        #expect(Bool(true))
    }

    @Test("the mixed block factory returns nil for empty or mismatched channels")
    func blockFactoryRejectsBadInput() {
        #expect(AudioMixer.capturedAudio(left: [], right: [], at: .zero, sampleRate: 48_000) == nil)
        #expect(AudioMixer.capturedAudio(left: [0, 0], right: [0], at: .zero, sampleRate: 48_000) == nil)
    }

    @Test("a constant signal meters to its known peak and RMS")
    func constantSignalMetersKnownReading() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input)])
        await letFillTasksDrain()

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collectMeters(meters, limit: 1).first)

        let reading = try #require(block.strips[input.id])
        #expect(abs(reading.peak - 0.5) < 0.0001)
        #expect(abs(reading.rms - 0.5) < 0.0001)
    }

    @Test("peak and RMS are measured distinctly — a half-silent block's RMS sits below its peak")
    func peakAndRMSMeasuredDistinctly() async throws {
        // Half the block at 0.8, half at silence: peak 0.8, RMS 0.8/√2.
        let half = format.blockFrames / 2
        let source = [Float](repeating: 0.8, count: half) + [Float](repeating: 0, count: format.blockFrames - half)
        let audio = try #require(makeAudio(channels: [source], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input)])
        await letFillTasksDrain()

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collectMeters(meters, limit: 1).first)

        let reading = try #require(block.strips[input.id])
        #expect(abs(reading.peak - 0.8) < 0.0001)
        #expect(abs(reading.rms - 0.8 / Float(2.0.squareRoot())) < 0.0001)
    }

    @Test("metering is pre-fader: a muted strip at zero level still meters its delivered signal")
    func mutedStripStillMetersItsSignal() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input, level: 0, isMuted: true)])
        await letFillTasksDrain()

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let meterBlock = try #require(await collectMeters(meters, limit: 1).first)
        let mixedBlock = try #require(await collect(program, limit: 1).first)

        // The meter reads the intake; the program mix stays silent.
        let reading = try #require(meterBlock.strips[input.id])
        #expect(abs(reading.peak - 0.5) < 0.0001)
        let channels = try #require(samples(of: mixedBlock, sampleRate: format.sampleRate))
        #expect(channels.allSatisfy { $0.allSatisfy { $0 == 0 } })
    }

    @Test("a stereo strip meters its hotter channel")
    func stereoStripMetersHotterChannel() async throws {
        let left = [Float](repeating: 0.2, count: format.blockFrames)
        let right = [Float](repeating: 0.4, count: format.blockFrames)
        let audio = try #require(makeAudio(channels: [left, right], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "stereo", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input)])
        await letFillTasksDrain()

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collectMeters(meters, limit: 1).first)

        let reading = try #require(block.strips[input.id])
        #expect(abs(reading.peak - 0.4) < 0.0001)
        #expect(abs(reading.rms - 0.4) < 0.0001)
    }

    @Test("a strip with nothing queued meters at the floor — one block per tick, stamped with the tick's time")
    func silentStripMetersAtTheFloor() async throws {
        let tickTimes = ticks(2)
        let input = FakeAudioInput(id: "mic", buffers: [])
        let mixer = makeMixer(tickTimes: tickTimes)
        mixer.setChannelStrips([ChannelStrip(input: input)])
        await letFillTasksDrain()

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        let blocks = await collectMeters(meters, limit: 2)

        #expect(blocks.map(\.time) == tickTimes)
        for block in blocks {
            #expect(block.strips[input.id] == .floor)
        }
    }

    @Test("stop finishes the meter stream")
    func stopFinishesMeterStream() async {
        let mixer = makeMixer(tickTimes: ticks(1))
        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        _ = await collectMeters(meters, limit: 1)

        mixer.stop()
        // The finished stream ends this loop; reaching the expectation is
        // the assertion.
        for await _ in meters {}
        #expect(Bool(true))
    }

    @Test("a strip's effect chain processes its samples before the fader scales them")
    func effectChainProcessesBeforeFader() async throws {
        let source = [Float](repeating: 0.25, count: format.blockFrames)
        let audio = try #require(makeAudio(channels: [source], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input, level: 0.5)])
        mixer.setEffects([ScalingEffect(factor: 2)], forInput: input.id)
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        // (0.25 through the chain's ×2) × the 0.5 fader = 0.25.
        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(abs((channels[0].first ?? 0) - 0.25) < 0.0001)
        #expect(channels[0] == channels[1])
    }

    @Test("effects apply in signal order — the chain is its array")
    func effectChainAppliesInSignalOrder() async throws {
        let source = [Float](repeating: 0.5, count: format.blockFrames)
        let audio = try #require(makeAudio(channels: [source], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input)])
        // Offset then scale: (0.5 + 0.25) × 2 = 1.5 — scale-then-offset
        // would land at 1.25, so the order is observable.
        mixer.setEffects([OffsetEffect(offset: 0.25), ScalingEffect(factor: 2)], forInput: input.id)
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(abs((channels[0].first ?? 0) - 1.5) < 0.0001)
    }

    @Test("setEffectParameters retunes a chain slot in place")
    func setEffectParametersRetunesSlot() async throws {
        let source = [Float](repeating: 0.25, count: format.blockFrames)
        let audio = try #require(makeAudio(channels: [source], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input)])
        mixer.setEffects([ScalingEffect(factor: 2)], forInput: input.id)
        mixer.setEffectParameters(["factor": .double(3)], forEffectAt: 0, forInput: input.id)
        // An out-of-range slot and an unknown strip are stale gestures,
        // ignored without effect.
        mixer.setEffectParameters(["factor": .double(100)], forEffectAt: 5, forInput: input.id)
        mixer.setEffectParameters(["factor": .double(100)], forEffectAt: 0, forInput: InputID(rawValue: "gone"))
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(abs((channels[0].first ?? 0) - 0.75) < 0.0001)
    }

    @Test("metering reads the chain's output — pre-fader, post-chain")
    func meteringReadsChainOutput() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.25, count: format.blockFrames)], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input, level: 0, isMuted: true)])
        mixer.setEffects([ScalingEffect(factor: 2)], forInput: input.id)
        await letFillTasksDrain()

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collectMeters(meters, limit: 1).first)

        // The meter sees the chain's ×2 even though the strip is muted at
        // zero level — the insert-metering point.
        let reading = try #require(block.strips[input.id])
        #expect(abs(reading.peak - 0.5) < 0.0001)
    }

    @Test("setChannelStrips keeps an existing strip's chain across a control update")
    func settingStripsKeepsExistingChain() async throws {
        let source = [Float](repeating: 0.25, count: format.blockFrames)
        let audio = try #require(makeAudio(channels: [source], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input)])
        mixer.setEffects([ScalingEffect(factor: 2)], forInput: input.id)
        // A reconfigure pass re-sends the strip list; the chain must ride
        // through untouched.
        mixer.setChannelStrips([ChannelStrip(input: input, level: 0.5)])
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(abs((channels[0].first ?? 0) - 0.25) < 0.0001)
    }

    @Test("an effect that shrinks the block is clamped, and the mix still emits")
    func shrinkingEffectIsClamped() async throws {
        let source = [Float](repeating: 0.5, count: format.blockFrames)
        let audio = try #require(makeAudio(channels: [source], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input)])
        mixer.setEffects([TruncatingEffect()], forInput: input.id)
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        // The surviving half mixes; the missing half is silence — never a
        // crash, never a stalled block.
        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        let half = format.blockFrames / 2
        #expect(abs((channels[0].first ?? 0) - 0.5) < 0.0001)
        #expect(channels[0].suffix(half).allSatisfy { $0 == 0 })
    }

    @Test("a strip with no chain mixes exactly as before the chain existed")
    func stripWithoutChainIsUntouched() async throws {
        let source = [Float](repeating: 0.5, count: format.blockFrames)
        let audio = try #require(makeAudio(channels: [source], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input)])
        mixer.setEffects([], forInput: input.id)
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(abs((channels[0].first ?? 0) - 0.5) < 0.0001)
        #expect(channels[0] == channels[1])
    }

    // MARK: The master meter

    @Test("the master meters the summed program block — a constant mix reads its known peak and RMS")
    func masterMetersSummedBlock() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]))])
        await letFillTasksDrain()

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collectMeters(meters, limit: 1).first)

        for reading in [block.master.left, block.master.right] {
            #expect(abs(reading.peak - 0.5) < 0.0001)
            #expect(abs(reading.rms - 0.5) < 0.0001)
        }
    }

    @Test("master metering is post-fader where strip metering is pre-fader — the fader moves one and not the other")
    func masterIsPostFaderWhereStripIsPreFader() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        // Half the fader: the strip meter must not notice, the master must.
        mixer.setChannelStrips([ChannelStrip(input: input, level: 0.5)])
        await letFillTasksDrain()

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collectMeters(meters, limit: 1).first)

        let strip = try #require(block.strips[input.id])
        #expect(abs(strip.peak - 0.5) < 0.0001)
        #expect(abs(block.master.left.peak - 0.25) < 0.0001)
    }

    @Test("a muted strip reads on its own meter but leaves the master at the floor")
    func mutedStripLeavesMasterAtFloor() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input, isMuted: true)])
        await letFillTasksDrain()

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collectMeters(meters, limit: 1).first)

        let strip = try #require(block.strips[input.id])
        #expect(abs(strip.peak - 0.5) < 0.0001)
        #expect(block.master == .floor)
    }

    @Test("the master reading is stereo: a hard-panned strip leaves the far channel at the floor")
    func masterReadingIsStereo() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]), pan: -1)])
        await letFillTasksDrain()

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collectMeters(meters, limit: 1).first)

        // Hard left at the equal-power law's √2 gain; the right side is the
        // dead channel the master meter exists to reveal.
        #expect(abs(block.master.left.peak - Float(0.5 * 2.0.squareRoot())) < 0.0001)
        #expect(block.master.right == .floor)
    }

    @Test("a silent mix meters the master at the floor, one block per tick stamped with the tick's time")
    func silentMixMastersAtFloor() async throws {
        let tickTimes = ticks(2)
        let mixer = makeMixer(tickTimes: tickTimes)

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        let blocks = await collectMeters(meters, limit: 2)

        #expect(blocks.map(\.time) == tickTimes)
        #expect(blocks.allSatisfy { $0.master == .floor })
    }

    // MARK: The monitor as a leaf on the tee

    @Test("a monitor on the tee hears exactly the blocks the program stream carried, in order")
    func monitorHearsTheProgramBlocks() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(2))
        mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]))])
        await letFillTasksDrain()

        let monitor = RecordingMonitor()
        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        // The app's tee: one drain, the monitor a leaf on it.
        var streamed: [CapturedAudio] = []
        for await block in program {
            streamed.append(block)
            await monitor.play(block)
            if streamed.count == 2 { break }
        }

        let heard = await monitor.played
        #expect(heard.count == streamed.count)
        for (played, sent) in zip(heard, streamed) {
            #expect(played.presentationTime == sent.presentationTime)
            let playedSamples = try #require(samples(of: played, sampleRate: format.sampleRate))
            let sentSamples = try #require(samples(of: sent, sampleRate: format.sampleRate))
            #expect(playedSamples == sentSamples)
        }
    }

    @Test("monitoring cannot alter the program mix: the same mix at any monitor level, and with no monitor")
    func monitoringNeverAltersTheMix() async throws {
        /// One run of the mix, optionally teed into a monitor at a level.
        func mixedSamples(monitorLevel: Double?) async throws -> [[Float]] {
            let audio = try #require(
                makeAudio(
                    channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
            let mixer = makeMixer(tickTimes: ticks(1))
            mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]), pan: 0.25)])
            await letFillTasksDrain()

            let monitor: RecordingMonitor? = monitorLevel == nil ? nil : RecordingMonitor()
            if let monitor, let monitorLevel {
                await monitor.setLevel(monitorLevel)
            }
            let program = mixer.programAudio(bufferingPolicy: .unbounded)
            mixer.start()
            let block = try #require(await collect(program, limit: 1).first)
            await monitor?.play(block)
            return try #require(samples(of: block, sampleRate: format.sampleRate))
        }

        let unmonitored = try await mixedSamples(monitorLevel: nil)
        for level in [0.0, 0.5, 1.0] {
            #expect(try await mixedSamples(monitorLevel: level) == unmonitored)
        }
    }

    // MARK: Solo and the monitor feed

    /// A mixer over two mono strips, a quiet one and a loud one, with the
    /// loud one's fader down and muted, so anything heard of it is solo.
    private func makeSoloMixer(ticks tickCount: Int = 1) throws -> AudioMixer {
        let quiet = try #require(
            makeAudio(channels: [[Float](repeating: 0.25, count: format.blockFrames)], sampleRate: format.sampleRate))
        let loud = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(tickCount))
        mixer.setChannelStrips([
            ChannelStrip(input: FakeAudioInput(id: "quiet", buffers: [quiet])),
            ChannelStrip(input: FakeAudioInput(id: "loud", buffers: [loud]), level: 0, isMuted: true),
        ])
        return mixer
    }

    @Test("with nothing soloed the monitor feed is the program block, sample for sample")
    func monitorFeedIsTheProgramWithoutSolo() async throws {
        let mixer = try makeSoloMixer()
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        let monitor = mixer.monitorAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let programBlock = try #require(await collect(program, limit: 1).first)
        let monitorBlock = try #require(await collect(monitor, limit: 1).first)

        #expect(monitorBlock.presentationTime == programBlock.presentationTime)
        let monitorSamples = try #require(samples(of: monitorBlock, sampleRate: format.sampleRate))
        let programSamples = try #require(samples(of: programBlock, sampleRate: format.sampleRate))
        #expect(monitorSamples == programSamples)
    }

    @Test("a soloed strip reaches the monitor pre-fader, while the program keeps its own mix")
    func soloIsAPreFaderListen() async throws {
        let mixer = try makeSoloMixer()
        mixer.setSoloed(true, forInput: InputID(rawValue: "loud"))
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        let monitor = mixer.monitorAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let programBlock = try #require(await collect(program, limit: 1).first)
        let programSamples = try #require(samples(of: programBlock, sampleRate: format.sampleRate))
        let monitorBlock = try #require(await collect(monitor, limit: 1).first)
        let monitorSamples = try #require(samples(of: monitorBlock, sampleRate: format.sampleRate))

        // The loud strip is muted at zero level, yet solo hears it at its
        // delivered 0.5; the quiet strip is not soloed, so it is not heard.
        #expect(abs((monitorSamples[0].first ?? 0) - 0.5) < 0.0001)
        #expect(monitorSamples[0] == monitorSamples[1])
        // The program still carries only the quiet strip.
        #expect(abs((programSamples[0].first ?? 0) - 0.25) < 0.0001)
    }

    @Test("several soloed strips sum on the monitor")
    func soloedStripsSum() async throws {
        let mixer = try makeSoloMixer()
        mixer.setSoloed(true, forInput: InputID(rawValue: "loud"))
        mixer.setSoloed(true, forInput: InputID(rawValue: "quiet"))
        await letFillTasksDrain()

        let monitor = mixer.monitorAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let monitorBlock = try #require(await collect(monitor, limit: 1).first)
        let monitorSamples = try #require(samples(of: monitorBlock, sampleRate: format.sampleRate))

        #expect(abs((monitorSamples[0].first ?? 0) - 0.75) < 0.0001)
        #expect(mixer.soloedInputs == [InputID(rawValue: "loud"), InputID(rawValue: "quiet")])
    }

    @Test("solo follows the strip's pan, and the master mute does not silence it")
    func soloKeepsPanAndIgnoresTheMaster() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]), pan: -1)])
        mixer.setSoloed(true, forInput: InputID(rawValue: "mic"))
        mixer.setMasterMuted(true)
        await letFillTasksDrain()

        let monitor = mixer.monitorAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let monitorBlock = try #require(await collect(monitor, limit: 1).first)
        let monitorSamples = try #require(samples(of: monitorBlock, sampleRate: format.sampleRate))

        #expect((monitorSamples[0].first ?? 0) > 0.5)
        #expect(monitorSamples[1].allSatisfy { $0 == 0 })
    }

    @Test("unsoloing the last strip returns the monitor to the program, and stop clears every solo")
    func unsoloAndStopRestoreTheProgram() async throws {
        let mixer = try makeSoloMixer()
        mixer.setSoloed(true, forInput: InputID(rawValue: "loud"))
        mixer.setSoloed(false, forInput: InputID(rawValue: "loud"))
        #expect(mixer.soloedInputs.isEmpty)
        await letFillTasksDrain()

        let monitor = mixer.monitorAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let monitorBlock = try #require(await collect(monitor, limit: 1).first)
        let monitorSamples = try #require(samples(of: monitorBlock, sampleRate: format.sampleRate))
        #expect(abs((monitorSamples[0].first ?? 0) - 0.25) < 0.0001)

        mixer.setSoloed(true, forInput: InputID(rawValue: "quiet"))
        mixer.stop()
        #expect(mixer.soloedInputs.isEmpty)
    }

    @Test("stop finishes the monitor stream")
    func stopFinishesTheMonitorStream() async {
        let mixer = makeMixer(tickTimes: [])
        let monitor = mixer.monitorAudio(bufferingPolicy: .unbounded)
        mixer.stop()
        var count = 0
        for await _ in monitor {
            count += 1
        }
        #expect(count == 0)
    }

    @Test("two strips sum on the master — the master reads the mix, not the loudest strip")
    func masterReadsTheSum() async throws {
        let quiet = try #require(
            makeAudio(channels: [[Float](repeating: 0.25, count: format.blockFrames)], sampleRate: format.sampleRate))
        let loud = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let quietInput = FakeAudioInput(id: "quiet", buffers: [quiet])
        let loudInput = FakeAudioInput(id: "loud", buffers: [loud])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: quietInput), ChannelStrip(input: loudInput)])
        await letFillTasksDrain()

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collectMeters(meters, limit: 1).first)

        #expect(abs(block.master.left.peak - 0.75) < 0.0001)
        #expect(try #require(block.strips[loudInput.id]).peak < block.master.left.peak)
    }

    // MARK: The master fade (fade to black)

    /// A one-strip mixer over a constant 0.5 tone, the fixture every master
    /// fade test rides.
    private func makeTonedMixer(ticks tickCount: Int) throws -> AudioMixer {
        let audio = try #require(
            makeAudio(
                channels: [[Float](repeating: 0.5, count: format.blockFrames * tickCount)],
                sampleRate: format.sampleRate))
        let mixer = makeMixer(tickTimes: ticks(tickCount))
        mixer.setChannelStrips([ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [audio]))])
        return mixer
    }

    @Test("an open master leaves the mix byte-identical — the fade stage never runs")
    func anOpenMasterLeavesTheMixUntouched() async throws {
        /// One run of the mix, optionally with the master explicitly opened.
        func mixedSamples(openingTheMaster: Bool) async throws -> [[Float]] {
            let mixer = try makeTonedMixer(ticks: 1)
            await letFillTasksDrain()
            if openingTheMaster { mixer.setMasterFade(false) }
            let program = mixer.programAudio(bufferingPolicy: .unbounded)
            mixer.start()
            let block = try #require(await collect(program, limit: 1).first)
            return try #require(samples(of: block, sampleRate: format.sampleRate))
        }

        // The pan record's proof form: an untouched master is not merely
        // "close enough", it is the same samples.
        #expect(try await mixedSamples(openingTheMaster: true) == (try await mixedSamples(openingTheMaster: false)))
        #expect(try makeTonedMixer(ticks: 1).isMasterFaded == false)
    }

    @Test("fading the master down ramps toward silence over the requested blocks")
    func fadingTheMasterRampsTowardSilence() async throws {
        let mixer = try makeTonedMixer(ticks: 5)
        await letFillTasksDrain()
        // A four-block ramp: blocks 0...3 descend, and the block after it —
        // where the ramp's endpoint falls — is fully silent.
        let duration = 4 * Double(format.blockFrames) / format.sampleRate
        mixer.setMasterFade(true, duration: duration)

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let blocks = await collect(program, limit: 5)

        let peaks = try blocks.map { block -> Float in
            let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
            return try #require(channels.first).map(abs).max() ?? 0
        }
        #expect(peaks.count == 5)
        #expect(zip(peaks, peaks.dropFirst()).allSatisfy { $0 > $1 })
        #expect(peaks[4] == 0)
        #expect(mixer.isMasterFaded)
    }

    @Test("the ramp interpolates within the block — the first sample is louder than the last")
    func theRampInterpolatesWithinTheBlock() async throws {
        let mixer = try makeTonedMixer(ticks: 1)
        await letFillTasksDrain()
        let duration = 4 * Double(format.blockFrames) / format.sampleRate
        mixer.setMasterFade(true, duration: duration)

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        // A per-block constant gain would leave the block flat; per-sample
        // interpolation is what keeps a scripted ramp free of a zipper.
        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        let channel = try #require(channels.first)
        let first = try #require(channel.first)
        let last = try #require(channel.last)
        #expect(first > last)
        // It descends the whole way, never in steps.
        #expect(zip(channel, channel.dropFirst()).allSatisfy { $0 >= $1 })
    }

    @Test("a faded master meters silence while every strip meter keeps reading its input")
    func aFadedMasterMetersSilenceWhileStripsKeepReading() async throws {
        let audio = try #require(
            makeAudio(
                channels: [[Float](repeating: 0.5, count: format.blockFrames * 2)], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(2))
        mixer.setChannelStrips([ChannelStrip(input: input)])
        await letFillTasksDrain()
        // The shortest ramp still spans one block, so the second block is
        // the first one fully down.
        mixer.setMasterFade(true, duration: 0)

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        let blocks = await collectMeters(meters, limit: 2)
        let block = try #require(blocks.last)

        // The asymmetry the master stage exists to produce: the operator can
        // see their microphone is live *and* see that nobody can hear it.
        #expect(abs(try #require(block.strips[input.id]).peak - 0.5) < 0.0001)
        #expect(block.master == .floor)
    }

    @Test("the master fade latches — the mix stays silent block after block")
    func theMasterFadeLatches() async throws {
        let mixer = try makeTonedMixer(ticks: 3)
        await letFillTasksDrain()
        mixer.setMasterFade(true, duration: 0)

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let blocks = await collect(program, limit: 3)

        // The first block is the (shortest possible) ramp; every block after
        // it stays silent without being asked again — the latch.
        #expect(blocks.count == 3)
        for block in blocks.dropFirst() {
            let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
            #expect(try #require(channels.first).allSatisfy { $0 == 0 })
        }
    }

    @Test("bringing the master back up restores exactly the mix that was there")
    func bringingTheMasterBackUpRestoresTheMix() async throws {
        let mixer = try makeTonedMixer(ticks: 1)
        await letFillTasksDrain()
        mixer.setMasterFade(true, duration: 0)
        mixer.setMasterFade(false, duration: 0)

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collect(program, limit: 1).first)

        let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
        #expect(try #require(channels.first).allSatisfy { abs($0 - 0.5) < 0.0001 })
        #expect(mixer.isMasterFaded == false)
    }

    @Test("stop clears the master fade — a show never reopens silent")
    func stopClearsTheMasterFade() async throws {
        let mixer = try makeTonedMixer(ticks: 1)
        mixer.setMasterFade(true)
        #expect(mixer.isMasterFaded)

        mixer.stop()

        #expect(mixer.isMasterFaded == false)
    }

    @Test("fading the master reports a control-plane event naming the state and the ramp")
    func fadingTheMasterReportsAnEvent() async throws {
        let bus = EventBus()
        let events = bus.events()
        let mixer = AudioMixer(clock: SyntheticClock(tickTimes: []), format: format, eventBus: bus)

        mixer.setMasterFade(true, duration: 0.5)

        var state: String?
        for await event in events where event.name == "master.fade" {
            state = event.params?["state"]?.description
            #expect(event.group == .event)
            #expect(event.domain == .audio)
            break
        }
        #expect(state == "silent")
    }

    // MARK: The master mute

    @Test("muting the master silences the mix after a one-block ramp, and the mute latches")
    func mutingTheMasterSilencesTheMix() async throws {
        let mixer = try makeTonedMixer(ticks: 3)
        await letFillTasksDrain()
        mixer.setMasterMuted(true)

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let blocks = await collect(program, limit: 3)

        // The first block is the ramp — descending, never a cut on one
        // sample, which would click — and every block after it is silent.
        #expect(blocks.count == 3)
        let firstBlock = try #require(blocks.first)
        let first = try #require(samples(of: firstBlock, sampleRate: format.sampleRate)?.first)
        #expect(try #require(first.first) > 0)
        #expect(zip(first, first.dropFirst()).allSatisfy { $0 >= $1 })
        for block in blocks.dropFirst() {
            let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
            #expect(try #require(channels.first).allSatisfy { $0 == 0 })
        }
        #expect(mixer.isMasterMuted)
    }

    @Test("a muted master meters silence while every strip meter keeps reading its input")
    func aMutedMasterMetersSilenceWhileStripsKeepReading() async throws {
        let audio = try #require(
            makeAudio(
                channels: [[Float](repeating: 0.5, count: format.blockFrames * 2)], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "mic", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(2))
        mixer.setChannelStrips([ChannelStrip(input: input)])
        await letFillTasksDrain()
        mixer.setMasterMuted(true)

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collectMeters(meters, limit: 2).last)

        #expect(abs(try #require(block.strips[input.id]).peak - 0.5) < 0.0001)
        #expect(block.master == .floor)
    }

    @Test("unmuting the master restores exactly the mix that was there")
    func unmutingTheMasterRestoresTheMix() async throws {
        /// One run of the mix, optionally muted and unmuted before it starts.
        func mixedSamples(togglingTheMute: Bool) async throws -> [[Float]] {
            let mixer = try makeTonedMixer(ticks: 1)
            await letFillTasksDrain()
            if togglingTheMute {
                mixer.setMasterMuted(true)
                mixer.setMasterMuted(false)
            }
            let program = mixer.programAudio(bufferingPolicy: .unbounded)
            mixer.start()
            let block = try #require(await collect(program, limit: 1).first)
            return try #require(samples(of: block, sampleRate: format.sampleRate))
        }

        // Byte-identical, not merely close: an open mute never runs the pass.
        #expect(try await mixedSamples(togglingTheMute: true) == (try await mixedSamples(togglingTheMute: false)))
    }

    @Test("the master mute and the master fade latch independently — neither undoes the other")
    func theMuteAndTheFadeLatchIndependently() async throws {
        let mixer = try makeTonedMixer(ticks: 3)
        await letFillTasksDrain()
        mixer.setMasterFade(true, duration: 0)
        mixer.setMasterMuted(true)
        // Bringing the fade back up leaves the muted master muted.
        mixer.setMasterFade(false, duration: 0)

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let blocks = await collect(program, limit: 3)

        #expect(mixer.isMasterMuted)
        #expect(mixer.isMasterFaded == false)
        for block in blocks.dropFirst() {
            let channels = try #require(samples(of: block, sampleRate: format.sampleRate))
            #expect(try #require(channels.first).allSatisfy { $0 == 0 })
        }
    }

    @Test("stop clears the master mute — a show never reopens silent")
    func stopClearsTheMasterMute() throws {
        let mixer = try makeTonedMixer(ticks: 1)
        mixer.setMasterMuted(true)
        #expect(mixer.isMasterMuted)

        mixer.stop()

        #expect(mixer.isMasterMuted == false)
    }

    @Test("muting the master reports a control-plane event naming the state, once per change")
    func mutingTheMasterReportsAnEvent() async throws {
        let bus = EventBus()
        let events = bus.events()
        let mixer = AudioMixer(clock: SyntheticClock(tickTimes: []), format: format, eventBus: bus)

        mixer.setMasterMuted(true)
        // Already muted: no second event.
        mixer.setMasterMuted(true)
        mixer.setMasterMuted(false)

        var states: [String] = []
        for await event in events where event.name == "master.mute" {
            #expect(event.group == .event)
            #expect(event.domain == .audio)
            states.append(event.params?["state"]?.description ?? "")
            if states.count == 2 { break }
        }
        #expect(states == ["muted", "open"])
    }

    @Test("a ramp shorter than one block still completes on the next tick")
    func aRampShorterThanABlockCompletesOnTheNextTick() {
        #expect(AudioMixer.blockCount(for: 0, format: format) == 1)
        #expect(AudioMixer.blockCount(for: -1, format: format) == 1)
        // Half a second at 48 kHz in 1024-frame blocks — the default ramp.
        #expect(AudioMixer.blockCount(for: 0.5, format: format) == 23)
    }

    @Test("a full down-and-up round trip returns the master to exactly unity, and stops the pass running")
    func aRoundTripReturnsTheMasterToExactlyUnity() {
        var fade = AudioMixer.MasterFade()
        #expect(fade.isActive == false)

        // Down over four blocks, one block at a time.
        fade.retarget(faded: true, totalBlocks: 4)
        for _ in 0..<4 { fade.advance() }
        #expect(fade.gain == 0)
        #expect(fade.isActive)

        // ...and back up over four more.
        fade.retarget(faded: false, totalBlocks: 4)
        for _ in 0..<4 { fade.advance() }

        // Exactly unity, not 0.9999…: the ramp clamps onto its target
        // rather than accumulating toward it. That is what makes the
        // restored mix byte-identical — `isActive` going false means the
        // fade pass is skipped entirely, so nothing multiplies the block at
        // all, not even by 1.
        #expect(fade.gain == 1)
        #expect(fade.isActive == false)
    }

    @Test("a ramp whose step does not divide evenly still lands exactly on its target", arguments: [3, 7, 15, 23])
    func anUnevenRampStillLandsExactlyOnTarget(blocks: Int) {
        // These are the counts a real duration produces — 23 is the default
        // half second at 48 kHz in 1024-frame blocks — and none of their
        // reciprocals sums back to 1 in binary floating point. Accumulating
        // a per-block step would leave a residue here, `isActive` would
        // never go false again, and the fade pass would scale every block
        // for the rest of the session.
        var fade = AudioMixer.MasterFade()
        fade.retarget(faded: true, totalBlocks: blocks)
        for _ in 0..<blocks { fade.advance() }
        #expect(fade.gain == 0)

        fade.retarget(faded: false, totalBlocks: blocks)
        for _ in 0..<blocks { fade.advance() }
        #expect(fade.gain == 1)
        #expect(fade.isActive == false)
    }

    @Test("an interrupted fade keeps the level it had reached when the ramp length changes")
    func anInterruptedFadeKeepsItsLevelAcrossARampLengthChange() {
        var fade = AudioMixer.MasterFade()
        fade.retarget(faded: true, totalBlocks: 4)
        for _ in 0..<2 { fade.advance() }
        #expect(fade.gain == 0.5)

        // Reversing with a different ramp length rescales where it is
        // rather than snapping: the master stays at half.
        fade.retarget(faded: false, totalBlocks: 8)
        #expect(fade.gain == 0.5)
        for _ in 0..<4 { fade.advance() }
        #expect(fade.gain == 1)
        #expect(fade.isActive == false)
    }

    @Test("the fade pass interpolates linearly from the block's first sample to its last")
    func theFadePassInterpolatesLinearly() {
        var left = [Float](repeating: 1, count: 4)
        var right = [Float](repeating: 1, count: 4)

        AudioMixer.applyMasterFade(&left, &right, from: 1, to: 0, frames: 4)

        // Starts at the block's entry gain and steps evenly toward its exit
        // gain — the exit gain itself belongs to the next block's first
        // sample, so a ramp across blocks is continuous with no repeats.
        #expect(left == [1, 0.75, 0.5, 0.25])
        #expect(right == left)
    }
}

/// A synthetic clock that also reports when its consumer has finished with
/// the last scripted tick, so a test can wait for the mixer to have mixed
/// every block rather than sleeping and hoping it has.
///
/// The tick stream is built by unfolding: the mix loop asks for the next tick
/// only after its body — the whole synchronous `mixBlock` — has run, so the
/// request that finds no tick left proves every block was mixed and yielded.
private final class ExhaustionSignalingClock: EngineClock {
    /// The times the tick stream yields, in order.
    let tickTimes: [CMTime]

    /// The index of the next tick to hand out, shared with the unfolding
    /// closure.
    private let nextIndex = Mutex(0)

    /// Finishes once the consumer has asked for a tick past the last one.
    private let exhausted: AsyncStream<Void>

    /// The continuation that finishes ``exhausted``.
    private let exhaustedContinuation: AsyncStream<Void>.Continuation

    /// Creates the clock over the scripted tick times.
    ///
    /// - Parameter tickTimes: The times the tick stream yields, in order.
    init(tickTimes: [CMTime]) {
        self.tickTimes = tickTimes
        (exhausted, exhaustedContinuation) = AsyncStream.makeStream()
    }

    /// The first scripted time, as ``SyntheticClock`` reports it.
    var now: CMTime { tickTimes.first ?? .zero }

    /// Yields the scripted times regardless of the requested duration, then
    /// signals exhaustion when asked for one more.
    func tick(every duration: CMTime) -> AsyncStream<CMTime> {
        AsyncStream(unfolding: { [self] in
            nextTick()
        })
    }

    /// Hands out the next scripted time, or finishes ``exhausted`` and
    /// returns nil once every time has been handed out.
    private func nextTick() -> CMTime? {
        let index = nextIndex.withLock { index in
            defer { index += 1 }
            return index
        }
        guard index < tickTimes.count else {
            exhaustedContinuation.finish()
            return nil
        }
        return tickTimes[index]
    }

    /// Returns once the consumer has mixed every scripted tick.
    func waitUntilExhausted() async {
        for await _ in exhausted {}
    }
}

/// The program-audio and meter streams hold at most a second of un-taken
/// blocks by default, so a stalled consumer loses old blocks rather than
/// growing the buffer without limit (ARCHITECTURE.md, "Bounded frame
/// streams").
@Suite("AudioMixer bounded streams")
struct AudioMixerBoundedStreamTests {
    /// The mix format the tests run at.
    private let format = MixFormat(sampleRate: 48_000, blockFrames: 1024)

    /// `count` consecutive block-aligned tick times.
    private func ticks(_ count: Int) -> [CMTime] {
        (0..<count).map {
            CMTime(value: CMTimeValue($0 * format.blockFrames), timescale: CMTimeScale(format.sampleRate))
        }
    }

    /// A mixer over a synthetic clock that fires every tick at once, and the
    /// clock, so a test can wait for the mixer to have mixed every tick.
    private func makeMixer(tickTimes: [CMTime]) -> (mixer: AudioMixer, clock: ExhaustionSignalingClock) {
        let clock = ExhaustionSignalingClock(tickTimes: tickTimes)
        return (AudioMixer(clock: clock, format: format, eventBus: EventBus()), clock)
    }

    @Test("the default bound is one second of blocks")
    func defaultBoundIsOneSecond() {
        #expect(AudioMixer.bufferedBlockCount == 48)
        #expect(Double(AudioMixer.bufferedBlockCount * format.blockFrames) / format.sampleRate > 1)
    }

    @Test("a consumer attaching after more than a second of ticks receives the newest second of program audio")
    func stalledProgramConsumerGetsTheNewestSecond() async {
        let tickTimes = ticks(AudioMixer.bufferedBlockCount + 12)
        let (mixer, clock) = makeMixer(tickTimes: tickTimes)

        let program = mixer.programAudio()
        mixer.start()
        await clock.waitUntilExhausted()

        let blocks = await collect(program, limit: AudioMixer.bufferedBlockCount)
        #expect(blocks.count == AudioMixer.bufferedBlockCount)
        #expect(blocks.first?.presentationTime == tickTimes[12])
        #expect(blocks.last?.presentationTime == tickTimes.last)
    }

    @Test("a consumer attaching after more than a second of ticks receives the newest second of meter blocks")
    func stalledMeterConsumerGetsTheNewestSecond() async {
        let tickTimes = ticks(AudioMixer.bufferedBlockCount + 12)
        let (mixer, clock) = makeMixer(tickTimes: tickTimes)

        let meters = mixer.meterReadings()
        mixer.start()
        await clock.waitUntilExhausted()

        let blocks = await collectMeters(meters, limit: AudioMixer.bufferedBlockCount)
        #expect(blocks.count == AudioMixer.bufferedBlockCount)
        #expect(blocks.first?.time == tickTimes[12])
        #expect(blocks.last?.time == tickTimes.last)
    }
}

// MARK: Program presence (audio follows video)

extension AudioMixerTests {
    /// The length of `count` mix blocks in seconds — a ramp duration that
    /// lands on exactly that many blocks.
    private func blocksDuration(_ count: Int) -> TimeInterval {
        Double(count * format.blockFrames) / format.sampleRate
    }

    /// The first program channel of each mixed block.
    private func firstChannels(of blocks: [CapturedAudio]) throws -> [[Float]] {
        try blocks.map { block in
            try #require(samples(of: block, sampleRate: format.sampleRate)?.first)
        }
    }

    @Test("an input whose presence was never set mixes byte-identically — the presence stage never runs")
    func untouchedPresenceLeavesTheMixUntouched() async throws {
        /// One run of the mix, optionally re-asserting presence first.
        func mixedSamples(assertingPresence: Bool) async throws -> [[Float]] {
            let mixer = try makeTonedMixer(ticks: 1)
            await letFillTasksDrain()
            if assertingPresence { mixer.setProgramPresence(true, forInput: InputID(rawValue: "mic")) }
            let program = mixer.programAudio(bufferingPolicy: .unbounded)
            mixer.start()
            let block = try #require(await collect(program, limit: 1).first)
            return try #require(samples(of: block, sampleRate: format.sampleRate))
        }

        #expect(try await mixedSamples(assertingPresence: true) == (try await mixedSamples(assertingPresence: false)))
    }

    @Test("a cut takes a strip off program in one block, then holds it silent")
    func aCutIsImmediate() async throws {
        let mixer = try makeTonedMixer(ticks: 3)
        await letFillTasksDrain()
        mixer.setProgramPresence(false, forInput: InputID(rawValue: "mic"))

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let channels = try firstChannels(of: await collect(program, limit: 3))

        // The one block is a declick ramp — descending, never a step on one
        // sample — and every block after it is exact silence.
        #expect(channels.count == 3)
        let first = try #require(channels.first)
        #expect(try #require(first.first) > 0)
        #expect(zip(first, first.dropFirst()).allSatisfy { $0 >= $1 })
        for channel in channels.dropFirst() {
            #expect(channel.allSatisfy { $0 == 0 })
        }
        #expect(mixer.isPresentOnProgram(InputID(rawValue: "mic")) == false)
    }

    @Test("a crossfade ramps over the requested blocks and lands exactly on silence")
    func aRampHitsItsEndpointExactly() async throws {
        let mixer = try makeTonedMixer(ticks: 6)
        await letFillTasksDrain()
        mixer.setProgramPresence(false, forInput: InputID(rawValue: "mic"), rampDuration: blocksDuration(4))

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let channels = try firstChannels(of: await collect(program, limit: 6))

        #expect(channels.count == 6)
        let peaks = channels.map { $0.map(abs).max() ?? 0 }
        // Blocks 0...3 descend; the ramp's endpoint falls at the end of
        // block 3, so blocks 4 and 5 are exactly silent.
        #expect(zip(peaks.prefix(4), peaks.prefix(4).dropFirst()).allSatisfy { $0 > $1 })
        #expect(peaks[3] > 0)
        #expect(channels[4].allSatisfy { $0 == 0 })
        #expect(channels[5].allSatisfy { $0 == 0 })
    }

    @Test("a presence ramp's endpoints are exact in both directions, at rest present once it is back up")
    func presenceRampEndpointsAreExact() {
        var ramp = AudioMixer.PresenceRamp()
        #expect(ramp.isRestingPresent)

        // Three blocks does not divide evenly — the case an accumulated
        // float step would leave a residue in.
        ramp.retarget(present: false, totalBlocks: 3)
        for _ in 0..<3 { ramp.advance() }
        #expect(ramp.gain == 0)
        #expect(ramp.isPresent == false)

        ramp.retarget(present: true, totalBlocks: 3)
        for _ in 0..<3 { ramp.advance() }
        #expect(ramp.gain == 1)
        #expect(ramp.isRestingPresent)
    }

    @Test("a ramp interrupted mid-travel re-times from where it reached, without a jump")
    func anInterruptedRampContinuesFromItsGain() {
        var ramp = AudioMixer.PresenceRamp()
        ramp.retarget(present: false, totalBlocks: 4)
        ramp.advance()
        ramp.advance()
        #expect(ramp.gain == 0.5)

        // A cut back to program mid-crossfade: the gain stays where it was
        // and travels to unity over the cut's one block.
        ramp.retarget(present: true, totalBlocks: 1)
        #expect(ramp.gain == 0.5)
        #expect(ramp.endGain == 1)
        ramp.advance()
        #expect(ramp.gain == 1)
        #expect(ramp.isRestingPresent)
    }

    @Test("re-asserting the presence already in effect leaves an in-flight ramp alone")
    func reassertingPresenceKeepsTheRamp() async throws {
        let mixer = try makeTonedMixer(ticks: 3)
        await letFillTasksDrain()
        let id = InputID(rawValue: "mic")
        mixer.setProgramPresence(false, forInput: id, rampDuration: blocksDuration(4))
        // A cut's worth of the same latch: re-timing it would make block 1
        // silent; ignoring it keeps the four-block crossfade going.
        mixer.setProgramPresence(false, forInput: id)

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let channels = try firstChannels(of: await collect(program, limit: 3))

        #expect(channels.count == 3)
        #expect((channels[1].map(abs).max() ?? 0) > 0)
        #expect((channels[2].map(abs).max() ?? 0) > 0)
    }

    @Test("mute beats presence — a muted strip present on program is silent")
    func muteBeatsPresence() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "clip", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setChannelStrips([ChannelStrip(input: input, isMuted: true)])
        await letFillTasksDrain()
        mixer.setProgramPresence(true, forInput: input.id)

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let channels = try firstChannels(of: await collect(program, limit: 1))

        #expect(try #require(channels.first).allSatisfy { $0 == 0 })
    }

    @Test("a strip off program leaves every other strip's contribution byte-identical")
    func presenceLeavesOtherStripsUntouched() async throws {
        /// One run of the mix: the quiet strip always, the loud one only
        /// when asked — and when it is, taken off program before the start.
        func mixedSamples(withAbsentStrip: Bool) async throws -> [[Float]] {
            let quiet = try #require(
                makeAudio(
                    channels: [[Float](repeating: 0.25, count: format.blockFrames * 2)], sampleRate: format.sampleRate))
            var strips = [ChannelStrip(input: FakeAudioInput(id: "mic", buffers: [quiet]))]
            if withAbsentStrip {
                let loud = try #require(
                    makeAudio(
                        channels: [[Float](repeating: 0.5, count: format.blockFrames * 2)],
                        sampleRate: format.sampleRate))
                strips.append(ChannelStrip(input: FakeAudioInput(id: "clip", buffers: [loud])))
            }
            let mixer = makeMixer(tickTimes: ticks(2))
            mixer.setChannelStrips(strips)
            await letFillTasksDrain()
            mixer.setProgramPresence(false, forInput: InputID(rawValue: "clip"))
            let program = mixer.programAudio(bufferingPolicy: .unbounded)
            mixer.start()
            // The second block, once the cut's declick block has passed.
            let block = try #require(await collect(program, limit: 2).last)
            return try #require(samples(of: block, sampleRate: format.sampleRate))
        }

        #expect(try await mixedSamples(withAbsentStrip: true) == (try await mixedSamples(withAbsentStrip: false)))
    }

    @Test("a strip off program still reads on its pre-fader meter while the master reads nothing of it")
    func anAbsentStripStillMeters() async throws {
        let audio = try #require(
            makeAudio(
                channels: [[Float](repeating: 0.5, count: format.blockFrames * 2)], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "clip", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(2))
        mixer.setChannelStrips([ChannelStrip(input: input)])
        await letFillTasksDrain()
        mixer.setProgramPresence(false, forInput: input.id)

        let meters = mixer.meterReadings(bufferingPolicy: .unbounded)
        mixer.start()
        let block = try #require(await collectMeters(meters, limit: 2).last)

        #expect(abs(try #require(block.strips[input.id]).peak - 0.5) < 0.0001)
        #expect(block.master == .floor)
    }

    @Test("presence set before a strip joins the mix applies from its first block, with no declick block")
    func presenceSetBeforeTheStripIsAdded() async throws {
        let audio = try #require(
            makeAudio(channels: [[Float](repeating: 0.5, count: format.blockFrames)], sampleRate: format.sampleRate))
        let input = FakeAudioInput(id: "clip", buffers: [audio])
        let mixer = makeMixer(tickTimes: ticks(1))
        mixer.setProgramPresence(false, forInput: input.id)
        mixer.setChannelStrips([ChannelStrip(input: input)])
        await letFillTasksDrain()

        let program = mixer.programAudio(bufferingPolicy: .unbounded)
        mixer.start()
        let channels = try firstChannels(of: await collect(program, limit: 1))

        #expect(try #require(channels.first).allSatisfy { $0 == 0 })
    }

    @Test("presence survives stop — it mirrors the program, which the caller owns")
    func presenceSurvivesStop() {
        let mixer = makeMixer(tickTimes: [])
        let id = InputID(rawValue: "clip")
        #expect(mixer.isPresentOnProgram(id))
        mixer.setProgramPresence(false, forInput: id)

        mixer.stop()

        #expect(mixer.isPresentOnProgram(id) == false)
        mixer.setProgramPresence(true, forInput: id)
        #expect(mixer.isPresentOnProgram(id))
    }
}
