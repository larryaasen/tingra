//
//  Stream.swift
//  tingra-cli
//
//  Created by Larry Aasen on 2026-07-04.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import ArgumentParser
import Foundation
import TingraCapturePlugIns
import TingraEventBus
import TingraGeneratorPlugIns
import TingraHost
import TingraOutputPlugIns
import TingraPlugInKit
import TingraRecordingPlugIns

/// `tingra-cli stream` — start capture and stream until stopped (CLI.md):
/// Ctrl-C / SIGTERM stops cleanly (flushing compression and closing the
/// connection), `--duration` stops automatically, and `--dry-run` reports
/// the resolved plan without connecting.
struct Stream: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Start streaming (the main one shot command)."
    )

    // MARK: Destination

    @Option(
        help:
            "Destination URL whose scheme a loaded output serves (rtmp, rtmps, srt, or a plug-in's), e.g. rtmp://live.twitch.tv/app. Repeat to stream one program to several destinations."
    )
    var url: [String] = []

    @Option(
        help:
            "Stream key. Repeat once per --url, in the same order. Prefer --key-env or --key-stdin in scripts."
    )
    var key: [String] = []

    @Option(help: "Read the stream key from this environment variable. Repeat once per --url, in the same order.")
    var keyEnv: [String] = []

    @Flag(help: "Read the stream key from standard input.")
    var keyStdin = false

    @Option(help: "Reconnection attempts on connection loss (0 disables).")
    var reconnect: Int = 3

    @Option(help: "Delay between reconnection attempts, in seconds.")
    var reconnectDelay: Int = 2

    // MARK: Input selection

    @Option(help: "Camera by index, unique name substring, or ID from devices --json. Default: system default camera.")
    var camera: String?

    @Option(help: "Microphone, same selector forms. Default: system default input.")
    var mic: String?

    @Flag(help: "Audio only stream.")
    var noVideo = false

    @Flag(help: "Video only stream.")
    var noAudio = false

    @Option(
        help:
            "A video generator instead of a camera (bars: SMPTE color bars with timecode; alignment: cached alignment pattern; pluge: black-level calibration pattern; pluge-strict: stricter broadcast-style PLUGE; black: full-frame opaque black; time-stamp: the date and time of day; timer: elapsed time; countdown: five minutes, counting down)."
    )
    var videoGenerator: VideoGeneratorKind?

    @Option(help: "An audio generator instead of a microphone (tone: 440 Hz).")
    var audioGenerator: AudioGeneratorKind?

    // MARK: Compression

    @Option(help: "Program resolution as WxH.")
    var resolution = Resolution(width: 1920, height: 1080)

    @Option(help: "Frame rate.")
    var fps: Int = 30

    @Option(help: "Video codec: h264 (broadest support) or hevc.")
    var videoCodec: VideoCodec = .h264

    @Option(help: "Video bitrate, e.g. 6000k.")
    var videoBitrate = Bitrate(bitsPerSecond: 4_500_000)

    @Option(help: "Keyframe interval in seconds.")
    var keyframeInterval: Int = 2

    @Option(help: "Audio codec (aac only in v1).")
    var audioCodec: AudioCodec = .aac

    @Option(help: "Audio bitrate, e.g. 160k.")
    var audioBitrate = Bitrate(bitsPerSecond: 160_000)

    @Option(help: "Audio sample rate in Hz.")
    var audioSamplerate: Int = 48_000

    // MARK: Recording and control

    @Option(help: "Also record the program to a local .mp4/.mov file, independent of streaming.")
    var record: String?

    @Option(help: "Stop automatically after this many seconds.")
    var duration: Int?

    @Flag(help: "Resolve inputs, report the resolved plan, and exit without connecting.")
    var dryRun = false

    // MARK: Output and logging

    @Flag(help: "Emit newline delimited JSON status events instead of human readable logs.")
    var json = false

    @Option(help: "How often to print bitrate and fps stats, in seconds (0 disables).")
    var statsInterval: Int = 5

    @Flag(help: "Show every event group on the console.")
    var verbose = false

    @Flag(help: "Show errors only on the console.")
    var quiet = false

    @Option(help: "Also write logs to a file.")
    var logFile: String?

    @OptionGroup var plugIns: PlugInOptions

    /// Flag/option validation — syntactic and cross-flag rules; exit 64 on
    /// failure (CLI.md exit codes). Selector resolution happens later,
    /// against the registry, and reports through the event bus.
    func validate() throws {
        guard !url.isEmpty else {
            throw ValidationError("Pass at least one --url; it names the destination to stream to.")
        }
        // Only the URL's shape is checked here, before plug-ins load; whether
        // an output serves its scheme is checked at the start of the run,
        // against the output registry (`checkDestinationSchemes`).
        for value in url {
            guard URL(string: value)?.scheme != nil else {
                throw ValidationError("The --url value is not a valid URL: '\(value)'.")
            }
        }
        let keySources = [!key.isEmpty, !keyEnv.isEmpty, keyStdin].count(where: { $0 })
        guard keySources <= 1 else {
            throw ValidationError("Pass at most one of --key, --key-env, and --key-stdin.")
        }
        // Keys pair with destinations by position, so an unequal count is
        // rejected rather than silently shifting a key onto the wrong
        // destination — the one mistake positional pairing invites.
        try validateKeyPairing(count: key.count, flag: "--key")
        try validateKeyPairing(count: keyEnv.count, flag: "--key-env")
        for name in keyEnv {
            guard let value = ProcessInfo.processInfo.environment[name], !value.isEmpty else {
                throw ValidationError("The --key-env variable '\(name)' is not set (or is empty).")
            }
        }
        // Standard input carries one value, so it cannot key a fan-out.
        guard !(keyStdin && url.count > 1) else {
            throw ValidationError(
                "--key-stdin supplies one key, so it cannot serve \(url.count) destinations; "
                    + "pass --key-env once per --url instead."
            )
        }
        guard !(noVideo && noAudio) else {
            throw ValidationError("--no-video and --no-audio together leave nothing to stream.")
        }
        if noVideo {
            guard camera == nil, videoGenerator == nil else {
                throw ValidationError("--no-video conflicts with --camera and --video-generator.")
            }
        }
        if noAudio {
            guard mic == nil, audioGenerator == nil else {
                throw ValidationError("--no-audio conflicts with --mic and --audio-generator.")
            }
        }
        guard !(camera != nil && videoGenerator != nil) else {
            throw ValidationError("Pass either --camera or --video-generator, not both.")
        }
        guard !(mic != nil && audioGenerator != nil) else {
            throw ValidationError("Pass either --mic or --audio-generator, not both.")
        }
        guard resolution.isEven else {
            throw ValidationError(
                "The --resolution dimensions must be even (4:2:0 delivery requires it): '\(resolution)'."
            )
        }
        guard fps > 0 else { throw ValidationError("--fps must be positive.") }
        guard keyframeInterval > 0 else { throw ValidationError("--keyframe-interval must be positive.") }
        guard audioSamplerate > 0 else { throw ValidationError("--audio-samplerate must be positive.") }
        guard reconnect >= 0 else { throw ValidationError("--reconnect cannot be negative.") }
        guard reconnectDelay >= 0 else { throw ValidationError("--reconnect-delay cannot be negative.") }
        guard statsInterval >= 0 else { throw ValidationError("--stats-interval cannot be negative.") }
        if let record {
            let ext = URL(filePath: record).pathExtension.lowercased()
            guard ["mov", "mp4"].contains(ext) else {
                throw ValidationError(
                    "--record path must end in .mov or .mp4: '\(record)'."
                )
            }
        }
        if let duration {
            guard duration > 0 else { throw ValidationError("--duration must be positive.") }
        }
        guard !(verbose && quiet) else {
            throw ValidationError("--verbose and --quiet conflict.")
        }
    }

    /// Checks that a repeatable key flag was given either not at all or once
    /// per `--url`.
    ///
    /// - Parameters:
    ///   - count: How many times the flag was given.
    ///   - flag: The flag's name, for the message.
    /// - Throws: `ValidationError` naming both counts when they disagree.
    private func validateKeyPairing(count: Int, flag: String) throws {
        guard count > 0, count != url.count else { return }
        throw ValidationError(
            "\(flag) was given \(count) time(s) but --url \(url.count) time(s); pass one \(flag) per "
                + "--url, in the same order, or none at all."
        )
    }

    /// The validated option surface as a plan request.
    var request: StreamRequest {
        var request = StreamRequest(urls: url)
        if !key.isEmpty {
            request.keySource = .option
        } else if !keyEnv.isEmpty {
            request.keySource = .environment
        } else if keyStdin {
            request.keySource = .stdin
        }
        request.camera = camera
        request.mic = mic
        request.noVideo = noVideo
        request.noAudio = noAudio
        request.videoGenerator = videoGenerator
        request.audioGenerator = audioGenerator
        request.resolution = resolution
        request.fps = fps
        request.videoCodec = videoCodec
        request.videoBitrate = videoBitrate
        request.keyframeInterval = keyframeInterval
        request.audioCodec = audioCodec
        request.audioBitrate = audioBitrate
        request.audioSamplerate = audioSamplerate
        request.reconnect = reconnect
        request.reconnectDelay = reconnectDelay
        request.record = record
        request.duration = duration
        request.statsInterval = statsInterval
        request.logFile = logFile
        return request
    }

    func run() async throws {
        let eventBus = EventBus()
        // Human mode keeps the console to errors (the plan on stdout is the
        // command result); --json emits the standard event stream; --verbose
        // opens every group, --quiet narrows to errors in both modes.
        let consoleGroups: Set<EventGroup> =
            if quiet {
                [.error]
            } else if verbose {
                Set(EventGroup.allCases)
            } else if json {
                ConsoleSink.defaultGroups
            } else {
                [.error]
            }
        let consoleTask = eventBus.attach(ConsoleSink(mode: json ? .json : .human, groups: consoleGroups))
        // The system of record, attached for every run: macOS does not copy
        // it to a terminal, so nothing prints twice (see EVENTS.md, "OSLog
        // sink").
        let osLogTask = eventBus.attach(OSLogSink())
        let fileTask = logFile.map { eventBus.attach(FileSink(path: $0)) }

        /// Drains every sink so no buffered event is lost before exit.
        func drainSinks() async {
            eventBus.shutdown()
            await consoleTask.value
            await osLogTask.value
            if let fileTask {
                await fileTask.value
            }
        }

        let registry = InputRegistry(eventBus: eventBus)
        let outputs = OutputRegistry()
        let clock = HostClock()
        let context = PlugInContext(
            eventBus: eventBus,
            clock: clock,
            inputs: registry,
            outputs: outputs,
            effects: EffectRegistry(),
            tools: ToolRegistry()
        )
        await PlugInLoader().activate(
            [AVFoundationCapturePlugIn(), GeneratorPlugIn(), HaishinKitOutputPlugIn(), RecordingPlugIn()],
            thenBundlesFrom: plugIns.bundleLoader(for: "stream"),
            in: context
        )

        do {
            try await checkDestinationSchemes(against: outputs)
            let plan = try await StreamPlan.resolve(
                request: request,
                registry: registry,
                defaults: .system
            )
            if dryRun {
                eventBus.event("stream.plan", domain: .session, params: plan.eventParams)
                for params in plan.destinationEventParams {
                    eventBus.event("stream.plan.destination", domain: .session, params: params)
                }
                if !json {
                    print(plan.humanDescription)
                }
                await drainSinks()
                return
            }
            let outcome = try await goLive(
                plan: plan,
                registry: registry,
                outputs: outputs,
                clock: clock,
                eventBus: eventBus
            )
            if outcome == .connectionLost {
                eventBus.error(
                    "stream.connection",
                    domain: .output,
                    params: [
                        "identifier": .string(ErrorIdentifier.connectionLost.rawValue),
                        // With more than one destination this is the *last*
                        // live one going down — earlier legs were reported as
                        // they died and did not end the run.
                        "message": .string(
                            url.count > 1
                                ? "Every destination was lost and not recovered within \(reconnect) reconnect "
                                    + "attempts each; the last one has now gone."
                                : "The connection was lost and not recovered within \(reconnect) reconnect attempts."
                        ),
                    ]
                )
                await drainSinks()
                throw ExitCode(ErrorIdentifier.connectionLost.exitCode)
            }
            await drainSinks()
        } catch let exitCode as ExitCode {
            throw exitCode
        } catch {
            let identifier = Self.identifier(for: error)
            let (name, domain) = Self.errorEvent(for: error)
            eventBus.error(
                name,
                domain: domain,
                params: [
                    "identifier": .string(identifier.rawValue),
                    "message": .string(String(describing: error)),
                ]
            )
            await drainSinks()
            throw ExitCode(identifier.exitCode)
        }
    }

    /// Connects and streams until stopped: builds the destination legs and
    /// the session from the resolved plan, wires Ctrl-C / SIGTERM to a clean
    /// stop, and returns why the session ended.
    private func goLive(
        plan: StreamPlan,
        registry: InputRegistry,
        outputs: OutputRegistry,
        clock: HostClock,
        eventBus: EventBus
    ) async throws -> StreamSession.Outcome {
        let configuration = streamConfiguration
        let legs = try await makeDestinationLegs(outputs: outputs, configuration: configuration)

        var videoInput: (any Input)?
        if let video = plan.video {
            videoInput = await registry.input(withID: InputID(rawValue: video.id))
        }
        var audioInput: (any Input)?
        if let audio = plan.audio {
            audioInput = await registry.input(withID: InputID(rawValue: audio.id))
        }

        // Recording is an independent second sink: resolved by the --record
        // path's file extension against the same output registry, created
        // from the same program compression settings (CLI.md, "Recording and
        // control").
        let (recordingService, recordingFile) = try await makeRecording(
            outputs: outputs,
            configuration: configuration
        )
        let session = StreamSession(
            videoInput: videoInput,
            audioInput: audioInput,
            destinations: legs,
            configuration: configuration,
            policy: StreamSession.Policy(
                reconnectAttempts: reconnect,
                reconnectDelaySeconds: reconnectDelay,
                statsIntervalSeconds: statsInterval,
                durationSeconds: duration
            ),
            clock: clock,
            eventBus: eventBus,
            recording: recordingService,
            recordingFile: recordingFile,
            // A stream left running must not be paused by the Mac idling to
            // sleep (CLOCK.md, "System sleep and App Nap").
            keepAwake: ProcessActivityKeepAwake()
        )

        // Ctrl-C / SIGTERM is a clean stop: flush compression, close the
        // connection, exit 0 (CLI.md exit codes).
        let signalTask = Task {
            await TerminationSignal.wait()
            await session.stop()
        }
        defer { signalTask.cancel() }
        return try await session.run()
    }

    /// Refuses a `--url` whose scheme no registered output serves, before
    /// anything is resolved or started, so a dry run refuses it too.
    ///
    /// The check runs here rather than in `validate()`, which runs before
    /// plug-ins load, because the schemes a run accepts are the ones the
    /// loaded outputs serve: a plug-in's (`ndi`) as well as the built-in
    /// `rtmp`, `rtmps`, and `srt` (PLUGINS.md, Decision 62).
    ///
    /// - Parameter outputs: The output registry, after plug-ins loaded.
    /// - Throws: ``StreamingServiceError/unsupportedDestination(_:)`` naming
    ///   the schemes that are served.
    private func checkDestinationSchemes(against outputs: OutputRegistry) async throws {
        for value in url {
            guard let scheme = URL(string: value)?.scheme?.lowercased() else {
                throw StreamingServiceError.unsupportedDestination("The --url value is not a valid URL: '\(value)'.")
            }
            guard await outputs.provider(forScheme: scheme) != nil else {
                throw StreamingServiceError.unsupportedDestination(await outputs.unservedSchemeMessage(for: scheme))
            }
        }
    }

    /// Builds one destination leg per `--url`, each with its own streaming
    /// service and its own stream key.
    ///
    /// Every leg's URL scheme resolves independently against the one output
    /// registry, so a run can mix transports (an RTMP destination beside an
    /// SRT one) — each leg simply gets the provider its own scheme names. The
    /// keys are read only here, at connect time, and only ever handed to a
    /// destination: never an event param, never printed.
    ///
    /// - Parameters:
    ///   - outputs: The output registry destination schemes resolve against.
    ///   - configuration: The program compression settings every leg encodes
    ///     with (per-destination settings are a later iteration).
    /// - Returns: The legs, in `--url` order.
    /// - Throws: ``StreamingServiceError/unsupportedDestination(_:)`` when a
    ///   URL resolves to no provider, or ``StreamKeyError`` when a key source
    ///   yields nothing.
    private func makeDestinationLegs(
        outputs: OutputRegistry,
        configuration: StreamConfiguration
    ) async throws -> [StreamSession.DestinationLeg] {
        var legs: [StreamSession.DestinationLeg] = []
        for (index, value) in url.enumerated() {
            // The URL parsed at validation; the scheme resolves the provider.
            guard let destinationURL = URL(string: value), let scheme = destinationURL.scheme?.lowercased()
            else {
                throw StreamingServiceError.unsupportedDestination("The --url value is not a valid URL: '\(value)'.")
            }
            guard let provider = await outputs.provider(forScheme: scheme) else {
                throw StreamingServiceError.unsupportedDestination(await outputs.unservedSchemeMessage(for: scheme))
            }
            // Keys pair with URLs by position; validation already guaranteed
            // the counts match, so an absent entry means no key was given.
            let streamKey = try StreamKey.read(
                option: index < key.count ? key[index] : nil,
                environmentVariable: index < keyEnv.count ? keyEnv[index] : nil,
                stdin: keyStdin
            )
            legs.append(
                StreamSession.DestinationLeg(
                    id: StreamPlan.destinationID(at: index),
                    destination: Destination(url: destinationURL, streamKey: streamKey),
                    service: provider.makeStreamingService(configuration: configuration)
                )
            )
        }
        return legs
    }

    /// Resolves the `--record` target to a recording sink, or `(nil, nil)`
    /// when recording was not requested.
    ///
    /// Resolves the file extension against the output registry — the same
    /// registry the streaming provider came from — so recording is a plug-in
    /// like everything else. Throws ``RecordingServiceError`` if no recording
    /// output serves the extension (mapped to `recordingFailed`).
    private func makeRecording(
        outputs: OutputRegistry,
        configuration: StreamConfiguration
    ) async throws -> (service: (any RecordingService)?, file: RecordingFile?) {
        guard let record else { return (nil, nil) }
        let url = URL(filePath: record)
        let ext = url.pathExtension.lowercased()
        guard let recordingProvider = await outputs.recordingProvider(forFileExtension: ext) else {
            throw RecordingServiceError.unwritableDestination(
                "No recording output serves '.\(ext)' files; record to a .mov or .mp4 path."
            )
        }
        let container: RecordingFile.Container = ext == "mp4" ? .mp4 : .mov
        let file = RecordingFile(url: url, container: container)
        return (recordingProvider.makeRecordingService(configuration: configuration), file)
    }

    /// The session's stream configuration from the validated options. The
    /// track topology (`--no-video`/`--no-audio`) is carried so the
    /// recording sink opens only the tracks the program has.
    private var streamConfiguration: StreamConfiguration {
        StreamConfiguration(
            width: resolution.width,
            height: resolution.height,
            frameRate: fps,
            videoCodec: videoCodec == .hevc ? .hevc : .h264,
            videoBitsPerSecond: videoBitrate.bitsPerSecond,
            keyframeInterval: keyframeInterval,
            audioCodec: .aac,
            audioBitsPerSecond: audioBitrate.bitsPerSecond,
            audioSampleRate: audioSamplerate,
            includesVideo: !noVideo,
            includesAudio: !noAudio
        )
    }

    /// The stable error identifier for a stream failure.
    private static func identifier(for error: any Error) -> ErrorIdentifier {
        switch error {
        case let selectorError as InputSelectorError:
            return selectorError.identifier
        case let planError as StreamPlanError:
            return planError.identifier
        case let captureError as CaptureInputError:
            return captureError.identifier
        case let serviceError as StreamingServiceError:
            return serviceError.identifier
        case let recordingError as RecordingServiceError:
            return recordingError.identifier
        case let keyError as StreamKeyError:
            return keyError.identifier
        default:
            return .pipelineError
        }
    }

    /// The event name and domain a stream failure reports under: input
    /// and authorization problems belong to capture, everything at or
    /// past the connection belongs to output.
    private static func errorEvent(for error: any Error) -> (name: String, domain: EventDomain) {
        switch error {
        case is InputSelectorError, is StreamPlanError:
            return ("input.resolve", .capture)
        case is CaptureInputError:
            return ("input.start", .capture)
        case is RecordingServiceError:
            return ("recording.start", .output)
        default:
            return ("stream.start", .output)
        }
    }
}

extension ErrorIdentifier {
    /// The exit code carrying this identifier's meaning to shells (the
    /// CLI.md "Error identifiers" registry, code column).
    var exitCode: Int32 {
        switch self {
        case .invalidArgument: return 64
        case .inputNotFound, .inputAmbiguous, .authorizationDenied: return 69
        case .connectionFailed, .connectionLost: return 75
        case .recordingFailed, .pipelineError: return 70
        default: return 70
        }
    }
}
