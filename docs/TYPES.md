# Tingra Types

Every public type in the Tingra monorepo, package by package, each on one line
of at most 80 characters, name included, saying what it is. It is an index, not
an API reference: the authoritative documentation for a type is its `///` doc
comment in the source, and the design behind each piece is in
[ARCHITECTURE.md](ARCHITECTURE.md).

[README.md](../README.md) gives each package and app one line; here each one's
section opens with what it is and why it exists, then lists what is *in* it.
The order matches the README's, and the two are updated together — a type
added, renamed, or removed lands here in the same change as the code.

Apps expose no public API beyond their entry point, so their entries list the
internal surface a reader needs to navigate the target instead.

## `packages/TingraEventBus`

The zero-dependency event bus: the structured event spine every part of the
engine and every plug-in reports through (see [EVENTS.md](EVENTS.md)).
A dynamic library built with Library Evolution, like `TingraPlugInKit`, since
the kit re-exposes it to every plug-in.

- `EventBus` — publishes structured events to the sinks subscribed to it.
- `EventBusEvent` — one event: date, group, domain, name, params, call site.
- `EventGroup` — the closed routing axis: what kind of event it is.
- `EventDomain` — the open attribution axis: which area emitted the event.
- `EventValue` — a scalar event param value, encoded as bare JSON.
- `EventSink` — the protocol every sink subscribing to the bus conforms to.

## `packages/TingraPlugInKit`

The plug-in protocol package: the stability contract first- and third-party
plug-ins build against, importable without the engine (see
[ARCHITECTURE.md](ARCHITECTURE.md), "Plug-in API stability and versioning").
Every registration — input, effect, streaming or recording output — declares
its adjustable settings as `Parameter`s through one `ParameterDescribing`
protocol, so the app draws a native settings pane for a plug-in that shipped
no UI ([PLUGINS.md](PLUGINS.md), Decision 15). A dynamic library built
with Library Evolution (Decision 22): a third party's host-tier plug-in, a
`*.tingraplugin` bundle whose principal class is a `BundledPlugIn`, binds to
the one copy the running engine loaded, and keeps loading in a newer Tingra.
Third parties build against it, and the event bus beside it, as binaries:
`scripts/release-sdk.sh` publishes the two as `TingraPlugInSDK`, a Swift
package of arm64 XCFrameworks in the public `larryaasen/tingra-plug-in-sdk`
repo, under one version, `PlugInKitVersion.current` (Decisions 28 and 37;
[packaging/README.md](../packaging/README.md), "The plug-in SDK").

- `Input` — the protocol for anything producing video or audio frames.
- `InputID` — the stable identifier for an input.
- `InputKind` — provenance: a device, a feed, a generator, or media.
- `InputTally` — an input's tally: program, preview, or unlit.
- `InputMedia` — the media an input produces: video, audio, both, or neither.
- `InputRegistering` — the registration seam where input plug-ins attach.
- `CapturedFrame` — one GPU-resident video frame with its master-clock time.
- `CapturedAudio` — one captured audio buffer with its host-time PTS.
- `ErrorIdentifier` — the stable, append-only identifiers error events carry.
- `StreamingService` — the output seam: connect, append program media, stop.
- `StreamingServiceProvider` — a factory of services, keyed by URL scheme.
- `DestinationTemplate` — a well-known service a new destination starts from.
- `StreamingServiceEvent` — a connection event reported after a start.
- `StreamingServiceError` — the errors `StreamingService.start(to:)` throws.
- `StreamingStatistics` — a snapshot of a service's delivery counters.
- `StreamConfiguration` — the compression and program settings of a stream.
- `StreamConfiguration.VideoCodec` — the video codecs a stream compresses with.
- `StreamConfiguration.AudioCodec` — the audio codecs a stream compresses with.
- `OutputID` — the stable identifier for a registered output.
- `OutputRegistering` — the registration seam where output plug-ins attach.
- `Destination` — a streaming target: URL, optional stream key, parameters.
- `RecordingService` — the recording seam: open a file, append, finalize.
- `RecordingServiceProvider` — a factory of services, keyed by file extension.
- `RecordingServiceEvent` — a recording event reported after a start.
- `RecordingServiceError` — the errors `RecordingService.start(to:)` throws.
- `RecordingFile` — where a recording is written: file URL and container.
- `RecordingFile.Container` — the container a recording is muxed into.
- `EffectID` — the stable identifier for a registered audio or video effect.
- `EffectConfiguration` — one effect as persisted: its id and parameters.
- `ParameterDescribing` — declares the `parameters` a registration exposes.
- `Parameter` — a plug-in's declared setting: number, color, toggle, choice.
- `Parameter.Kind` — the value a parameter takes, and so its control.
- `Parameter.Choice` — one named option of a choice parameter.
- `Parameter.Scale` — how a control maps its travel onto the range.
- `ParameterColor` — a color parameter's value: sRGB components and alpha.
- `ParameterScale` — the pure mapping between a value and slider travel.
- `EffectParameter` — the deprecated alias of `Parameter`.
- `EffectColor` — the deprecated alias of `ParameterColor`.
- `AudioEffect` — one audio processing step in a channel strip's chain.
- `AudioEffectProvider` — registers an audio effect and makes its instances.
- `VideoEffect` — one video processing step in a layer's chain.
- `VideoEffectProvider` — registers a video effect and makes its instances.
- `EffectRegistering` — the registration seam where effect plug-ins attach.
- `IdentifiedError` — an error that maps to a stable `ErrorIdentifier`.
- `Tool` — the MCP tool seam: a control the engine exposes to agents.
- `ToolError` — a structured tool error keyed by `ErrorIdentifier`.
- `Resource` — the MCP resource seam: an observable `tingra://` document.
- `ToolRegistering` — the registration seam where tool plug-ins attach.
- `JSONValue` — an arbitrary JSON value, the tool seam's currency; `@frozen`.
- `EngineClock` — the master clock seam: current time and the tick stream.
- `LateTickPolicy` — what a late tick stream delivers: `skip` or `catchUp`.
- `PlugIn` — what every plug-in conforms to: identity, activation, settings.
- `BundledPlugIn` — a `PlugIn` shipped as a bundle's principal class.
- `PlugInKitVersion` — the kit's SemVer, checked before a bundle's code loads.
- `PlugInID` — a plug-in's stable reverse-DNS identifier and event domain.
- `PlugInAttribution` — a notice a plug-in asks the host to show, with a link.
- `MediaProviderID` — the stable identifier for a media input provider.
- `MediaInputProvider` — a plug-in's factory of inputs that play media files.
- `MediaRegistering` — the registration seam where media plug-ins attach.
- `MediaRegisteringError` — thrown when a host has no media registry.
- `UnavailableMediaRegistry` — the default media seam; throws on register.
- `MonitorOverlayID` — the stable identifier for a registered monitor overlay.
- `MonitorOverlayStage` — whether an overlay changes the picture or draws over.
- `MonitorOverlayContext` — the monitor, tally, and geometry of one draw.
- `MonitorOverlayContext.Monitor` — which monitor draws.
- `MonitorOverlayContext.Tally` — the monitor's tally: program, preview, unlit.
- `MonitorOverlayContext.AudioLevel` — one channel's peak and RMS for meters.
- `MonitorOverlay` — something a monitor draws for the operator, never on air.
- `MonitorOverlayProvider` — registers a monitor overlay and makes instances.
- `MonitorOverlayRegistering` — the seam where monitor overlay plug-ins attach.
- `DiscardingMonitorOverlayRegistry` — the default overlay seam; keeps nothing.
- `PlugInContext` — what a plug-in gets at activation: bus, clock, seams.

## `packages/TingraHost`

