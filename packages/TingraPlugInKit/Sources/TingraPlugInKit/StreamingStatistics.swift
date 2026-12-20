//
//  StreamingStatistics.swift
//  TingraPlugInKit
//
//  Created by Larry Aasen on 2026-07-04.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

/// A point-in-time snapshot of a ``StreamingService``'s delivery counters,
/// feeding the periodic `stream.stats` events (CLI.md `--stats-interval`;
/// the status sink model in EVENTS.md).
public struct StreamingStatistics: Sendable, Equatable {
    /// Total bytes delivered to the destination since the stream started.
    public let bytesSent: Int

    /// The current delivery rate in bytes per second, as measured by the
    /// service over its most recent window.
    public let bytesPerSecond: Int

    /// The frames per second currently leaving the compressor.
    public let framesPerSecond: Int

    /// How many receivers are connected to the output right now, for a
    /// service that is pulled from rather than pushing to a server, such as
    /// an NDI output; `nil` for a service with no such idea (PLUGINS.md,
    /// Decision 62).
    public let connectedReceivers: Int?

    /// Whether ``bytesSent`` and ``bytesPerSecond`` are measured. A service
    /// that compresses inside a library that reports no bytes sets this
    /// false, and a host then judges the stream's health on
    /// ``framesPerSecond`` alone, so zero bytes never reads as a stall.
    public let countsBytes: Bool

    /// Creates a snapshot of a service that counts bytes and has no
    /// receivers to report.
    ///
    /// - Parameters:
    ///   - bytesSent: Total bytes delivered since start.
    ///   - bytesPerSecond: Current delivery rate in bytes per second.
    ///   - framesPerSecond: Frames per second leaving the compressor.
    public init(bytesSent: Int, bytesPerSecond: Int, framesPerSecond: Int) {
        self.init(
            bytesSent: bytesSent,
            bytesPerSecond: bytesPerSecond,
            framesPerSecond: framesPerSecond,
            connectedReceivers: nil,
            countsBytes: true
        )
    }

    /// Creates a snapshot that may report receivers or say its byte counts
    /// are not measured. A second initializer rather than defaulted
    /// parameters on the first, so the first keeps its symbol for plug-ins
    /// built against an older kit.
    ///
    /// - Parameters:
    ///   - bytesSent: Total bytes delivered since start; zero when
    ///     `countsBytes` is false.
    ///   - bytesPerSecond: Current delivery rate in bytes per second; zero
    ///     when `countsBytes` is false.
    ///   - framesPerSecond: Frames per second leaving the compressor.
    ///   - connectedReceivers: Receivers connected now, or `nil`.
    ///   - countsBytes: Whether the byte counts are measured.
    public init(
        bytesSent: Int,
        bytesPerSecond: Int,
        framesPerSecond: Int,
        connectedReceivers: Int?,
        countsBytes: Bool = true
    ) {
        self.bytesSent = bytesSent
        self.bytesPerSecond = bytesPerSecond
        self.framesPerSecond = framesPerSecond
        self.connectedReceivers = connectedReceivers
        self.countsBytes = countsBytes
    }
}
