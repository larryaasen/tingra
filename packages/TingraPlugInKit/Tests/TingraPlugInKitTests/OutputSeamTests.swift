//
//  OutputSeamTests.swift
//  TingraPlugInKit
//
//  Created by Larry Aasen on 2026-07-04.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import CoreMedia
import Foundation
import Testing

@testable import TingraPlugInKit

/// Tests for the output seam types: the stream configuration, the output
/// identifier, the service error mapping, and the session-timeline rebase.
struct OutputSeamTests {
    // MARK: - StreamConfiguration

    @Test("The configuration defaults mirror CLI.md's compression defaults")
    func configurationDefaults() {
        let configuration = StreamConfiguration()
        #expect(configuration.width == 1920)
        #expect(configuration.height == 1080)
        #expect(configuration.frameRate == 30)
        #expect(configuration.videoCodec == .h264)
        #expect(configuration.videoBitsPerSecond == 4_500_000)
        #expect(configuration.keyframeInterval == 2)
        #expect(configuration.audioCodec == .aac)
        #expect(configuration.audioBitsPerSecond == 160_000)
        #expect(configuration.audioSampleRate == 48_000)
    }

    @Test("Configurations compare equal when matching and unequal when any field differs")
    func configurationEquality() {
        let base = StreamConfiguration()
        #expect(base == StreamConfiguration())
        var different = StreamConfiguration()
        different.videoBitsPerSecond = 6_000_000
        #expect(base != different)
    }