The host/core package: plug-in loading, registries, frame transport,
session/state, secure storage, the operator's destination store, and
authorization — the minimal core that is not a plug-in (see
[ARCHITECTURE.md](ARCHITECTURE.md), "Engine model: host and plug-ins").
Plug-in loading includes the external bundle loader: every front end loads
the `*.tingraplugin` bundles in `~/Library/Application Support/Tingra/Plug-ins`
and `/Library/Application Support/Tingra/Plug-ins` after its compiled-in
plug-ins, checking each bundle's declared id, kit version, and signature
before any of its code runs ([PLUGINS.md](PLUGINS.md), "The bundle
loader: the design"). The loader also keeps a bundle out when the operator
turned it off in `plug-ins.json`, when it took a process down while loading
(a marker names the bundle each process is loading, and the next launch
turns that build off), and for the whole launch in safe mode, entered with
Shift as the app opens, by the app's offer after a crash, or with
`--safe-mode` (PLUGINS.md, Decisions 31–34).

- `AppVersion` — an app bundle's version and build, as About prints it.
- `LaunchArguments` — whether an app's command line asks for the version.
- `HostClock` — the production `EngineClock` over the host time clock.
- `KeepAwake` — the seam a session holds the Mac and the process awake by.
- `KeepAwakeHold` — one hold taken through `KeepAwake`, released once.
- `ProcessActivityKeepAwake` — the `ProcessInfo`-backed `KeepAwake`.
- `InputRegistry` — the actor that holds registered inputs and resolves them.
- `InputRegistryError` — registry errors, such as a duplicate input id.
- `InputSelectorError` — selector resolution errors: `notFound`, `ambiguous`.
- `PlugInLoader` — activates compiled-in and bundled plug-ins, reporting each.
- `PlugInActivation` — what a launch activated, with the bundle scan.
- `PlugInLoadReport` — each host-tier plug-in a launch met, with its state.
- `PlugInLoadReport.Entry` — one plug-in in the report: id, state, reason.
- `PlugInLoadReport.Entry.Attribution` — a plug-in's notice, as text and URL.
- `PlugInBundleLoader` — scans, admits, and loads `*.tingraplugin` bundles.
- `PlugInBundle` — a loaded bundle: its plug-in instance and directory.
- `PlugInBundleScan` — one scan's result: found, loaded, problems, skipped.
- `FoundPlugInBundle` — one bundle a scan met, with its declared info.
- `PlugInBundleSkip` — an admitted bundle that was not loaded, and why.
- `PlugInBundleSkip.Reason` — why a bundle was skipped, as a stable string.
- `PlugInSafeModeTrigger` — why a launch is in safe mode.
- `PlugInEnablement` — which bundles are off: the `plug-ins.json` document.
- `CrashedPlugInBundle` — one recorded crash of a bundle while it loaded.
- `PlugInEnablementStore` — reads and writes `plug-ins.json` atomically.
- `PlugInEnablementStoreError` — the file is `unreadable` or `unwritable`.
- `PlugInLoadGuard` — the per-process markers that catch a load crash.
- `PlugInLoadMarker` — names the bundle a process is loading right now.
- `ProcessIdentity` — a process id paired with the kernel's start time.
- `PlugInBundleProblem` — a bundle refusal or defect, with a stable reason.
- `PlugInBundleProblem.Reason` — the stable refusal and defect reasons.
- `PlugInBundleInfo` — what a bundle's Info.plist declares about itself.
- `PlugInBundleOpening` — the seam that reads and loads a bundle on disk.
- `FoundationPlugInBundleOpener` — the production opener, over `Bundle`.
- `CodeSignatureChecking` — the seam that admits a bundle's signature.
- `CodeSignatureVerdict` — `valid`, `unsigned`, or `notNotarized`.
- `StaticCodeSignatureChecker` — the production checker, over Security.
- `AuthorizationPermission` — a camera, microphone, or screen recording grant.
- `AuthorizationStatus` — `notDetermined`, `granted`, `denied`, `restricted`.
- `AuthorizationChecking` — the seam that reads, requests, and resets grants.
- `AuthorizationError` — a recoverable error from resetting a grant.
- `SystemAuthorization` — the production checker over AVFoundation and TCC.
- `OSLogSink` — the sink routing every event to OSLog, params private.
- `LogLineFormatter` — the one human log line format every text sink shares.
- `LogSession` — the four-digit cold-start id stamped into every log line.
- `FileSink` — the sink appending human log lines to a file.
- `LogFile` — locates the app's log file; sizes, snapshots, clears, reads.
- `LogFileError` — a snapshot asked of an empty or missing log.
- `LogFileChunk` — one read of log lines and the offset they begin at.
- `LogLevel` — the word a log line begins with: `INFO`, `DEBUG`, `ERROR`.
- `LogEntry` — one log line read back, with its parsed parts.
- `OutputRegistry` — the actor holding streaming and recording providers.
- `OutputRegistryError` — registry errors, such as a scheme already served.
- `MediaRegistry` — the actor resolving a media file to a provider's input.
- `MediaRegistryError` — registry errors, such as a file no provider opens.
- `EffectRegistry` — the actor holding audio and video effect providers.
- `EffectRegistryError` — an effect id that is already registered.
- `MonitorOverlayRegistry` — the actor holding monitor overlay providers.
- `MonitorOverlayRegistryError` — a monitor overlay id already registered.
- `ProgramPacer` — tick-paced latest-wins video pacing for a single input.
- `StreamSession` — one live stream fanned out to N destination legs.
- `StreamSession.VideoSource` — the session's video: an input or the program.
- `StreamSession.AudioSource` — the session's audio: an input or the mix.
- `StreamSession.LegStatistics` — one leg's counters at one reading.
- `StreamSession.DestinationLeg` — one leg: its id, destination, and service.
- `StreamSession.Policy` — the reconnect, statistics, and duration knobs.
- `StreamSession.Outcome` — why a session that was live ended.
- `SecureStorage` — the host's secret store seam, where stream keys live.
- `KeychainSecureStorage` — the data-protection Keychain `SecureStorage`.
- `SecureStorageError` — a recoverable, secret-free secure storage error.
- `DestinationStore` — the operator's saved destinations and their keys.
- `DestinationID` — a saved destination's stable identity.
- `StoredDestination` — a saved destination's key-free record.
- `DestinationStoreError` — a recoverable, secret-free store error.
- `StreamHistory` — the streamed sessions and which is on air, as a value.
- `StreamHistoryEntry` — one streamed session: number, times, and format.
- `StreamHistoryEndReason` — `stopped`, `connectionLost`, or `appQuit`.
- `StreamHistorySummary` — the session count and the total time on air.
- `StreamHistoryStore` — reads and writes `stream-history.json`.
- `CameraPreset` — one saved camera's control values, under a name.
- `CameraPresets` — the camera presets and the default, as a value.
- `CameraPresetStore` — reads and writes `camera-presets.json`.
- `ToolRegistry` — the actor holding the MCP tools plug-ins register.
- `ToolRegistryError` — a tool name that is already registered.
- `ResourceRegistry` — the actor holding the engine's MCP resources.
- `ResourceRegistryError` — a resource URI that is already registered.
- `StatusSink` — retains the latest status events and re-broadcasts them.

## `packages/TingraCapturePlugIns`

The first party capture plug-ins: camera, microphone, and display discovery and
capture, capture of a single window the operator chooses, and the device
connection/disconnection events on the bus. AVFoundation,
Core Audio, and ScreenCaptureKit are imported only inside this package, behind
the `Input` seam. A USB webcam's picture controls — brightness, white balance,
exposure, focus, zoom — reach it through `TingraUVC` and surface as the camera
input's parameters (see [UVC.md](UVC.md)). One running application's sound
reaches it through `TingraApplicationAudio` and becomes an audio-only
application input, kept off the Mac's speakers while it is captured
(ARCHITECTURE.md, "Application audio").

- `AVFoundationCapturePlugIn` — contributes cameras and microphones as inputs.
- `ScreenCaptureKitCapturePlugIn` — contributes the Mac's displays as inputs.
- `DisplayChange` — one display connecting or disconnecting.
- `DisplayEventReporter` — turns display reconfigurations into device events.
- `DisplayInput` — one display behind the `Input` seam.
- `DisplayCapture` — one running display capture, injected for tests.
- `DisplayCaptureEnd` — why a display capture ended on its own.
- `DisplayCaptureStarter` — the function that starts a display capture.
- `DisplayPower` — observes display sleep and wake from `NSWorkspace`.
- `DisplayPowerEvent` — a display sleep or wake.
- `SystemDefaultInputs` — the system default camera and microphone ids.
- `PrivateAggregateDevice` — keeps macOS's private aggregates out of inputs.
- `CaptureInputError` — the errors a capture input throws when it starts.
- `WindowInputProvider` — lists the open windows and makes an input of one.
- `WindowListingError` — why the open windows could not be listed.
- `WindowTarget` — the description a window capture looks for.
- `CaptureWindow` — one window that can be captured now, as a picker lists it.
- `WindowInput` — one window behind the `Input` seam.
- `WindowCapture` — one running window capture, injected for tests.
- `ApplicationAudioProvider` — lists applications with audio; makes an input.
- `CaptureApplication` — one running application with audio, as a picker lists.
- `ApplicationListingError` — why the running applications could not be listed.
- `ApplicationAudioInput` — one application's sound behind the `Input` seam.
- `ApplicationCapture` — one running application tap, injected for tests.

## `packages/TingraUVC`

A general-purpose USB Video Class control library for the Mac, the Swift
counterpart of the Dart [`uvc`](https://pub.dev/packages/uvc) package: it lists
the connected UVC cameras and reads and sets their standard controls through
Apple's `IOUSBHost` — no libusb, no driver, no vendor SDK, and no TCC prompt.
Standalone on purpose: it depends on no other Tingra package, so any Mac app can
import it, and every byte to the camera crosses one `UVCTransport` seam, so it is
unit tested without a camera (see [UVC.md](UVC.md)).

- `UVCDevice` — a connected UVC camera, as the I/O Registry lists it.
- `UVCCamera` — a described camera: the controls its descriptors advertise.
- `UVCControl` — one control: range, step, and default; reads and sets it.
- `UVCControlKind` — the catalog of standard UVC controls the package knows.
- `UVCControlKind.Entity` — the entity a control lives in.
- `UVCControlKind.Style` — whether a control is a range, a switch, or a bitmap.
- `UVCControlCapabilities` — a control's `GET_INFO` capability bits.
- `UVCAutoExposureMode` — the auto exposure mode bitmap.
- `UVCTransport` — the seam: opens a camera for the length of one exchange.
- `UVCConnection` — an open camera: reads descriptors and sends requests.
- `UVCRequest` — one class-specific control request to an entity.
- `UVCRequestCode` — a control request's code: `SET_CUR`, `GET_CUR`, ...
- `UVCError` — every UVC failure, each explaining its cause and fix.

## `packages/TingraApplicationAudio`

A general-purpose library for capturing one running application's sound on the
Mac through Core Audio process taps (macOS 14.2 and later), with no virtual audio
driver: it lists the applications that have an audio process, taps the processes
that belong to one of them — optionally muting the application on its own
speakers for as long as the tap is held — and hands back copies of its audio
stamped with host time. Standalone on purpose, like `TingraUVC`: it depends on no
other Tingra package, so any Mac app can import it, and `TingraCapturePlugIns`
imports it only behind the `Input` seam (ARCHITECTURE.md, "Application audio").

- `AudioProcess` — one process in Core Audio's process list.
- `AudioApplication` — a running application with audio, and its processes.
- `AudioApplication.BundleDescription` — a bundle's identifier and name.
- `ProcessTap` — a running process tap, read through a tap-only aggregate.
- `ApplicationAudioBuffer` — one callback's audio, copied, with its host time.
- `AudioProcessChanges` — changes to Core Audio's process list, as a stream.
- `ApplicationAudioError` — every failure, naming the Core Audio status.

## `packages/TingraGeneratorPlugIns`

The first party generator plug-ins — inputs that synthesize their content from
the injected clock, so they run anywhere with no camera, microphone, or TCC: the
permanent CI test surface.

- `GeneratorPlugIn` — contributes the built-in generators as inputs.
- `BarsGenerator` — SMPTE color bars with a burned-in time-of-day timecode.
- `AlignmentGenerator` — a crosshatch alignment pattern.
- `PlugeGenerator` — a PLUGE black-level calibration pattern.
- `PlugeStrictGenerator` — a stricter broadcast-style PLUGE pattern.
- `BlackGenerator` — full-frame opaque black as a selectable input.
- `ToneGenerator` — a test tone with frequency and level parameters.
- `TimeStampGenerator` — the date and time of day on a transparent frame.
- `TimerGenerator` — elapsed time counting up, on a transparent frame.
- `CountdownGenerator` — a countdown to a duration's end or a time of day.

## `packages/TingraComposition`

The composition engine library (roadmap steps 6–7): the tick-paced Metal/Core
Image compositor, the layer tree it renders, and the presets and shots it
switches among. A host-side library — not a plug-in, and not folded into the
minimal `TingraHost` — depending only on the protocol package and the event bus,
so it stays testable with a synthetic clock and a mock renderer (see
[ARCHITECTURE.md](ARCHITECTURE.md), "Composition").

- `Compositor` — the tick-paced engine rendering the program and preview.
- `MediaID` — a media item's stable identifier, and its input's `InputID`.
- `ProjectMedia` — one file added to a project as media: id, path, name.
- `ProjectWindow` — one window added to a project: a description to find.
- `ProjectApplication` — one application added to a project as audio input.
- `ProjectID` — the stable identifier of a project document.
- `Project` — the saved, versioned `Codable` document for a whole show.
- `MonitorOverlaySettings` — a project's monitor overlays and their values.
- `DestinationReference` — a project's use of one saved destination.
- `ProjectDestination` — superseded by `DestinationReference`; decode only.
- `ProjectDestinationID` — a destination's stable identity within a project.
- `Preset` — a named, persisted collection of shots and audio channels.
- `AudioChannel` — one channel strip as a preset persists it.
- `PresetID` — the stable identifier for a preset.
- `Shot` — a persisted composition: a layer tree over a background.
- `ShotOrigin` — whether a shot is `authored` or `automatic`.
- `ShotID` — the stable identifier for a shot.
- `Layer` — one input placed in a frame, with opacity and an effect chain.
- `BackgroundColor` — the straight RGBA color the layers composite over.
- `ProgramFormat` — the program's width, height, and frame rate.
- `Transition` — the move between shots: cut, dissolve, wipe, or shader.
- `WipeEdge` — the frame edge a wipe reveals the incoming shot from.
- `TransitionShader` — the built-in shader transitions: iris, diagonal, blinds.
- `ShotRenderer` — the seam between the compositor's ticks and the pixel work.
- `ShotRenderFailure` — why a renderer produced no frame for a tick.
- `VideoEffectFactory` — resolves a layer's persisted chain to live effects.
- `CoreImageShotRenderer` — the default, GPU-resident Core Image renderer.
- `VideoEffectChain` — one layer's live effect chain, applied in order.

## `packages/TingraAudio`

The audio engine library (roadmap step 7): the mixer, the audio surface of the
engine, combining every audio input into the program mix — one channel strip per
input. A host-side library beside `TingraComposition` on the same rule — not a
plug-in (audio effects and taps plug into it later), not folded into `TingraHost`,
depending only on the protocol package and the event bus, so it stays testable
with a synthetic clock and scripted inputs (see [ARCHITECTURE.md](ARCHITECTURE.md),
"The audio mixer").

- `AudioMixer` — the clock-paced mixer producing the stereo program mix.
- `ChannelStrip` — one input's slot in the mixer: level, pan, and mute.
- `MeterReading` — one strip's pre-fader peak and RMS over one mix block.
- `StereoMeterReading` — the master's post-fader reading, per channel.
- `MeterBlock` — one mix tick's readings: every strip and the master.
- `MixFormat` — the program mix's sample rate and block size.
- `AudioMonitor` — the monitor seam: the program mix played to a device.
- `AudioMonitorDevice` — one audio output device, by its Core Audio UID.
- `AudioMonitorError` — a monitor device that was not found or did not start.
- `AVAudioEngineMonitor` — the first-party `AudioMonitor`, over AVAudioEngine.

## `packages/TingraEffectPlugIns`

The first party effect plug-ins: the audio and video staples behind the
shared effect seam (see [ARCHITECTURE.md](ARCHITECTURE.md), "The effect
seam", "Audio effect chains", "Dynamics effects", "Per-layer video
effects"). Pure DSP and Core Image over the seam's native currencies, so the
package depends on the protocol package alone and is fully deterministic in
tests — no hardware, no TCC.

- `EffectPlugIn` — contributes the built-in audio and video effects.
- `GainEffectProvider` — registers the gain effect.
- `GainEffect` — a clean decibel trim on a channel strip.
- `HighPassEffectProvider` — registers the high-pass effect.
- `HighPassEffect` — a second-order Butterworth high-pass rumble filter.
- `LowPassEffectProvider` — registers the low-pass effect.
- `LowPassEffect` — a second-order Butterworth low-pass filter.
- `GateEffectProvider` — registers the gate effect.
- `GateEffect` — a noise gate with hysteresis and a hold time.
- `CompressorEffectProvider` — registers the compressor effect.
- `CompressorEffect` — a soft-knee compressor with makeup gain.
- `LimiterEffectProvider` — registers the limiter effect.
- `LimiterEffect` — a no-latency peak limiter holding a strip under a ceiling.
- `ColorAdjustEffectProvider` — registers the color adjust effect.
- `ColorAdjustEffect` — a layer's brightness, contrast, and saturation trim.
- `BlurEffectProvider` — registers the blur effect.
- `BlurEffect` — a layer's Gaussian blur.
- `FrameEffectProvider` — registers the Frame effect.
- `FrameEffect` — a layer's rounded corners and inside border.
- `CropEffectProvider` — registers the Crop effect.
- `CropEffect` — insets that show only part of a layer's input picture.

## `packages/TingraOutputPlugIns`

The first party streaming output plug-in: the HaishinKit-backed
`StreamingService` for RTMP/RTMPS and SRT destinations. HaishinKit (and its
Logboard logging façade, rerouted to OSLog) is imported only inside this
package, behind the `StreamingService` seam.

- `HaishinKitOutputPlugIn` — contributes the RTMP/RTMPS and SRT providers.
- `RTMPStreamingServiceProvider` — the provider for `rtmp://` and `rtmps://`.
- `HaishinKitStreamingService` — the RTMP/RTMPS service, over HaishinKit.
- `SRTStreamingServiceProvider` — the provider for `srt://` destinations.
- `SRTHaishinKitStreamingService` — the SRT service, over HaishinKit.
- `HaishinKitMediaConversion` — the conversions both services share.

## `packages/TingraRecordingPlugIns`

The first party local recording plug-in: the `AVAssetWriter`-backed
`RecordingService` writing the program to a local `.mov`/`.mp4`, independent of
streaming. AVFoundation is imported only inside this package (behind the
`RecordingService` seam), and it pulls in neither HaishinKit nor Logboard, so
`TingraOutputPlugIns` stays the sole HaishinKit importer.

- `RecordingPlugIn` — contributes the `.mov`/`.mp4` recording provider.
- `AVAssetWriterRecordingServiceProvider` — the `.mov`/`.mp4` provider.
- `AVAssetWriterRecordingService` — the recording service, over a writer.
- `RecordingCapacity` — how much recording time a volume still holds.
- `RecordingCapacityProbe` — how a service measures a volume, injected.

## `packages/TingraMediaPlugIns`

The first party media plug-in: file-backed content as inputs — still images
(ImageIO), video files (AVFoundation, the file's audio arriving as a channel
strip), audio files (AVFoundation again: MP3, AAC, WAV, and the rest of the
family, a channel strip with no picture), and text or Markdown documents
(Core Text) — each a `MediaInputProvider`
registered through the media seam, so a file the operator adds to a project
becomes an `Input` like any camera. Every further content type is one more
provider, first- or third-party; the package imports no third-party code.

- `MediaPlugIn` — contributes the image, movie, audio, and text providers.
- `MediaInputError` — the errors a media input throws from `start()`.
- `ImageMediaProvider` — the provider for every image type ImageIO reads.
- `ImageInput` — a still image as an input, decoded once and held.
- `MovieMediaProvider` — the provider for movie types AVFoundation reads.
- `MovieInput` — a looping video file as an input, paced by the clock.
- `AudioMediaProvider` — the provider for audio types AVFoundation reads.
- `AudioFileInput` — a looping audio file as an input: sound, no picture.
- `TextMediaProvider` — the provider for plain text and Markdown.
- `TextInput` — a text or Markdown document rendered once as an input.

## `packages/TingraMonitorPlugIns`

The first party monitor overlay plug-in: what the monitors draw for the
operator alone and never send to air. Picture overlays change the picture
(a horizontal flip, blue only, zebra stripes over highlights, alpha over a
checkerboard); guides draw over it (a tally border, the title-safe and
action-safe areas, 4:3, 1:1, and 9:16 crop guides, a center cross, center
lines, a rule-of-thirds grid, and VU meters). Each is a `MonitorOverlayProvider`
registered through the monitor overlay seam, so a third-party overlay is one
more plug-in. Core Image only, and linked by the
app alone, since nothing else draws a monitor (PLUGINS.md, Decisions 52–57).

- `MonitorPlugIn` — contributes the first-party monitor overlays.
- `FlipHorizontalOverlayProvider` — the picture mirrored left to right.
- `BlueOnlyOverlayProvider` — the picture's blue channel shown as grey.
- `ZebraOverlayProvider` — diagonal stripes over highlights at a set level.
- `ShowAlphaOverlayProvider` — the picture over a checkerboard.
- `VUMetersOverlayProvider` — a meter per audio channel up the right edge.
- `TallyBorderOverlayProvider` — the tally as a border round a bus monitor.
- `SafeAreaOverlayProvider` — the title-safe and action-safe outlines.
- `CropGuideOverlayProvider` — the 4:3, 1:1, and 9:16 crop guides.
- `CenterCrossOverlayProvider` — a small cross at the picture's center.
- `CenterLinesOverlayProvider` — center lines running edge to edge.
- `RuleOfThirdsOverlayProvider` — lines dividing the picture into thirds.

## `packages/TingraJSONRPC`

The JSON-RPC 2.0 layer on its own (see [PLUGINS.md](PLUGINS.md),
Decision 14): the wire types (`JSONRPCID`, `JSONRPCError`, `JSONRPCResponse`,
…), the shared message coder, the `MessageTransport` seam a session reads and
writes through, the in-memory transports tests run against, and
`XPCMessageTransport` — the transport an app-tier plug-in's ExtensionKit
connection carries, which can hand an `IOSurface` across beside a message
(`SurfaceMessageTransport`), the one value JSON cannot carry. Lifted out of `TingraMCP` on 2026-09-13 so an extension
can speak the same protocol the daemon does without linking the daemon or the
host; it depends on `TingraPlugInKit` for `JSONValue` alone and on nothing
third-party. `TingraMCP` re-exports it, so nothing that imports `TingraMCP`
changed.

- `JSONRPCID` — a request/response identifier: a string or an integer.
- `JSONRPCErrorCode` — the standard error codes plus `resourceNotFound`.
- `JSONRPCError` — the error object a response carries; a Swift `Error`.
- `JSONRPCIncoming` — a received request, notification, or response.
- `JSONRPCResponse` — an outgoing response: one of `result` or `error`.
- `JSONRPCNotification` — an outgoing method call with no id.
- `MessageCoder` — the one encoder/decoder configuration every peer shares.
- `MessageTransport` — the duplex, message-level channel under a session.
- `SurfaceMessage` — one message with the `IOSurface` attached to it.
- `SurfaceMessageTransport` — a transport that can carry an `IOSurface`.
- `InMemoryMessageTransport` — the test transport: no socket, no process.
- `LinkedMessageTransports` — two in-memory transports joined as a pair.
- `AsyncQueue` — a single-consumer async FIFO for blocking producers.
- `XPCMessageChannel` — the `@objc` protocol an `NSXPCConnection` carries.
- `XPCMessageTransport` — the `MessageTransport` over an `NSXPCConnection`.
- `XPCMessageTransport.End` — how a connection ended.
- `XPCMessageTransportError` — the connection offered no channel proxy.

## `packages/TingraMCP`

The MCP/Control service (see [MCP.md](MCP.md)): the hand-rolled MCP
JSON-RPC layer — tools and, since 2026-09-14, resources with subscriptions —
the engine daemon, the transparent stdio↔socket proxy, and the first-party
control tools that mirror the CLI surface. Speaks MCP verbatim on the wire but
takes no third-party dependency — the JSON-RPC framing is a few
hundred lines behind this seam rather than the official swift-sdk's
SwiftNIO/swift-log/eventsource stack.

Re-exports `TingraJSONRPC` (`@_exported import`), so `import TingraMCP` also
sees the types listed under that package.

- `Daemon` — the engine daemon serving MCP sessions on a Unix socket.
- `MCPSession` — one connection's MCP session: tools, resources, status.
- `SessionMethodHandler` — the seam for an endpoint's methods beyond MCP.
- `SessionNotifier` — how a method handler sends its peer a notification.
- `SessionRequestError` — errors from a request the session sent its peer.
- `StreamCoordinator` — owns the one active stream for the stream tools.
- `StreamDefaults` — the system default input identifiers, injected.
- `ControlToolsPlugIn` — registers the first-party control tools.
- `DaemonInfo` — the daemon's name and version, reported at `initialize`.
- `StdioSocketProxy` — the byte pipe behind `tingra-cli mcp`.
- `SocketLocation` — the per-user socket path and its directory setup.
- `LaunchAgent` — renders, installs, and removes the daemon's LaunchAgent.
- `LaunchAgentError` — an error installing or removing the LaunchAgent.
- `LaunchdSocket` — adopts the launchd-owned listening socket.
- `MCPProtocol` — the MCP method and notification names and version.

## `packages/TingraAppPlugInKit`

The extension side of the app tier (see [PLUGINS.md](PLUGINS.md), "The
model: two tiers, one plug-in"): what an app-tier plug-in links to add a pane,
a command, a settings pane, a window, or a status bar reading to Tingra.app
from its own sandboxed ExtensionKit process — or to be woken by a bus event it
names. It holds the `Codable`
descriptors, the activation conditions, and the `PlugInManifest` the app
reads from an extension's Info.plist before the extension runs, the
`TingraAppExtension` protocol an extension's `@main` type adopts (the kit owns
the scenes, the connections, and the MCP handshake), and `PlugInConnection`,
the extension's MCP client for calling the app's tools, filing events on the
app's bus, reading and writing its project- and app-scoped storage, and
following the app's meters and its program and preview video — the last as
the app's own `IOSurface`s, which `BusMonitorView` draws with no copy. It
imports ExtensionKit and SwiftUI — the one package in the engine family that
does, because it *is* the UI-side kit for extensions — and is linked only by
extensions and the app, never by the engine or the CLI. Deliberately no default
main-actor isolation: XPC delivers on the connection's own queue, so the
UI-facing types say `@MainActor` themselves.

- `PaneID` — a pane's identifier: the plug-in id and a name.
- `CommandID` — a command's identifier, unique within its plug-in.
- `StatusItemID` — a status item's identifier, unique within its plug-in.
- `SidebarPosition` — the sidebar a pane prefers: leading, trailing, bottom.
- `PaneDescriptor` — a pane a plug-in contributes to a sidebar.
- `ShortcutDescriptor` — a keyboard shortcut as a manifest declares it.
- `ShortcutDescriptor.Modifier` — a modifier key, named as in a manifest.
- `CommandPlacement` — where a command appears; today the plug-in's menu.
- `CommandDescriptor` — a command a plug-in contributes to the menus.
- `SettingsPaneDescriptor` — a pane a plug-in adds to the Settings window.
- `WindowDescriptor` — a window a plug-in contributes, opened by a command.
- `StatusItemDescriptor` — a status item a plug-in adds to the status bar.
- `MeterLevel` — one meter's linear peak and RMS over a window of the mix.
- `MeterLevels` — one `tingra/meters` notification: strips and master.
- `FrameBus` — a video bus a plug-in can follow: `program` or `preview`.
- `BusFrame` — one bus frame as a plug-in gets it: surface, bus, time.
- `BusMonitorView` — the ready-made bus monitor view for a plug-in's pane.
- `BusMonitorView.Coordinator` — follows one bus for the view's lifetime.
- `ActivationCondition` — a bus event that wakes the plug-in.
- `ActivationCondition.Qualifier` — the param key and value it requires.
- `ActivationConditionError` — a malformed activation condition.
- `PlugInManifest` — what a plug-in declares in its extension's Info.plist.
- `PlugInManifestError` — what is wrong with a manifest, naming the fix.
- `AppTierMethod` — the JSON-RPC method names the app tier adds to MCP.
- `AppTierMethod.EventParam` — the parameter keys of `event`.
- `AppTierMethod.StorageParam` — the keys of `storageGet` and `storageSet`.
- `AppTierMethod.SecretParam` — the keys of `secretsGet` and `secretsSet`.
- `AppTierMethod.StatusItemParam` — the parameter keys of `statusItemSet`.
- `AppTierMethod.MetersParam` — the parameter keys of `meters`.
- `AppTierMethod.FrameParam` — the keys of `frameNext` and `frame`.
- `AppTierMethod.CommandParam` — the parameter keys of `commandPerform`.
- `AppTierMethod.ActivationParam` — the parameter keys of `activation`.
- `StorageScope` — where a stored value lives: `project` or `application`.
- `PlugInConnection` — the extension's MCP client connection to the app.
- `PlugInConnection.CommandHandler` — performs a command the app forwarded.
- `PlugInConnection.ActivationHandler` — handles an activation condition met.
- `PlugInConnectionError` — what a connection call can get wrong.
- `DebouncedWriter` — coalesces a stream of values into one write per pause.
- `DebouncedWriter.Write` — the closure that performs the write.
- `PlugInRuntime` — the extension's observable view of its connections.
- `TingraAppExtension` — what a plug-in's `@main` type adopts.
- `PlugInCommandHandler` — the configuration accepting the app's connections.

## `apps/tingra-cli`

An executable, so it exposes no public types; its surface is its subcommands —
`devices`, `stream`, `probe`, `serve`, `mcp`, `plug-ins`, and `version` (see
[CLI.md](CLI.md) for each one's options, output, and exit codes).

It ships as the binary with the two kit
frameworks beside it in `Frameworks/` (`TingraEventBus.framework`,
`TingraPlugInKit.framework`), which Homebrew installs into `libexec`. The
release is built by `xcodebuild` so that plug-in bundles built in Xcode bind to
those frameworks (see [CLI.md](CLI.md), "Distribution").

- `PlugInOptions` — the options every plug-in-loading command shares.
- `PlugIns` — the `plug-ins` command: list, enable, and disable.
- `PlugInSwitch` — turns one bundle on or off in `plug-ins.json`.
- `DaemonEngine` — `serve`'s engine, assembled in one place.

## `apps/ingest-simulator`

The local RTMP/SRT ingest server used for integration testing (see
[SIMULATOR.md](SIMULATOR.md)): a pinned MediaMTX binary wrapped in
`sim.sh` (`start | stop | status | verify`) with key-validating paths
(`mediamtx.yml`, `keys.env`). Test-only — never linked into the product. The
streaming integration scenarios run against it via `scripts/integration-test.sh`.

No Swift target, so no types.

## `apps/tingra-app`

The assembled SwiftUI/AppKit app (phase 3), scaffolded at roadmap step 6: it
takes shape around the proven engine — a camera input and a display input
composited by `TingraComposition` and shown live in an on-screen `MTKView`, the
audio inputs mixed by `TingraAudio` into the program mix, and both streamed to
an RTMP(S) destination through the same `TingraOutputPlugIns` HaishinKit output
the CLI uses. A native Xcode project (`tingra-app.xcodeproj`, scheme
`tingra-app`, product `Tingra.app`, module `TingraApp`) rather than an SPM
package, so the bundle, the Info.plist usage descriptions, and a stable
code signature are build settings rather than scripts — which is what lets one
TCC grant for Screen Recording, Camera, and Microphone survive a rebuild. It
links fifteen of the `packages/` libraries as local package references, among
them `TingraJSONRPC`, `TingraMCP`, and `TingraAppPlugInKit` for the app tier,
recording the program to a local file through the
same `TingraRecordingPlugIns` `RecordingService` the CLI's `--record` drives, in
its own session so it starts and stops independently of the stream. User-facing strings are
localized (`Localizable.xcstrings`, en/de/es).

The same project also builds the first-party **Notes** plug-in (`tingra-notes`,
product `TingraNotes.appex`) as an ExtensionKit extension embedded in
`Tingra.app/Contents/Extensions`: the app is the host of the app tier (see
[PLUGINS.md](PLUGINS.md)) — it discovers extensions against its extension
point, hosts their panes in the trailing sidebar and the Settings window, and
speaks MCP to each over XPC — and Notes, linking `TingraAppPlugInKit` alone
from its own sandboxed process, is the proof a third-party plug-in follows.
The app embeds the two kit frameworks in `Contents/Frameworks`, which Notes
loads from too. A third target, `tingra-fixture-plugin`, builds
`FixturePlugIn.tingraplugin` for the tests alone — never embedded in the app —
so the host tier's bundle loader is proven against a real bundle.

To build a signed, runnable copy, copy `apps/tingra-app/Local.xcconfig.example`
to `Local.xcconfig` (git-ignored) and set your own Apple Developer Team ID; the
tracked project file carries no one's team, so an unsigned
`CODE_SIGNING_ALLOWED=NO` build needs nothing at all.
The app is not sandboxed and uses the hardened runtime instead, so
`tingra-app/tingra-app.entitlements` grants camera and audio-input resource
access plus `disable-library-validation` — the same combination
`apps/tingra-cli` and `apps/tingra-cameras` need, and without which a camera's
CMIOExtension never starts streaming. Notarizing the `.app` for release is
deferred packaging, tracked alongside the CLI's distribution recipe.

An app, so it exposes no public API beyond its `@main` entry; its internal
surface is:

- `EngineModel` — the observable model that boots and drives the engine.
- `LeadingSidebar` — the main window's leading sidebar and its eleven sections.
- `SidebarRow` — the pure row derivation behind the leading sidebar.
- `RowActivation` — how a sidebar row was activated, for its `tap`.
- `SidebarSection` — the closed list of the sidebar's eleven sections.
- `SidebarPreferences` — which sidebar sections are open, per Mac.
- `WindowLayoutPreferences` — whether the inspector is shown, and the panel layout, per Mac.
- `ContentView` — the main window's detail column: rows of panels, as the panel layout gives them.
- `PanelChrome` — a main window panel: titled header over its content.
- `StagedShotCue` — the Monitors panel's green cue naming the staged shot while the preview monitor is hidden.
- `PanelLayout` — the main window's rows of panels, hidden set, and hidden preview monitor, with the move and repair rules.
- `PanelRow` — one row of panels: one, or up to three stacks side by side.
- `PanelRowFit` — a row's fit at one width: stack widths, or stacked whole.
- `MainWindowPanel` — a main window panel's identity: Monitors, Shots, Transition, Layers, Mixer.
- `BuiltInPanelLayout` — the View menu's built-in panel layouts.
- `PanelDropTarget` — where a moved panel lands: own row, beside, or in a stack.
- `PanelStep` — one keyboard or accessibility move of a panel in Arrange mode.
- `PanelArrangement` — the shared panel layout and Arrange mode, persisted, with undo while arranging.
- `PanelDrop` — what dropping a dragged panel at the pointer does, and the line showing it.
- `PanelRowGeometry` — a drawn row's stacks and frames, for drop targeting.
- `PanelColumn` — the main window's rows of panels, and Arrange mode's drag, keys, and actions.
- `PanelArrangeBar` — the bar over the column in Arrange mode: instructions, Reset to Standard, Done.
- `TransitionPanel` — the Cut, Take, transition, and duration controls.
- `TakeTransitionKind` — the transition kinds the switcher's picker offers.
- `SwitchingMode` — whether picking a shot stages it or takes it.
- `ShotClick` — the pure rule turning a shot pick into a stage or a take.
- `ShotClickAction` — the two things a shot pick does: stage or take.
- `ShotClickSurface` — which surface a shot was picked on, for `tap` names.
- `FadeToBlackButton` — the latching Fade to Black toolbar control.
- `SettingsButton` — the toolbar gear that opens the settings window.
- `DestinationListView` — the Streaming pane's destination list.
- `DestinationEdit` — the pure destination state behind those rows.
- `DestinationTemplateMatching` (file) — which template a typed URL matches.
- `DestinationTemplateURLKey` — a URL reduced for template comparison.
- `MixerView` — the console mixer panel: strip panels, master, monitor row.
- `StripRowSpacer` — hidden stand-ins keeping every mixer strip's rows the same height.
- `FaderScale` — the pure mapping between fader travel and linear gain.
- `EffectChainView` — one strip's audio effect chain editor, in a popover.
- `LayerEffectChainView` — one layer's video effect chain editor.
- `InputParametersView` — one input's declared settings, in a popover.
- `CommittingNumberField` — a number field committing on Return or focus loss.
- `EffectChainHeading` — the Effects heading both chain editors share.
- `EffectSlotOrdinal` — the "1." ordinal before each chain slot's name.
- `EffectParameterField` — the value field beside a parameter's slider.
- `EffectParameterToggle` — the switch every editor draws for a toggle.
- `EffectParameterPicker` — the pop-up menu every editor draws for a choice.
- `EffectParameterFormat` — the pure unit and percent conversions for it.
- `UnsupportedParameterRow` — the row for a parameter kind this build lacks.
- `EffectColorWell` — the color well drawn for a color parameter.
- `ColorWellRepresentable` — the `NSColorWell` wrapper beneath it.
- `MixerStrip` — the pure strip state built from the authored channels.
- `InputClaims` — which pass needs each input running; starts and stops follow.
- `MuteLabel` — the fixed-size speaker label every mute toggle shares.
- `StripMeter` — one strip's pre-fader meter capsule beside its fader.
- `PeakReadout` — a meter's peak-hold readout; a click resets the hold.
- `PeakSubject` — whose peak a readout shows: a strip or the master.
- `PeakFigure` — the observable text and over state of one peak readout.
- `MasterMeter` — the master's post-fader stereo meter, two capsules.
- `MeterScale` — the decibel scale standing beside each meter.
- `MeterCapsule` — the one meter capsule every meter draws.
- `MeterCapsuleView` — the capsule's layer-backed `NSView`.
- `MeterSubject` — what one capsule shows: a strip or a master channel.
- `MeterDisplayLink` — the one display link every meter on screen shares.
- `MeterRelay` — the lock-guarded holder of latest readings and peak holds.
- `ProgramFrameRelay` — the lock-guarded holder of a bus's latest frame.
- `ProgramTee` — the tee feeding program media to stream and recording.
- `MixerSlider` — the mixer's `NSSlider`: a fader on end, or a pan lying flat.
- `FaderSlider` — the `NSSlider` subclass catching a fader's double-click.
- `MeterBallistics` — draw-time ballistics: instant attack, 20 dB/s decay.
- `CompressionChoices` — the offered audio bit rates and HEVC's video rate.
- `SessionPreferences` — where the operator's position persists per project.
- `SessionPosition` — validates the recorded position against the project.
- `MonitorPreferences` — where the monitor device, level, and mute persist.
- `RecordingSettingsView` — the Recording settings pane.
- `RecordButton` — the Record / Stop Recording toolbar control, ⌘R.
- `StreamButton` — the Start / Stop Streaming toolbar control, ⌘G.
- `RecordingPreferences` — where the folder, container, and codec persist.
- `StreamingPreferences` — where the stream's audio bit rate persists.
- `AudioBitRatePicker` — the audio bit rate menu both settings panes share.
- `RecordingFilename` — the pure date-stamped, never-overwriting naming rule.
- **Snapshots** (`Snapshots/`) — a still of a monitor's frame, saved as PNG:
  - `SnapshotSubject` — which monitor: program, preview, input, or layer.
  - `SnapshotFeedback` — what the last request came to, worn as a badge.
  - `SnapshotWriter` — the actor that renders, names, and writes the PNG.
  - `SnapshotPNG` — an encoded snapshot.
  - `SnapshotError` — why a snapshot was not saved.
  - `SnapshotFilename` — the snapshot naming rule; never overwrites.
  - `SnapshotPreferences` — where the snapshots folder persists.
  - `SnapshotMonitorMenu` — the Save Snapshot menu every monitor wears.
  - `SnapshotBadge` — the feedback badge a monitor shows.
- **Monitor overlays** (`MonitorOverlays/`) — what a monitor draws for the
  operator alone:
  - `MonitorOverlayTarget` — the monitors whose overlays a project saves.
  - `MonitorOverlayCatalog` — every registered monitor overlay, in menu order.
  - `MonitorOverlayLineup` — the monitor overlays one monitor draws.
  - `MonitorOverlayMenu` — a monitor's Overlays submenu.
  - `MonitorOverlayMeters` — where a monitor's VU meters read their levels.
  - `MonitorOverlaySettingsView` — the Overlay Settings window.
- `StatusBarView` — the status bar: recording, on-air, and format readings.
- `StatusBarCommands` — the View-menu Show/Hide Status Bar item, ⌘/.
- `SidebarVisibilityCommands` — the View-menu Show/Hide Sidebar item, ⌃⌘S.
- `PanelCommands` — the View-menu Arrange Panels item, Panel Layout submenu, and Show/Hide items for the preview monitor and each panel.
- `StatusBarItem` — the pure lamp and symbol reading behind the status bar.
- `StreamHealth` — whether a live stream is delivered well, for the bar.
- `KeepAwakePreferences` — whether a stream or recording keeps the Mac awake.
- `KeepAwakeSwitch` — owns the app's one hold on the Mac while on air.
- `LiveStreamRecord` — `live-stream.json`: the stream this run has on air.
- `StreamResumeOffer` — whether a launch offers to resume a stream.
- `StreamResumeAlert` — the alert asking whether to resume the stream.
- `StatusBarPreferences` — whether the status bar is shown, per Mac.
- `StatusBarModel` — the observable both windows read for the bar's state.
- `TingraMain` — the `@main` entry: answers `--version` or starts the app.
- `TingraApp` — the app: the scenes, commands, and engine model.
- `TingraAppDelegate` — the AppKit hooks: open, quit, and safe mode.
- `PresetContextMenu` — one preset's context menu.
- `PresetMenuSurface` — which surface a preset menu is on, for `tap` names.
- `PresetRenameDialog` — the preset rename alert as a modifier.
- `ShotContextMenu` — one shot's context menu, shared by bank and sidebar.
- `ShotMenuSurface` — which surface a shot menu is on, for `tap` names.
- `ShotRenameDialog` — the shot rename alert as a modifier.
- `LaunchDiagnostics` — the build and system params of `app.launched`.
- `LaunchEnvironment` — whether this is the test host or a console run.
- `ConsoleEventSink` — the dev-run sink printing log-file lines to stdout.
- `TerminationReason` — why the app is quitting, as far as AppKit can say.
- `QuitCommands` — the app-menu Quit item, recording its `tap` first.
- `Binding.reportingTap` — reports a control's `tap` from its binding.
- `LayerTreeEditorView` — the layer-tree editor for the edited shot.
- `EditedShot` — the pure rule for which shot the layer editor follows.
- `LayerTreeEdit` — the pure layer edit operations over a `Shot`.
- `LayerHandlesOverlay` — direct manipulation of the selected layer.
- `LayerHandleMirror` — maps the handles onto a mirrored monitor.
- `LayerHandle` — one of the eight resize handles and the edges it moves.
- `LayerFrameGesture` — the pure move, resize, and nudge geometry.
- `LayerSnap` — the pure smart guides a dragged layer snaps onto.
- `LayerCommands` — the menu bar's Layer menu.
- `LayerMenuItems` — the items the Layer menu and row context menu share.
- `LayerPasteboardMenuItems` — the row context menu's Copy and Paste.
- `LayerArrangeCommand` — the closed table of layer arrange commands.
- `LayerMenuSurface` — which surface a layer menu item was chosen from.
- `LayerUndoAction` — what a layer edit did, naming Undo and Redo.
- `LayerPasteboard` — a copied layer on a pasteboard: write, test, read.
- `TrailingSidebar` — the trailing sidebar: inspector, Library, plug-ins.
- `LibrarySplitter` — the draggable hairline that resizes the Library.
- `LayerInspectorColumn` — the trailing sidebar's upper pane.
- `LibraryView` — the Library pane: Media, Snapshots, and Recordings tabs.
- `LibraryTab` — the Library's tabs: Media, Snapshots, and Recordings.
- `LibraryList` — the one file list every Library tab draws.
- `LibraryFacts` — the rows' cached thumbnails and movie durations.
- `FolderListing` — the files in a folder of one content type, newest first.
- `LibraryItem` — one Library row as a value, with its detail line.
- `LibraryPreferences` — the Library's height and tab, per Mac.
- **Plug-ins** (`PlugIns/`) — the app as the host of the app tier:
  - `EngineResources` — the session, program, and inputs resources.
  - `ModelResource` — a `Resource` over a snapshot of the model.
  - `ObservedChange` — observation tracking as an awaitable change.
  - `ProgramToolsPlugIn` — registers the app's program tools.
  - `ProgramControlling` — the seam the program tools act through.
  - `ShotSelector` — the `shot` argument: an id or a unique name.
  - `ShotTakeTool` — `shot_take`: takes a shot to program.
  - `PreviewSetTool` — `preview_set`: stages a shot on preview.
  - `FadeToBlackTool` — `fade_to_black`: fades picture and sound.
  - `ProgramOutputControlling` — the seam the stream and record tools use.
  - `ProgramOutputTool` — the schema and results the four tools share.
  - `ProgramStreamStartTool` — `program_stream_start`.
  - `ProgramStreamStopTool` — `program_stream_stop`.
  - `ProgramRecordStartTool` — `program_record_start`.
  - `ProgramRecordStopTool` — `program_record_stop`.
  - `MonitorOverlayToolsPlugIn` — registers the monitor overlay tool.
  - `MonitorOverlayControlling` — the seam the monitor overlay tool acts on.
  - `MonitorOverlaySetTool` — `monitor_overlay_set`: an overlay on or off.
  - `AppPlugInHost` — discovers app-tier plug-ins and starts them on demand.
  - `AvailabilityCounts` — the enabled, disabled, and unapproved counts.
  - `DiscoveredPlugIn` — an extension identity with its manifest.
  - `PlugInDiscoveryPlan` — which delivered extensions are new, by bundle id.
  - `AppPlugInServices` — what every plug-in link needs from the app.
  - `AppPlugInStorage` — the storage behind the method handler.
  - `AppPlugInLink` — one plug-in's process and its connections.
  - `PlugInHostError` — an identity whose bundle is not embedded.
  - `ActivationTable` — activation conditions indexed by event name.
  - `PaneRegistry` — every pane, settings pane, and window plug-ins declare.
  - `RegisteredPane` — a pane descriptor with its plug-in.
  - `RegisteredSettingsPane` — a settings pane descriptor with its plug-in.
  - `RegisteredWindow` — a window descriptor with its plug-in.
  - `StatusItemRegistry` — declared status items and their current texts.
  - `RegisteredStatusItem` — a status item descriptor with its plug-in.
  - `PlugInStatusReporting` — the seam a status item's text is set through.
  - `MeterFeed` — the mix's meter blocks as plug-ins follow them.
  - `MeterWindow` — the fold of meter blocks one follower is sent.
  - `PlugInMeterFeeding` — the seam the handler subscribes to meters by.
  - `RelayFrameFeed` — the program and preview frames as plug-ins follow them.
  - `PlugInFrameUpdate` — a bus's next frame surface, or an empty bus.
  - `PlugInFrameFeeding` — the seam the handler demands frames through.
  - `PlugInWindowView` — the content of a plug-in's window.
  - `CommandRegistry` — plug-in commands, grouped for the Plug-ins menu.
  - `RegisteredCommand` — a command descriptor with its plug-in and `tap`.
  - `PlugInRegistryError` — a registration refused because its id is taken.
  - `PlugInMethodHandler` — serves `tingra/*` on one plug-in's connection.
  - `PlugInStoring` — the storage-and-secrets seam behind the handler.
  - `SafeModeLaunch` — how this launch treats plug-in bundles.
  - `UncleanExitAlert` — the alert offering safe mode after an unclean exit.
  - `PlugInLaunchRecord` — `loaded-plug-ins.json`: bundles this run loaded.
  - `PlugInApplicationStore` — app-scoped plug-in storage, a file per id.
  - `PlugInSecretStore` — plug-in secrets in Keychain-backed secure storage.
  - `PanePreferences` — which plug-in panes are open, per Mac.
  - `PlugInShortcut` — turns a `ShortcutDescriptor` into a `KeyboardShortcut`.
  - `PlugInPaneHost` — one pane's hosted extension scene.
  - `PlugInSceneView` — a hosted scene, or the could-not-start notice.
  - `PaneRecovery` — how many times, and how soon, a failed pane is retried.
  - `PlugInPaneSection` — one plug-in pane's chrome in the trailing sidebar.
  - `PlugInCommands` — the Plug-ins menu, one submenu per plug-in.
  - `PlugInCommandItem` — one menu item; emits its `tap`, then performs.
- **Notes** (`tingra-notes`) — the first-party app-tier plug-in:
  - `NotesExtension` — the `@main` `TingraAppExtension`.
  - `NotesModel` — the notes text and font size, saved debounced.
  - `NotesPaneView` — the pane: a text editor and a Clear button.
  - `NotesSettingsView` — the settings pane: the editor's font size.
- **Fixture plug-in** (`tingra-fixture-plugin`) — a test-only bundle:
  - `FixturePlugIn` — the principal class; registers one input.
  - `FixtureInput` — a generator that delivers nothing.
- `InspectorCommands` — the View-menu Show/Hide Inspector item, ⌥⌘I.
- `InspectorButton` — the toolbar's inspector toggle.
- `LayerInspectorView` — the selected layer's inspector.
- `LayerInspectorUnit` — the pure pixels/percent conversion for its fields.
- `LayerPlacement` — the pure placement presets: anchors, sizes, and fits.
- `ShotEdit` — the pure shot-management operations.
- `PresetEdit` — the pure preset-management operations.
- `ProjectStore` — loads and saves one `.tingraproject` document.
- `WindowCloseCommands` — File ▸ Close, ⌘W, for the secondary windows.
- `ProjectCommands` — the File menu's project items.
- `ProjectFilePanel` — the open and save panels for project documents.
- `NewProjectName` — the pure numbered name New Project… suggests.
- `NewProjectNameSuggester` — renumbers that name per folder in the panel.
- `ProjectSwitch` — the pure rule refusing a project switch while on air.
- `MonitorView` — the `MTKView` drawing one `MonitorFrameSource`.
- `MonitorFrameSource` — the seam a monitor reads its frames through.
- `MonitorFrameStamp` — one frame's identity: its buffer and time.
- `LayerMonitorSource` — the layer monitor's frames, through the chain.
- `MonitorTile` — the framed monitor: fitted video, tally border, badges.
- `MonitorRenderContext` — the one Metal device and `CIContext` monitors share.
- `InputGridView` — the multiview window's grid of running inputs.
- `ShotBankView` — the shot bank: one tile per shot of the active preset.
- `ShotSizeSlider` — the Shots panel's slider sizing every shot tile.
- `LaunchProgressView` — the main window's cover while the project opens.
- `MainWindow` — the main window's content, keeping its saved frame's key stable.
- `ShotBankTile` — the pure tile derivation behind the shot bank.
- `FlowLayout` — a layout wrapping its subviews into rows; the shot bank's tiles.
- `TakeToProgramCue` — the bank's red cue while a pick takes to program.
- `ShotThumbnailSource` — a bank tile's frames: the whole shot composed.
- `AddShotMenu` — the Add Shot menu beside the Shots heading.
- `AddShotMenuItems` — the Add Shot items every surface shares.
- `AddShotMenuSurface` — which surface the items are on, for `tap` names.
- `AddChannelMenu` — the Add Channel menu beside the Mixer heading.
- `DraggedInput` — the `Transferable` payload of a dragged sidebar input.
- `WindowPickerSheet` — the Add Window sheet: open windows by application.
- `WindowChoice` — the pure rules turning a picked window into an input.
- `ApplicationPickerSheet` — the Add Application sheet: apps with audio.
- `ApplicationChoice` — the pure rules turning a picked app into an input.
- `ApplicationIcon` — an application's Finder icon, by bundle identifier.
- `MultiviewView` — the multiview window: program, preview, and inputs.
- `InputFrameSource` — one input's latest frame, for a multiview tile.
- `MultiviewTile` — the pure tile derivation and its tally rule.
- `Tally` — the red and green tint pair every tally draws from.
- `MultiviewCommands` — the View-menu command opening multiview, ⌥⌘M.
- `TallyBorderCommands` — the View menu's Tally Border Width submenu, for every tally border.
- `ProgramCommands` — the Program menu: size, frame rate, and snapshots.
- `ProgramSize` — the named program sizes, from SD to 4K.
- `ProgramFormatChoice` — the offered sizes, frame rates, and labels.
- `ProgramFormatProblem` — why a typed program format is refused.
- `ProgramFormatSheet` — the Custom Size… sheet.
- `ShotCommands` — the Shots menu: Add Shot, then each shot, ⌘1–⌘9.
- `PresetCommands` — the Presets menu: Add Preset, then each preset.
- `ProgramLayout` — the pure arrangement that seeds a fresh project's shots.
- `ProductionShortcut` — the closed list of production keyboard shortcuts.
- `MenuShortcut` — the fixed keys of the File, app, and other menu items.
- `ShortcutListing` — one row of the Shortcuts settings pane.
- `ShortcutListingSection` — a titled group of the Shortcuts pane's rows.
- `ViewMenuShortcut` — the View menu's panel, layout, and tally border keys.
- `SettingsView` — the settings window: a pane list beside the open pane.
- `SettingsPane` — the closed list of built-in settings panes.
- `SettingsSelection` — what the list selects: a built-in or plug-in pane.
- `SettingsCommands` — the app-menu Settings… item, ⌘,.
- `GeneralSettingsView` — the General pane: appearance, keep awake, snapshots.
- `StreamingSettingsView` — the Streaming pane: destinations, status, history.
- `StreamHistorySection` — the pane's Stream History: totals, list, clear.
- `StreamHistoryRow` — one session on one line, with an ending marker.
- `StreamHistoryModel` — the observable model saving the host's history.
- `StreamHistoryFormat` — the pure wording of lengths, periods, and formats.
- `AppearancePicker` — the three-thumbnail appearance control.
- `AppearanceSwatch` — one appearance thumbnail.
- `AppearanceMiniDesktop` — the miniature desktop a thumbnail draws.
- `ShortcutsSettingsView` — the read-only Shortcuts pane.
- `ShortcutRow` — one shortcut's row in that pane.
- `PermissionsSettingsView` — the Permissions pane, one row per grant.
- `PermissionRow` — one permission's row: use, status, and actions.
- `StatusLabel` — a permission's status as a colored symbol and a word.
- `PermissionsModel` — the observable record of what TCC allows.
- `DataSettingsView` — the Data pane: everything Tingra saved on this Mac.
- `AppDataRow` — one kind of saved data: its name, amount, and place.
- `AppDataModel` — the observable inventory and removal behind the pane.
- `AppDataStore` — finds and removes everything the app saves.
- `AppDataKind` — the closed list of kinds of saved data.
- `AppDataItem` — one kind's inventory: its count and size.
- `AppDataRemovalFailure` — a kind that was not removed, and why.
- `LoggingSettingsView` — the Logging pane: reveal, share, and clear.
- `LogSnapshot` — a `Transferable` dated copy of the log file.
- `LogFileModel` — the observable log size, snapshot, and clear.
- `PlugInsSettingsView` — the Plug-ins pane, one row per plug-in.
- `PlugInRow` — one plug-in's row: name, version, toggle or refusal.
- `SafeModeBanner` — the banner topping the Plug-ins pane in safe mode.
- `ManagePlugInsSheet` — the sheet hosting the system's extension switches.
- `AppExtensionBrowser` — the `EXAppExtensionBrowserViewController` wrapper.
- `PlugInListing` — the pane's rows as a value, both tiers joined by id.
- `BundleStanding` — what a bundle's row offers: a toggle or a refusal.
- `PlugInEnablementModel` — the observable model behind the toggles.
- `PlugInParametersView` — a plug-in's pane: its attributions and settings.
- `PlugInSettingsModel` — the plug-ins with a pane, and their values.
- `PlugInSettingsPreferences` — those values, per Mac, in the defaults.
- `LogFileCommands` — the Help menu's Share Log File… item.
- **Log window** (`LogWindow/`) — the live, filterable view of the log:
  - `LogWindowModel` — the observable lines: loaded, live, and paused.
  - `LogWindowFilter` — what shows: levels, taps, domain, launch, search.
  - `LogLaunchScope` — all launches, or this one.
  - `LogWindowLine` — a loaded line with a unique identity.
  - `LogLaunchGroup` — a run of consecutive lines from one launch.
  - `LogWindowPreferences` — the level, tap, and launch choices, per Mac.
  - `LogWindowSink` — the `EventSink` attached while the window is open.
  - `LogWindowView` — the window: line table, detail, and toolbar filters.
  - `LogLineTable` — the lines, as an AppKit `NSTableView`.
  - `LogLineTableRow` — a table row with a stable identity.
  - `LogLineTableChange` — the change between two sets of rows.
  - `LogLineTableView` — the `NSTableView` subclass answering Copy.
  - `LogWindowCommands` — the Window ▸ Log menu item.
- `AboutSettingsView` — the About pane: icon, name, version, and uptime.
- `AppearanceMode` — System, Light, or Dark.
- `AppearancePreferences` — where the appearance choice persists.
- `AppearanceModel` — installs the matching `NSAppearance` on the app.
- `AppearanceTarget` — the one-property seam it installs through.
- `AppUptime` — the pure uptime wording the About pane prints.

## `apps/tingra-cameras`

A standalone "Tingra Cameras" macOS app: a camera picker — a compact window with
a camera pop-up over a live-camera preview over the camera's controls, or,
switched to from the Window menu, a standard window with a sidebar listing the
available cameras, a large preview, and the controls in a sidebar on the right.
Each window shows its own camera. A native Xcode project
(`tingra-cameras.xcodeproj`, single app target) that drives the engine packages
(`TingraHost`, `TingraCapturePlugIns`) through the `Input` seam, and styled with the
standard SwiftUI Liquid Glass look rather than any bespoke theme (see its own
[AGENTS.md](../apps/tingra-cameras/AGENTS.md)). User-facing strings are localized
(`Localizable.xcstrings`, en/de/es).

It releases on its own version, separately from the engine. Install it with
Homebrew, or download the disk image from a `cameras-v<x.y.z>` release and
drag the app to Applications. It needs an Apple Silicon Mac running macOS 26
(Tahoe) or later:

```sh
brew install --cask larryaasen/tingra/tingra-cameras
```

An app, so it exposes no public API beyond its `@main` entry; its internal
surface is:

- `TingraCamerasMain` — the `@main` entry: answers `--version` or starts it.
- `TingraCamerasApp` — the app: the scenes, commands, and shared model.
- `TingraCamerasAppDelegate` — quits the app when its last window closes.
- `ContentView` — the standard window's `NavigationSplitView` layout.
- `HostWindow` — the window a view is in, for widening it or setting its height.
- `HostWindowReader` — the invisible view that fills in a `HostWindow`.
- `SidebarView` — the Cameras sidebar list.
- `DeviceRow` — one tappable device row, checkmarked when active.
- `PreviewCanvasView` — the standard window's column holding the preview frame.
- `PreviewFrame` — the 16:9 preview frame: live feed or placeholder, or error.
- `PreviewErrorCard` — why the camera can't show, as tall as its message.
- `PreviewMessage` — the placeholder shown with no camera selected.
- `CameraPreviewView` — the video view: a placeholder or a live feed.
- `SampleBufferHostView` — the `NSView` hosting the sample buffer layer.
- `TrailingSidebar` — the right-hand column: the camera's controls.
- `InspectorCommands` — Show/Hide Inspector in the View menu, ⌥⌘I.
- `InspectorButton` — the toolbar button showing or hiding the column.
- `CameraControlsView` — the selected camera's controls, as a grouped form.
- `ParameterSection` — a run of controls under one section heading.
- `CameraParameterRow` — one camera control: a switch or a slider.
- `CameraParameterSlider` — a control's slider and value; double-click resets.
- `CameraSlider` — an `NSSlider` in SwiftUI that resets on a double-click.
- `ResettableSlider` — the `NSSlider` subclass that catches the double-click.
- `FramingOverlay` — Maps-style zoom and reset buttons over the preview.
- `FramingButtonStyle` — one framing button's square, clickable target.
- `FramingRow` — pan, tilt, and zoom as one row of three sliders.
- `PreviewCommands` — Copy in the Edit menu, Cross Bars in the View menu.
- `FrameClipboard` — puts a camera frame on the pasteboard as an image.
- `HardwareModel` — the app-wide state: cameras, presets, permission.
- `CameraSession` — one window's camera, its preview state, and its controls.
- `WindowSession` — the modifier giving a window its own `CameraSession`.
- `CaptureEngine` — the one type the app reaches the capture engine through.
- `CameraFeed` — one window's way into the engine: its camera and frames.
- `CameraSubscriber` — a feed's frame and control-value handlers on a camera.
- `RunningCamera` — a camera started once and drawn in every window showing it.
- `Device` — one camera the picker lists.
- `PixelDimensions` — a camera frame's size, the status bar's resolution.
- `PreviewState` — where the selected camera's preview stands.
- `SettingsView` — the settings window: General, Permissions, About.
- `SettingsPane` — one pane of the settings window.
- `SettingsCommands` — Settings… in the app menu, under ⌘,.
- `GeneralSettingsView` — the General pane: Appearance and Show Status Bar.
- `AppearancePicker` — the System / Light / Dark thumbnail control.
- `AppearanceSwatch` — one thumbnail of the Appearance control.
- `AppearanceMiniDesktop` — the miniature desktop drawn in a swatch.
- `AppearanceMode` — System, Light, or Dark.
- `AppearancePreferences` — where the appearance choice persists.
- `AppearanceModel` — the appearance, installed on the application.
- `AppearanceTarget` — the seam the appearance is installed through.
- `PermissionsSettingsView` — the Permissions pane: the camera permission.
- `PermissionRow` — one permission's status and its action.
- `StatusLabel` — a permission status as a colored symbol and a word.
- `PermissionsModel` — where each permission stands, re-read on activation.
- `AboutSettingsView` — the About pane: icon, version, and uptime.
- `AppUptime` — how long the app has been running, as About words it.
- `StatusBarView` — the bar under the preview: state, camera, resolution.
- `StatusBarModel` — whether the windows carry a status bar.
- `StatusBarPreferences` — where the status bar choice persists.
- `StatusBarCommands` — Show/Hide Status Bar in the View menu, ⌘/.
- `PresetsSection` — the sidebar's saved camera presets, default marked.
- `PresetRow` — one preset row, recalling the preset when clicked.
- `PresetContextMenu` — recall, default, update, rename, delete a preset.
- `PresetCommands` — the Presets menu: save, recall, Default Preset.
- `PresetMenuItems` — the Presets menu's items, shared with the compact window.
- `PresetDialog` — the Save, Rename, or Delete preset dialog.
- `PresetDialogPresenter` — which preset dialog a window shows.
- `PresetDialogs` — the preset dialogs, presented over a window.
- `WindowStyle` — standard (three columns) or compact (one narrow column).
- `WindowStylePreferences` — where the style a launch opens persists.
- `WindowStyleSwitcher` — the key window's style and window, for the switch.
- `WindowStyleCommands` — Switch to Compact/Standard Window in the Window menu.
- `NewWindowCommands` — File ▸ New Window, opening the operator's window style.
- `CompactWindowView` — the compact window: picker, preview, and controls.
- `CompactWindowPreferences` — the compact controls' expansion and height.
- `CompactCameraPicker` — the compact window's camera pop-up button.
- `CompactPresetsMenu` — the compact window's Presets pull-down button.
