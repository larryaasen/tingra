# TODO

Open decisions and roadmap progress. The authoritative step sequencing is
ARCHITECTURE.md, "Roadmap sequencing"; the progress section here tracks where
the work actually stands. Decision items (below) should each end as a sentence
or two in the doc that owns them — none need a rewrite.

This file lists only open work. A finished item is **deleted in the same
change that finishes it**: when the build lands with nothing left to check, or
when Larry reports the last hand check done. CHANGELOG.md and the commit are
its record, and its decisions live in the doc that owns them. An item whose
build has landed but whose checks are still open stays, holding only those
checks. No `[x]` item ever stays in this file.

Items finished before 2026-11-12 kept their full records in
[DONE.md](DONE.md), frozen that day. The "Left open from “…”" entries below
are the checks still open from those, pointing at their records there.

## Roadmap progress

- [ ] **Left open from “Stream history”** (done; record in DONE.md):
  - Larry's calls still to make: whether `tingra-cli stream` and the
    daemon's `stream_start` record too (and what a CLI `--url` is called
    there), and whether five is the right number of sessions to list before
    Show All.

- [ ] **SRT reconnect on a mid-stream loss.** HaishinKit 2.x's SRT publish
  path pushes no event when a live link dies (`SRTConnection.connected` flips
  false only on our own `close()`), so an SRT leg reports start-time failures
  but never `connectionLost`, and the reconnect machinery never fires for it.
  SRT's own retransmission covers ordinary packet loss; the gap is the
  hard-timeout case. It also blinds the last-live-leg rule: a mixed RTMP + SRT
  run whose RTMP leg dies keeps going on an SRT leg that may be dead. Waits on
  a HaishinKit surface that pushes the loss, or a sanctioned liveness read —
  never a poll loop. Records: DONE.md, "Step 8, SRT output" and "SRT ships the
  prebuilt libsrt"; ARCHITECTURE.md, "How HaishinKit is incorporated".

- [ ] **Left open from “Build, test, and check by hand the cloud session's
  untested Swift”** (done; record in DONE.md, "Housekeeping"):
  - **Dropped frames in a recording.** The app recording force-quit on
    2026-09-29 holds 897 of 900 video frames: two missing at exactly 10.0 s
    (the first fragment boundary) and three at 12.0 s (not a boundary); the
    20 s boundary is clean. `AVAssetWriterBackend` drops a frame whenever
    `isReadyForMoreMediaData` is false, and writing a fragment may be what
    makes it briefly false, but the 12 s gap shows frames drop without one.
    Measure over a longer take (count frames and DTS steps with `ffprobe`)
    before changing anything.

- [ ] **Steps 7–8** — app era: production features (presets, shots, layers,
  transitions, audio mixer) *(step 7 complete 2026-07-20)*, SRT/multiple
  destinations/WHIP-WHEP *(step 8: **both decided deliverables landed** — SRT
  2026-07-24, multiple destinations 2026-07-26; **WHIP/WHEP remains**, and is
  deliberately ungated by a date — ARCHITECTURE.md sequences it "as support
  matures", i.e. when `RTCHaishinKit` leaves alpha. Nothing else in step 8 is
  outstanding, so the next production iteration is a scoping call, not a
  queued item)*.

