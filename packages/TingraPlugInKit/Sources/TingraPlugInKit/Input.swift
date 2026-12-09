//
//  Input.swift
//  TingraPlugInKit
//
//  Created by Larry Aasen on 2026-07-03.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

/// A stable identifier for an input, as surfaced by input discovery
/// (`tingra-cli devices --json`, the `devices_list` MCP tool).
///
/// Identifiers are a stable scripting contract: the same physical device
/// yields the same identifier across launches wherever the platform allows.
public struct InputID: RawRepresentable, Hashable, Sendable, Codable {
    /// The identifier string, e.g. a device unique ID or a generator name.
    public let rawValue: String

    /// Creates an identifier from its string form.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

/// Anything that produces video or audio frames for the pipeline: a display,
/// a window, an application, a camera, a microphone, a media file, a network
/// feed, or a generator (see GLOSSARY.md).
///
/// The compositor and everything downstream consume this protocol and never
/// import a capture framework directly — only the plug-in behind the
/// protocol does. Inputs normalize framework timestamps onto the master
/// clock and apply the per input sync offset (see CLOCK.md); frames are
/// delivered already tagged and in the working pixel format (see
/// ARCHITECTURE.md, "Color and pixel format conventions").
///
/// An input may declare adjustable settings — a generator's frequency, a
/// network feed's buffer depth — as ``ParameterDescribing/parameters``, and
/// a host then draws a settings pane for it and hands the values back
/// through ``setParameters(_:)``; the app stores them with the project.
/// Both default to nothing, so an input with no settings declares none.
public protocol Input: ParameterDescribing {
    /// The input's stable identifier.
    var id: InputID { get }

    /// A short user-facing name for discovery listings and pickers, e.g.
    /// "FaceTime HD Camera". Also a selector form: `--camera BRIO` matches
    /// by unique name substring (see CLI.md, "Input selection").
    var name: String { get }

    /// The kind of input, driving grouping in discovery output and selector
    /// resolution.
    ///
    /// This is the input's *provenance* — what it is, and whether it
    /// captures or synthesizes. For what it *produces*, see ``media``: the
    /// two axes coincide for capture devices and come apart for generators.
    var kind: InputKind { get }

    /// The media this input produces, driving which media roles it is
    /// offered for: whether it can become a layer in a shot, a channel
    /// strip in the mixer, or a multiview tile.
    ///
    /// A declaration of intent rather than a guarantee — see ``InputMedia``.
    /// Consumers filter on this, never on ``kind``, when the question is
    /// "what does this produce"; a *device* picker ("choose a camera") is
    /// asking the provenance question and correctly filters on ``kind``.
    ///
    /// The default is `[]`, matching the ``frames()`` and ``audio()``
    /// defaults below: an input that overrides neither genuinely produces
    /// nothing. Every input that produces anything must therefore declare
    /// it, or it is offered for no role at all — a registry that is handed
    /// one reports it as an `error` event naming the fix.
    var media: InputMedia { get }

    /// Begins producing frames.
    ///
    /// Throws a descriptive error if the input cannot start — authorization
    /// denied, device unavailable. Device disconnection after a successful
    /// start is a normal event, never an error.
    func start() async throws

    /// The stream of captured video frames, GPU-resident, timestamped on
    /// the master clock. Finishes when the input stops. Audio-only inputs
    /// keep the default implementation, an already-finished stream.
    ///
    /// Bound the stream to its newest frame (`.bufferingNewest(1)`): every
    /// consumer keeps only the latest frame, and an unbounded stream behind
    /// a stalled consumer holds every frame produced meanwhile
    /// (ARCHITECTURE.md, "Bounded frame streams").
    func frames() -> AsyncStream<CapturedFrame>

    /// The stream of captured audio buffers, timestamped on the master
    /// clock (PTS from `AVAudioTime` host time, see CLOCK.md). Finishes
    /// when the input stops. Video-only inputs keep the default
    /// implementation, an already-finished stream.
    ///
    /// Bound the stream to the newest second or so of buffers
    /// (`.bufferingNewest(_:)` with a count sized to the input's buffers):
    /// enough that a consumer that only breathes loses nothing, never so
    /// much that a stalled one grows it without limit (ARCHITECTURE.md,
    /// "Bounded frame streams").
    func audio() -> AsyncStream<CapturedAudio>

    /// Stops producing frames and releases the underlying device or
    /// resources. Safe to call more than once.
    func stop() async

    /// Applies the values of the parameters the input declares — the
    /// host's stored payload, keyed by ``Parameter/key`` — at any time,
    /// before or after ``start()``, and live: a running generator retunes
    /// without a stop. Keys the payload omits take their declared defaults
    /// (``Parameter/value(in:)``); a key the input does not declare is
    /// ignored, never an error, so a payload written by a newer build
    /// still applies what this one knows. The default does nothing, for an
    /// input that declares no parameters.
    ///
    /// - Parameter parameters: The parameter payload.
    func setParameters(_ parameters: [String: JSONValue]) async

    /// The values of the declared parameters as the input holds them right
    /// now, keyed by ``Parameter/key`` — what a host applies and shows when
    /// it has no stored payload for the input.
    ///
    /// An input whose settings live only in the host (a generator) keeps
    /// the default, an empty payload, and a host with nothing stored hands
    /// it that empty payload, restoring its declared defaults. An input
    /// backed by a device that keeps its own settings — a UVC camera holds
    /// its brightness in firmware across apps — reports them here, so a host
    /// with nothing stored applies the device's own values (changing
    /// nothing) rather than resetting it to its defaults (added 2026-10-27,
    /// docs/UVC.md). It may read the device, so call it off the main actor.
    ///
    /// - Returns: The current payload; empty by default.
    func currentParameters() async -> [String: JSONValue]

    /// Tells the input where its picture is now, so an input that can pass
    /// tally on lights its device's own lamp: an NDI source's red light
    /// while it is on air (PLUGINS.md, Decision 63).
    ///
    /// A host with a program and a preview to tell apart (the app) calls it
    /// whenever the input's tally changes, running or not, and may repeat
    /// the current tally after inputs come and go, so treat a repeat as no
    /// change; one without (the CLI, the daemon) never calls it. The default
    /// does nothing, for an input with no lamp to light.
    ///
    /// - Parameter tally: The input's tally.
    func setTally(_ tally: InputTally) async
}

extension Input {
    /// By default an input declares no media, which is what the ``frames()``
    /// and ``audio()`` defaults below actually deliver. Every input that
    /// produces something overrides this; see ``InputMedia``.
    public var media: InputMedia { [] }

    /// By default an input has no settings to take, matching the empty
    /// ``ParameterDescribing/parameters`` it declares.
    public func setParameters(_ parameters: [String: JSONValue]) async {}

    /// By default an input's settings live only in the host, so it reports
    /// none of its own.
    public func currentParameters() async -> [String: JSONValue] { [:] }

    /// By default an input has no tally lamp, so it ignores its tally.
    public func setTally(_ tally: InputTally) async {}

    /// By default an input produces no video: an already-finished stream.
    /// Video inputs (cameras, displays, video generators) override this.
    public func frames() -> AsyncStream<CapturedFrame> {
        AsyncStream { $0.finish() }
    }

    /// By default an input produces no audio: an already-finished stream.
    /// Audio inputs (microphones, audio generators) override this.
    public func audio() -> AsyncStream<CapturedAudio> {
        AsyncStream { $0.finish() }
    }
}