    @Test("The recommended bitrate is anchored at 1080p30 = 4500k and scales with pixel rate, rounded to 100 kbps")
    func recommendedBitrateFollowsPixelRate() {
        #expect(
            StreamConfiguration.recommendedVideoBitsPerSecond(width: 1920, height: 1080, frameRate: 30) == 4_500_000)
        #expect(
            StreamConfiguration.recommendedVideoBitsPerSecond(width: 1920, height: 1080, frameRate: 60) == 9_000_000)
        #expect(
            StreamConfiguration.recommendedVideoBitsPerSecond(width: 3840, height: 2160, frameRate: 30) == 18_000_000)
        #expect(
            StreamConfiguration.recommendedVideoBitsPerSecond(width: 2560, height: 1440, frameRate: 30) == 8_000_000)
        #expect(StreamConfiguration.recommendedVideoBitsPerSecond(width: 1280, height: 720, frameRate: 30) == 2_000_000)
        #expect(StreamConfiguration.recommendedVideoBitsPerSecond(width: 854, height: 480, frameRate: 30) == 900_000)
        #expect(StreamConfiguration.recommendedVideoBitsPerSecond(width: 640, height: 480, frameRate: 30) == 700_000)
        // Portrait is the same pixel rate as landscape.
        #expect(
            StreamConfiguration.recommendedVideoBitsPerSecond(width: 1080, height: 1920, frameRate: 30) == 4_500_000)
    }

    @Test("The recommended bitrate never drops below 100 kbps, even for a degenerate size")
    func recommendedBitrateFloor() {
        #expect(StreamConfiguration.recommendedVideoBitsPerSecond(width: 0, height: 0, frameRate: 30) == 100_000)
        #expect(StreamConfiguration.recommendedVideoBitsPerSecond(width: 16, height: 16, frameRate: 1) == 100_000)
        #expect(StreamConfiguration.recommendedVideoBitsPerSecond(width: -1920, height: 1080, frameRate: 30) == 100_000)
    }

    // MARK: - OutputID

    @Test("Output identifiers round-trip through Codable and compare by raw value")
    func outputIdentifierRoundTrip() throws {
        let id = OutputID(rawValue: "rtmp")
        let encoded = try JSONEncoder().encode(id)
        let decoded = try JSONDecoder().decode(OutputID.self, from: encoded)
        #expect(decoded == id)
        #expect(OutputID(rawValue: "rtmp") != OutputID(rawValue: "srt"))
    }

    // MARK: - StreamingServiceError

    @Test(
        "Service errors map to their registered identifiers",
        arguments: [
            (StreamingServiceError.unsupportedDestination("m"), ErrorIdentifier.invalidArgument),
            (StreamingServiceError.connectionRejected("m"), ErrorIdentifier.connectionFailed),
        ]
    )
    func serviceErrorIdentifiers(error: StreamingServiceError, identifier: ErrorIdentifier) {
        #expect(error.identifier == identifier)
    }

    @Test("Service error descriptions carry the message")
    func serviceErrorDescriptions() {
        let error = StreamingServiceError.connectionRejected("The destination refused the handshake.")
        #expect(String(describing: error) == "The destination refused the handshake.")
    }

    @Test("Service errors compare equal when matching and unequal otherwise")
    func serviceErrorEquality() {
        #expect(StreamingServiceError.connectionRejected("a") == .connectionRejected("a"))
        #expect(StreamingServiceError.connectionRejected("a") != .connectionRejected("b"))
        #expect(StreamingServiceError.connectionRejected("a") != .unsupportedDestination("a"))
    }

    // MARK: - StreamingServiceEvent / StreamingStatistics

    @Test("Service events compare by case and payload")
    func serviceEventEquality() {
        #expect(
            StreamingServiceEvent.connectionLost(reason: "closed")
                == StreamingServiceEvent.connectionLost(reason: "closed")
        )
        #expect(
            StreamingServiceEvent.connectionLost(reason: "closed")
                != StreamingServiceEvent.connectionLost(reason: "reset")
        )
    }

    @Test("Statistics compare equal when matching and unequal when a counter differs")
    func statisticsEquality() {
        let base = StreamingStatistics(bytesSent: 1, bytesPerSecond: 2, framesPerSecond: 3)
        #expect(base == StreamingStatistics(bytesSent: 1, bytesPerSecond: 2, framesPerSecond: 3))
        #expect(base != StreamingStatistics(bytesSent: 9, bytesPerSecond: 2, framesPerSecond: 3))
    }

    @Test("The original initializer counts bytes and reports no receivers")
    func statisticsOriginalInitializerDefaults() {
        let statistics = StreamingStatistics(bytesSent: 1, bytesPerSecond: 2, framesPerSecond: 3)
        #expect(statistics.countsBytes)
        #expect(statistics.connectedReceivers == nil)
    }

    @Test("The receivers initializer keeps its receivers and whether bytes are counted")
    func statisticsReceiversInitializer() {
        let statistics = StreamingStatistics(
            bytesSent: 0, bytesPerSecond: 0, framesPerSecond: 60, connectedReceivers: 2, countsBytes: false)
        #expect(statistics.connectedReceivers == 2)
        #expect(!statistics.countsBytes)
        #expect(statistics.framesPerSecond == 60)
        let counting = StreamingStatistics(bytesSent: 1, bytesPerSecond: 2, framesPerSecond: 3, connectedReceivers: nil)
        #expect(counting.countsBytes)
        #expect(counting == StreamingStatistics(bytesSent: 1, bytesPerSecond: 2, framesPerSecond: 3))
    }

    @Test("Statistics differing only in receivers or byte counting compare unequal")
    func statisticsReceiversEquality() {
        let base = StreamingStatistics(
            bytesSent: 0, bytesPerSecond: 0, framesPerSecond: 30, connectedReceivers: 1, countsBytes: false)
        #expect(
            base
                == StreamingStatistics(
                    bytesSent: 0, bytesPerSecond: 0, framesPerSecond: 30, connectedReceivers: 1, countsBytes: false))
        #expect(
            base
                != StreamingStatistics(
                    bytesSent: 0, bytesPerSecond: 0, framesPerSecond: 30, connectedReceivers: 2, countsBytes: false))
        #expect(
            base
                != StreamingStatistics(
                    bytesSent: 0, bytesPerSecond: 0, framesPerSecond: 30, connectedReceivers: 1, countsBytes: true))
    }

    // MARK: - CapturedAudio.rebased(by:)

    @Test("Rebasing moves the PTS onto the session timeline and keeps the sample data")
    func rebasedMovesPTS() throws {
        let audio = try #require(Self.makeAudio(pts: CMTime(value: 105, timescale: 10), samples: 128))
        let rebased = try #require(audio.rebased(by: CMTime(value: 10, timescale: 1)))
        #expect(rebased.presentationTime == CMTime(value: 5, timescale: 10))
        #expect(CMSampleBufferGetNumSamples(rebased.sampleBuffer) == 128)
        // The original is untouched (immutable after transfer).
        #expect(audio.presentationTime == CMTime(value: 105, timescale: 10))
    }

    @Test("Rebasing keeps the buffer's length, and each sample's, however often it is done")
    func rebasedKeepsDuration() throws {
        let audio = try #require(Self.makeAudio(pts: CMTime(value: 105, timescale: 10), samples: 480))
        let once = try #require(audio.rebased(by: CMTime(value: 10, timescale: 1)))
        let twice = try #require(once.rebased(by: CMTime(value: -3, timescale: 1)))
        #expect(twice.presentationTime == CMTime(value: 35, timescale: 10))
        for buffer in [audio, once, twice] {
            #expect(CMSampleBufferGetDuration(buffer.sampleBuffer) == CMTime(value: 1, timescale: 100))
            let timing = try buffer.sampleBuffer.sampleTimingInfo(at: 479)
            #expect(timing.duration == CMTime(value: 1, timescale: 48_000))
        }
    }

    /// Creates a mono float32 LPCM buffer with the given PTS.
    private static func makeAudio(pts: CMTime, samples: Int) -> CapturedAudio? {
        var asbd = AudioStreamBasicDescription(
            mSampleRate: 48_000,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4,
            mFramesPerPacket: 1,
            mBytesPerFrame: 4,
            mChannelsPerFrame: 1,
            mBitsPerChannel: 32,
            mReserved: 0
        )
        var formatOut: CMAudioFormatDescription?
        guard
            CMAudioFormatDescriptionCreate(
                allocator: kCFAllocatorDefault,
                asbd: &asbd,
                layoutSize: 0,
                layout: nil,
                magicCookieSize: 0,
                magicCookie: nil,
                extensions: nil,
                formatDescriptionOut: &formatOut
            ) == noErr,
            let format = formatOut
        else { return nil }
        let dataLength = samples * MemoryLayout<Float32>.size
        var blockOut: CMBlockBuffer?
        guard
            CMBlockBufferCreateWithMemoryBlock(
                allocator: kCFAllocatorDefault,
                memoryBlock: nil,
                blockLength: dataLength,
                blockAllocator: kCFAllocatorDefault,
                customBlockSource: nil,
                offsetToData: 0,
                dataLength: dataLength,
                flags: kCMBlockBufferAssureMemoryNowFlag,
                blockBufferOut: &blockOut
            ) == noErr,
            let block = blockOut
        else { return nil }
        var sampleOut: CMSampleBuffer?
        guard
            CMAudioSampleBufferCreateReadyWithPacketDescriptions(
                allocator: kCFAllocatorDefault,
                dataBuffer: block,
                formatDescription: format,
                sampleCount: samples,
                presentationTimeStamp: pts,
                packetDescriptions: nil,
                sampleBufferOut: &sampleOut
            ) == noErr,
            let sample = sampleOut
        else { return nil }
        return CapturedAudio(sampleBuffer: sample)
    }
}