- [ ] **Step 10 — content, snapshots, the Library, the log window, and the
  bundle loader** *(planned 2026-09-10 from Larry's napkin sketch; the design
  record is ARCHITECTURE.md, "Step 10")*. Seven iterations in a decided order,
  each still to be designed and recorded before its code under the
  decide-then-build rule. Set aside from the sketch: **audio mixer
  improvements** (Larry scopes those separately — the first slice opened
  2026-09-12 as "The console mixer", below) and a bottom panel under the
  content column (rejected — the Library goes in the trailing column).
  - [ ] **Left open from “Snapshots”** (done; record in DONE.md):
    - [ ] Check by hand: the first snapshot into `~/Pictures` raises no TCC
      prompt from a fresh permission state, and the Library's tab strip fits
      the sidebar at its narrowest (280 points). Not seen by the building
      session, which had no screen-capture or accessibility grant.
    - [ ] Deferred from the record: a `program.snapshot` MCP tool returning
      image content, so an agent can see the program (needs a daemon-side
      program-frame accessor; the writer then moves to
      `TingraComposition`); Copy Snapshot; JPEG/HEIC; interval capture.
  - [ ] **Left open from “The Recordings tab”** (done; record in DONE.md):
    - [ ] Check by hand: three segments at 280 points (the heading yields,
      the titles never abbreviate), and a take appearing as its own row when
      Record is pressed and turning playable, with its length, on stop. Not
      seen by the building session, which had no screen-capture or
      accessibility grant.
  - [ ] **Left open from “The console mixer”** (done; record in DONE.md):
    - [ ] Check by hand: the column proportions and the readouts at the
      small control size, the horizontal scroll with many strips, and a
      double-click on a fader returning it to unity. Not seen by the
      building session — Larry's Xcode debug instance was running.
    - [ ] Later slices, each named in the record: typed dB entry,
      narrow/wide strips, strip color and icon, in-place rename.
  - [ ] **Left open from “The mixer layout and solo”** (built 2026-11-29;
    ARCHITECTURE.md):
    - [ ] Check by hand, in dark and light: the strip panels, the master
      rows lining up with the strips', the meter scales, the monitor
      controls in the heading row, the orange mute and tinted solo, and solo
      in headphones (a plain click adds, Option-click solos one alone). Not
      seen by the building session.
  - [ ] **Left open from “The mixer shows what the show uses”** (built
    2026-11-07; ARCHITECTURE.md, "Per-strip routing", the amendment):
    - [ ] Check by hand: the Add Channel menu beside the Mixer heading, a
      sidebar audio row dragged onto the strips, Remove from Mixer on a
      strip, the fader mark and program tally on the sidebar's audio rows,
      and a video file with sound placed in a shot adding its strip. Not
      seen by the building session.
    - [ ] Remove the strips every existing project authored by the old
      append policy, once, with Remove from Mixer (no migration).
    - [ ] Check by hand: a strip whose device is unplugged shows "Not
      connected" under its name with its controls disabled, and comes back
      to life when the device is plugged in again. Not seen by the building
      session, which left the running instance alone mid-stream.
  - [ ] **Left open from “Audio follows video”** (done; record in DONE.md):
    - [ ] Later slices, each named in the record: hearing a staged clip
      before taking it (a pre-fader listen on the monitor), per-layer movie
      playback (once, loop, hold the last frame, restart on take — today a
      staged movie loops from the moment it is staged, so a take lands
      mid-clip), following a chosen video input for a microphone (AFV on a
      strip with no picture silences it for good), and sends and
      additional buses.
  - [ ] **Left open from “Bounded frame streams”** (done; record in DONE.md):
    - [ ] **What grew main-thread load over the first eleven minutes** of
      both leaking sessions is not known; with the streams bounded it is a
      performance question, not a memory one. Measure with the log window
      open and closed once the monitor draw cadence is fixed. *A likely
      part of it, found 2026-09-26:* the log window's lazy `ScrollView`
      spent about 0.7 s of main thread per arriving line with a full chunk
      loaded (18,623 lines), and held 321 MB and growing; it is now an
      `NSTableView` (`LogLineTable`, about 11 ms a line, 32 MB — ARCHITECTURE.md,
      "The log window").
  - [ ] **Left open from “Meters off the SwiftUI clock”** (done; record in DONE.md):
    - [ ] Every pass in the main window ran twice, about a millisecond
      apart — one in the display cycle's commit, a second in the idle step
      that follows, set off by the first pass's own invalidation. With the
      meters off the clock the passes are event-driven and rare, but each
      one (a fader drag's, say) still costs double. Not yet traced to a
      cause.
  - [ ] **Plug-ins Phase 2, the rest** (PLUGINS.md, same section for the
    sequencing): declared parameters on every host-tier registration
    (Decision 15) — *built 2026-09-15 as the third slice: `Parameter` and
    `ParameterDescribing` on every registration, `Input.setParameters`,
    `Destination`/`RecordingFile.parameters`, `Project.inputParameters`, the
    tone's frequency and level behind the strip's Input Settings button;
    the destination editor and video-input hook wait for a provider that
    declares something*; the narrowed secure-storage method — *built
    2026-09-17 as the fourth slice: `tingra/secrets.get`/`set`,
    `PlugInConnection.secret(named:)`/`setSecret(_:named:)`,
    `PlugInSecretStore` filing `plugin:<id>.<name>` in the engine's Keychain
    store, the Data pane's Plug-in Secrets and Plug-in Data kinds*; windows
    and status bar items — *built 2026-09-18 as the fifth slice:
    `WindowDescriptor` (a pane in a window of its own, opened by a command's
    `showsWindow`, one `WindowGroup(for: PaneID.self)` scene) and
    `StatusItemDescriptor` with `tingra/statusItem.set` /
    `PlugInConnection.setStatusText(_:for:)`, drawn by the app at the status
    bar's trailing end and dropped when the plug-in stops; verified in the
    running app; leading-sidebar hosting still deferred*; the app-owned
    `program_stream_start`/`program_stream_stop`/`program_record_start`/
    `program_record_stop` tools (Decision 17) — *built 2026-09-18 as the
    sixth slice: argument-free, each naming a state rather than a toggle
    (`changed`), results in `tingra://session`'s shape, through the
    `ProgramOutputControlling` seam; not yet called against a live stream*;
    the opt-in `tingra/meters` notification at ≤ 10 Hz (Decision 18) —
    *built 2026-09-18 as the seventh slice: `tingra/meters.subscribe`,
    linear levels inline, `MeterFeed` folding mix blocks into windows,
    `PlugInConnection.meters()`*; and frames (spike row 4) — *built
    2026-09-18 as the eighth slice: the bus's own `IOSurface` attached to a
    `tingra/frame` notification (`SurfaceMessageTransport`), one per
    `tingra/frame.next` demand, `PlugInConnection.frames(_:)` and
    `BusMonitorView`; Decisions 20 and 21 approved 2026-09-22, the
    shared-memory blit question still open; neither slice yet watched in the
    running app (his debug instance was up)*. Phase 2's seams are all built.
  - [ ] **Left open from “The external bundle loader”** (done; record in DONE.md):
    - [ ] Follow-ups: safe mode, the Plug-ins settings pane, `tingra-cli
      plug-ins`, the `TingraPlugInSDK` release script and repo, the 1.0.0 tag
      after NDI (Decision 29). *Designed 2026-09-27 as Decisions 30–37
      (PLUGINS.md, "The bundle loader's follow-ups: the design"), awaiting
      Larry's veto; nothing built yet.*
      - [x] Decision 30: the CLI's release build via `xcodebuild`, kits as
        frameworks in `Frameworks/` beside the binary, with coverage off
        and a packaging check for `__llvm_prf` sections (the generated scheme
        instrumented the check's Release build, which then wrote
        `default.profraw` wherever it ran); plus the three small defects the
        manual check found (`loadFailed` message carrying dyld's
        unabbreviated home path, the misleading `noPrincipalClass` for a
        second kit copy, the fixture input's missing `media`). *Built
        2026-09-27 (PLUGINS.md, "Decision 30 built"): `CLANG_COVERAGE_MAPPING=NO`
        because `-enableCodeCoverage` is test-only, the rpath Release-only,
        the version read from the staged binary, the zip made with
        `ditto --norsrc` (Homebrew's `unzip` would write `._` files into the
        frameworks and break their seal), the `.pkg`'s framework components
        pinned (not relocatable, not version-checked). A Developer ID signed,
        hardened copy loaded the fixture from the user folder; the notarized
        release and a Homebrew install of the new layout come with the next
        release.*
      - [x] Decisions 31–34: safe mode (Shift, the offer after an unclean
        exit, `--safe-mode`), the load-crash guard, `plug-ins.json`.
        *Built 2026-09-28: the loader takes one bundle at a time inside a
        per-process marker, skips turned-off, crashed, and safe-mode
        bundles (`plugin.skipped`), and reports `plugin.safeMode`; the app
        reads Shift and makes the offer in `applicationWillFinishLaunching`,
        and ends its subtitle in "Safe Mode"; the Data pane lists Plug-ins
        Turned Off. Verified end to end in the packaged CLI with the
        fixture (normal, safe mode, a dead process's marker, a new build,
        turned off, an unreadable file). Decision 30's rpath moved from the
        manifest to the packaging script. TingraHost 278, CLI 88, app 781.*
        - [x] Larry: check the app's half by hand — Shift at launch, the
          offer after stopping a run from Xcode with the fixture installed,
          and the subtitle. *Done 2026-09-29.*
      - [x] Decision 38: move app-tier plug-ins' app-scoped files out of the
        Plug-ins folder, into `Plug-in Data/<id>/`, so Remove All Data never
        deletes an installed bundle. *Approved and built 2026-09-29.*
      - [x] Each event once, and in the unified log, in every front end
        (2026-09-29, found while reading the safe-mode log). The app's
        stdout `ConsoleEventSink` is attached only when `TINGRA_CONSOLE_LOG=1`,
        set by the scheme's Run action and `run-app.sh`, and then prints
        every group in the log file's format while `OSLogSink` is left off,
        since Xcode's console shows the unified log too (Larry wanted the
        log file's format in Xcode, not the OSLog copy). `tingra-cli` attaches `OSLogSink` on every run: the
        2026-07-04 rule skipping it for a terminal rested on a mirror
        macOS does not provide (measured: only `OS_ACTIVITY_DT_MODE`
        copies `os_log` to a terminal), so interactive runs were missing
        from the unified log. `OSLogAttachment` and its two tests are gone.
        An interactive `devices` run printed its table once, and its events
        appeared under `/usr/bin/log show --info`.
      - [x] Decision 35: `tingra-cli plug-ins [--json] [--safe-mode]`,
        `plug-ins enable|disable <id>`. *Built 2026-09-29 (PLUGINS.md,
        "Decision 35 built"): `PlugInLoadReport` joined in the host
        (`PlugInActivation.report`, the scan's `found`), bundle name and
        version from the Info.plist, a `message` on every skip, `serve`'s
        engine factored into `DaemonEngine` so the listing matches the
        daemon, `list` the default subcommand. Verified end to end in the
        packaged CLI with the fixture (active, refused, disabled, safe mode,
        a crash, enable). TingraHost 293, CLI 99.*
      - [x] Decision 36: the Plug-ins settings pane. *Built 2026-09-30
        (PLUGINS.md, "Decision 36 built"): `PlugInsSettingsView` after
        Logging, one row per plug-in over the launch's `PlugInLoadReport`
        (`EngineModel.plugInReport`) joined to the app tier
        (`PlugInListing`), Tingra's toggle writing `plug-ins.json` through
        `PlugInEnablementModel` with "Takes effect the next time Tingra
        opens", refusals with Show in Finder, Manage… presenting
        `EXAppExtensionBrowserViewController`, Open Plug-ins Folder, the
        Shift hint, and the safe-mode banner; the plug-ins' settings panes
        are under Plug-in Settings. App 807 tests.*
        - [x] Larry: look at the pane in the running app — a toggle and its
          line, a refused bundle's Show in Finder, the Manage… sheet, and
          the banner in safe mode. *Done 2026-09-30.*
      - [x] Decision 37: `scripts/release-sdk.sh`, `release-sdk.yml`,
        `packaging/sdk/`. *Built 2026-09-30 (PLUGINS.md, "Decision 37
        built"): one archive of the kit builds both frameworks, each
        XCFramework carries its `.swiftinterface` and dSYM, a probe plug-in
        builds against the rendered development package with the compiler
        reading only the interfaces, the install names are checked, the
        XCFrameworks are Developer ID signed, publishing tags here then
        releases a draft on the SDK repo and checks the published zips'
        checksums. Without `TINGRA_SIGN_ID` it builds a development SDK into
        `dist/sdk` and publishes nothing. Run with `--build-only` and
        `--dry-run` only. An Xcode bundle built against the development
        package loaded in the packaged CLI.*
        - [x] Decision 51 (approved and built 2026-10-03): Xcode embeds the
          SDK's binary frameworks into a bundle and nothing can stop it, so
          the loader reports `embeddedKit` only for a kit copy in another
          form than the host's, and the SDK's README explains the copy
          instead of saying Do Not Embed. TingraHost 302.
        - [x] Xcode pinned at 27.0 (2026-10-03): every workflow runs on the
          `xcode-27` image with `DEVELOPER_DIR` at Xcode 27.0, the new
          toolchain floor, and `release-sdk.sh` reads its floor from the
          workflow.
        - [ ] Larry: watch the first Format & Test run on the `xcode-27`
          image, which GitHub still marks as a preview.
        - [ ] Larry: create the public `larryaasen/tingra-plug-in-sdk`
          (empty is fine) and extend `TINGRA_RELEASE_TOKEN` to it.
        - [ ] Larry: the first publish, at kit 0.2.0, through Actions → Release
          TingraPlugInSDK (Xcode 27.2 since 2026-11-07, the same as a
          local build here; the runner's 27.2 was the release candidate
          when pinned, so check `xcodebuild -version` in the run's log).
  - [ ] **NDI as an external plug-in bundle**, Tingra Network Video, in its
    own repo (`larryaasen/tingra-network-video`): an NDI input and an NDI
    output, over NDI's own runtime. *Designed 2026-12-07 as Decisions 58–66,
    plus 67 from the spike (PLUGINS.md, "NDI, the first out-of-repo
    plug-in: the design"), all approved 2026-12-10, with 58 and 66 as
    amended 2026-12-09, 68 and 69, approved 2026-12-13, and 70, approved
    2026-12-14; the spike is partly run and open. This repo's pre-spike
    slice of work-list item 1, plus the kit and app half of tally
    (Decision 63), is built 2026-12-08 (PLUGINS.md, "NDI: this repo's
    pre-spike slice as built"). The plug-in's input, with discovery, video,
    and sound, is built 2026-12-17 (PLUGINS.md, "NDI: the input as
    built"), and its output and tally 2026-12-19 (PLUGINS.md, "NDI: the
    output and tally as built").*
    - [ ] Larry: before the release, download the current NDI SDK (§2b),
      answering the form's purpose question as software or an app, and
      refresh the plug-in's headers if they changed. Check the earlier
      download's answer was not a hardware device or a cloud service
      (PLUGINS.md, "What NDI's license asks", §3j).
    - [ ] Optional: leave one NDI input and the NDI output running for an
      hour on one Mac, to see the standard runtime pass 30 minutes. NDI's
      documentation puts that timeout on Advanced SDK trials only.
    - [ ] The spike's open rows (PLUGINS.md, "NDI: spike findings, one
      Mac"): 9, and the remote halves of 1–5 and 7, need a second Mac
      sending NDI. Rows 2 and 10 are done (Decision 68).
    - [ ] With a sender on a second Mac: confirm Tingra.app still needs no
      `NSBonjourServices` (rows 2 and 3 needed none on one Mac), and
      whether `tingra-cli`'s embedded Info.plist needs the local network
      key (Decision 65).
    - [ ] Larry's calls on the input as built: whether standard definition
      video with no color information should be read as BT.601 rather than
      BT.709, the HDR mapping (203-nit white, 1,000-nit peak), and
      premultiplying a source's alpha.
    - [ ] With a second Mac: receive the NDI output there, and light the
      tally of a source it sends.
    - [ ] The release (work-list item 5, Decision 66): signing,
      notarization, the cask with its `libndi` dependency, a build against
      the published SDK, and the 1.0.0 tag of both kits (Decision 29).
  - [ ] **Plug-ins Phase 5, the plug-in gallery** (PLUGINS.md, "Phase 5 —
    the plug-in gallery"): a Plug-in Gallery window listing free plug-ins,
    modelled on VS Code's Extensions view over a signed static index in a
    public repo. *Proposed 2026-09-30 as Decisions 39–50, awaiting
    approval.* Waits on both kits at 1.0.0 (after NDI), Tingra.app
    shipping, and Decisions 35–37.

- [ ] **UVC camera controls: what this slice left open** (UVC.md, built
  2026-10-27: the `TingraUVC` package, the kit's toggle kind,
  `automaticToggleKey`, `section`, and `Input.currentParameters()`, the
  camera input's parameters, and the Tingra Cameras controls panel).
  Finished parts are in DONE.md, under "From “UVC camera controls”".
  - [ ] A camera's controls in the main app: its Input Settings popover
    hung off a mixer strip, and a camera has none. *Built 2026-11-11* as an
    Input Settings button in the layer inspector's Input row, added for the
    time generators (ARCHITECTURE.md, "The time generators"); open until it
    is checked against a camera in the running app.
  - [ ] Auto exposure priority, now that the kit has a choice kind.

- [ ] **Application audio** *(probed 2026-11-09; A1–A9 approved
  2026-11-09, A10–A11 2026-11-10; built 2026-11-11, record in DONE.md)*: one
  running application's sound as an audio input, through a Core Audio process
  tap muted while captured, so it reaches the mix and not the speakers.
  Record and probe results in ARCHITECTURE.md, "Application audio".
  - [ ] Check the Permissions row's Reset on the real app before it ships:
    `tccutil reset AudioCapture` should make macOS ask again the next time
    an application strip is unmuted. (The row's System Settings link was
    checked 2026-11-12; record in DONE.md.)
  - [ ] Settle the record's open questions while building: what a denied tap
    delivers, whether the grant survives a rebuild of the team-signed app,
    and any hardened-runtime entitlement.

- [ ] **Dynamics effects: what is left open** (built 2026-11-11; record in
  ARCHITECTURE.md, "Dynamics effects: gate, compressor, limiter").
  - [ ] Tune the gate, compressor, and limiter defaults by listening, on a
    voice and on an instrument.

- [ ] **Compression settings in the app: what is left open** (built
  2026-11-11; record in ARCHITECTURE.md, "Compression settings in the app").
  - [ ] Larry: review the choices in the record.
  - [ ] Check by hand: record an HEVC take in the running app and play it
    back, and listen to a stream at 320k.

- [ ] **Audio files as media inputs: what is left open** (built 2026-11-11;
  record in ARCHITECTURE.md, "Audio files as media inputs").
  - [ ] Larry: review the app policy in the record.
  - [ ] Check by hand: a music file plays in the running app.

- [ ] **Monitor overlays** *(Decisions 52–57 approved 2026-11-13; slice 1
  built 2026-11-14, slices 2 and 3 2026-11-15)*: safe areas, guides, and checking views a monitor draws
  for the operator alone, each one a plug-in through a new host-tier seam,
  the common ones first party in a new `TingraMonitorPlugIns`. Design in
  PLUGINS.md, "Monitor overlays: the design", and ARCHITECTURE.md, "Monitor
  overlays".
  - [ ] Slice 1, check by hand in the running app: the Overlays submenu on
    both monitors in the main and multiview windows, and the Program menu's
    two submenus; each guide drawn where it should be, crisp on a Retina
    display; the tally border on by default; the 9:16 crop disabled on a
    portrait program; and a toggle surviving a reopen of the project.
  - [ ] Slice 2, check by hand in the running app: the Overlays submenu on
    the input tiles and the layer monitor; Flip Horizontal on preview with a
    layer selected, dragging a body, a handle, and the arrow keys; Blue Only
    over bars; Zebra on a bright input; Show Alpha on a PNG with a cutout and
    on a layer with rounded corners, and disabled on program and preview.
  - [ ] Slice 3, check by hand in the running app: Overlay Settings… from
    a context menu and the Program menu, a guide's color and line width and
    a reset, surviving a reopen; VU Meters on program with tone running,
    and on an input tile; `monitor_overlay_set` from an MCP client.

- [ ] **Left open from “Taking a shot with one click”** (built; record in
  ARCHITECTURE.md, "Taking a shot with one click"):
  - Check by hand in the running app: a click takes with the armed
    transition, an input row still stages, ⌥-click stages, the mode
    survives a relaunch, and the red cue shows only in Take to Program.

## Clock and timing

Found by the 2026-10-03 review of CLOCK.md against the code. CLOCK.md states
the rule each of these breaks or leaves unbuilt.

- [ ] **Left open from “Streamed audio sits behind video by the time the
  destination took to connect”** (fixed 2026-10-04; record in DONE.md, "Clock
  and timing"):
  - **SRT audio leads video by about 100 ms.** Seen while confirming the fix:
    over SRT the beep arrived 98 ms and 119 ms ahead of the flash, with no
    backlog and with a two second one alike, so it is not the pre-`T0`
    defect. RTMP on the same probe reads 10 to 50 ms. Not diagnosed; the
    read-back was the simulator's RTMP side, so first rule out MediaMTX's
    remux by reading the stream back over SRT.
  - **An integration scenario with a flash and a beep.** The probe was a
    throwaway and is gone; nothing in `scripts/integration-test.sh` measures
    A/V offset, and its generators have no sync signal. A flash-and-beep
    generator plus a server side onset check would hold this fix and catch
    the SRT offset above.

- [ ] **Sync offset is designed and unbuilt.** GLOSSARY.md and CLOCK.md
  define it as a persisted setting; nothing applies or stores one, and
  comments in `CameraInput.swift` and `Input.swift` say it joins "when it
  lands". CLOCK.md, "Sync offset" records why a timestamp shift is not
  enough: the compositor and the mixer never read a captured PTS, so the
  offset has to be a delay at the video slot and in the channel queue. Decide
  where it sits on the roadmap.

## Decisions to settle

- [ ] **Left open from “The log file and the Logging settings pane — decided 2026-09-07, built 2026-09-08.”** (done; record in DONE.md):
  - [ ] **Rotation, only if measured.** No rollover ships with the pane. Run
    one real production session on the built app, read the log's size from
    the pane, and hand Larry the number; a size-based rollover is proposed
    only if it says so — instrument before guessing. First data point,
    2026-09-08: 28 KB after about forty minutes of test runs and settings
    clicks, no streaming or recording — not yet the session that decides.

- [ ] **Bundled plug-in shipping next to a bare binary** (referenced from CLI.md
  "Distribution"). ARCHITECTURE.md settles the CLI era — first-party plug-ins are
  compiled in, registering through the same code path the external bundle loader
  will use. Open for when the loader ships: app bundle style layout, staying
  compiled in, or a plug-ins directory installed by the Homebrew formula.

## CI follow-ups

Jobs promised in AGENTS.md "Toolchain & CI" that were deliberately left out of
the first `.github/workflows/ci.yml` because their prerequisites don't exist yet.
Each lists its trigger condition:

- [ ] **API-diff job** (`swift package diagnose-api-breaking-changes` on
  `TingraPlugInKit` and `TingraEventBus`) — add when those packages get their
  first tag; the check diffs against the latest tag, so it has nothing to
  compare until then.

## De-risking
Nothing open.

## Release mechanics

- [ ] **Release Tingra.app** *(all eleven decisions approved 2026-10-13;
  [RELEASE.md](RELEASE.md))*. Slice 1 is the app alone, in a disk image,
  with a `tingra` cask; it shipped as 0.2.0 on 2026-11-23 and installs
  with `brew install --cask`, and what is left of it is the two checks
  below. Slice 2 puts the daemon and the CLI inside the app, closes the
  Login Items item below, and gives the Claude Desktop Extension item its
  bundled CLI.
  - [x] `Tingra --version` and the shared `TINGRA_VERSION` *(built
    2026-10-13; app 927 tests)*.
  - [x] The Developer ID provisioning profile *(Larry, 2026-10-13)*: an
    explicit `com.moonwink.tingra.app` under the legacy prefix, the same
    prefix as development builds, so spike row A is answered. Its
    certificate expires 2027-02-01; regenerate the profile with the
    certificate.
  - [x] Spike rows B and C *(2026-10-14)*: the Release configuration now
    links (`ARCHS = arm64`); CI must archive signed with Developer ID, with
    the app's profile passed as `TINGRA_APP_PROFILE_SPECIFIER`; the exported
    app launches and reads a key a development build filed. The archive
    step's Notes warning is fixed: the embed phase copies into the app
    bundle, not the products directory.
  - [x] Spike row D *(2026-10-14)*: the app and the disk image each
    notarized (Accepted, no issues), stapled, and assessed as Notarized
    Developer ID, including a quarantined copy of the image.
  - [x] Spike row F *(Larry, 2026-10-14)*: development builds keep sharing
    the release bundle identifier; TCC grants move between the two
    signatures, accepted.
  - [ ] Spike row E, Larry's: a clean account's first run of the notarized
    disk image (`dist/tingra-app/Tingra-0.1.4-dev-arm64.dmg`, built by
    `release-app-package.sh --app tingra` on 2026-11-22, or the 0.2.0 image
    from the release).
  - [ ] Larry: with 0.2.0 installed in `/Applications`, run the Xcode build
    and check that Notes starts instead of stalling on "Loading plug-in…".
    The installed app registers a second Notes under the same identifier
    (RELEASE.md, "0.2.0"); a Debug build at `0.2.1-dev` now carries the
    higher version, which may be what the system picks. If it stalls, the
    release build and the development build need different extension
    identifiers or a registration step, which is a decision of its own
    (row F).

- [ ] **Daemon shows the signer's name, not "Tingra", in Login Items & Extensions
  → App Background Activity** *(found 2026-07-11)*. macOS groups a standalone
  LaunchAgent by its **code-signing identity**; with an individual Developer ID
  the certificate's org name is the person's legal name ("Larry Aasen"), so that
  is what displays. Apps that show a product name there (1Password, ChatGPT) are
  app bundles registered via `SMAppService`. **No plist/Info.plist key overrides
  this for a bare CLI** (if `CFBundleName` were used it would already read
  "tingra-cli"). **Fix when the phase-3 `Tingra.app` ships:** register the daemon
  via `SMAppService` (or give the plist `AssociatedBundleIdentifiers =
  com.moonwink.tingra`) so macOS resolves the name to the app and displays
  "Tingra". Resolved by the decision below — once the app bundles the CLI, every
  install path has the app present, so this stops being a CLI-only edge case.
  Cosmetic only meanwhile; the daemon is unaffected.

- [ ] **Package `tingra-cli mcp` as a Claude Desktop Extension (`.mcpb`)**
  *(found 2026-07-11)*. Claude Desktop has no UI form for adding a local stdio
  MCP server by command — connecting Tingra means editing `claude_desktop_config.json`
  (Settings → Developer → Edit Config opens it, but it's still hand-written JSON;
  documented in README.md "Use it from Claude" and the tap README). The only
  genuine no-file-editing path is a **Desktop Extension**: a `.mcpb` bundle
  (manifest + the server) installed via Settings → Extensions → Advanced settings
  → Extension Developer → Install Extension…, or eventually listed in Anthropic's
  extension directory. Scope: an `mcpb`-format manifest wrapping the signed
  `tingra-cli` binary with `args: ["mcp"]`, built and versioned alongside the
  existing packaging pipeline (`scripts/release-cli-package.sh`/`release-publish.sh`). Worth
  revisiting once `Tingra.app` exists (previous item) — the extension could point
  at the app-bundled CLI rather than a separate artifact. Not started; a real
  scoped project, not a quick add.

## Generator plug-ins

Issues found in a 2026-07-07 review of `packages/TingraGeneratorPlugIns` (see
GeneratorPlugIn.swift and the Bars/Alignment/Pluge/Tone generators). All three
fixed together on 2026-08-06.

Nothing open.

## Housekeeping

- [ ] **Tingra needs a logo** *(added 2026-10-04)*. One mark, used everywhere
  the project shows its face: the GitHub repository
  (https://github.com/larryaasen/tingra — the README header and the social
  preview image), the macOS app (the `Tingra.app` icon, the About window),
  and other places as they come up (the Homebrew tap README, the
  `tingra-plug-in-sdk` repository, the `.pkg` installer, a future website).
