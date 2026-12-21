# Tingra Glossary

The canonical vocabulary for Tingra, for both users and developers. These terms are used consistently everywhere: the engine, `tingra-cli`, MCP tool names, documentation, and the app UI. Tingra draws its language from Apple Pro apps (Final Cut Pro, Logic Pro, Motion) and broadcast production. If a word here conflicts with a word you know from another tool, the word here wins in anything Tingra ships.

## The hierarchy

**Project > preset > shot > layers.**

A project is the saved file for an entire show. A project contains presets. A preset is a long term collection of settings you switch between while live. A shot is one composition within a preset, the unit you switch between while live. Layers stack inside a shot. All of it is saved in the project.

## Media and composition

**Input** — anything that produces video or audio frames for the pipeline: a display, a window, an application, a camera, a microphone, a media file, a network feed, or a generator. Inputs are discovered, connect and disconnect at any time, and normalize to a common GPU resident frame type.

**Application** — an input that captures one running application's sound, audio only: a music production app, a browser playing a video, a soundboard. Chosen rather than discovered: the operator adds the application to the project, and its channel strip arrives muted. While it is captured the application is kept off the Mac's speakers, so its sound reaches the program and not the room, unless its input setting says otherwise. An application that is not running is a dormant input, like a disconnected microphone.

**Generator** — an input that synthesizes its content rather than capturing it: test patterns, color bars, solids, counters, placeholder frames.

**Media** — an input whose content comes from a file the operator added to the project rather than from a device or a generator: a still image, a video file, an audio file, a text or Markdown document. Each media type is its own plug-in, so a new kind of content is one more plug-in, not a change to the engine (planned at roadmap step 10).

**Layer** — one positioned element inside a shot: an input, a title, or an overlay, with its own transform (position, scale, crop) and effects. Layers stack in a defined order.

**Layer tree** — the data structure holding a shot's layers and their ordering, transforms, and effect chains. The compositor renders the layer tree to a single frame.

**Shot** — a composition within a preset: a specific arrangement of layers designed to be taken to program, cut away from, and returned to. Shots are quick to create and switch, but not short-lived: a shot is persisted with its preset in the project document, layers and all, and outlives any number of takes — only its time on air is brief. A shot is **authored** when the operator made it — added it, duplicated one, renamed one, dropped or chose an input to make one, or received it in a new project's seeded arrangement — and **transient** (recorded as `automatic`) when the app made one to stage an input the operator clicked, naming it after that device. The distinction is lifecycle as well as provenance: an authored shot persists in the preset and is listed everywhere shots are; a transient shot lives only while it is staged, is never written to the document, and appears only as the shot bank's dashed tile — it becomes authored when the operator keeps it, edits it, or takes it to air, and is discarded when they stage something else.

**Shot bank** — the row of shot tiles in the main window's Shots panel: one thumbnail tile per shot of the active preset, in switcher order, tally-bordered, clicked to stage (or to take, in the Take to Program switching mode). It is the switcher's row of shot buttons with a picture on each, and the place an input becomes a shot — by drag from the sidebar, by the Add Shot menu behind the plus button beside the Shots panel's title (the same items the Shots menu and the sidebar's Shots section header offer), or as the dashed transient tile a sidebar click stages.

**Panel** — one rounded rectangle in the main window's column, titled in its header: Monitors, Shots, Transition, Layers, or Mixer. Panels sit in rows of up to three **stacks** side by side, a stack being one panel or several one above the next, such as Shots over Layers beside the Mixer; the View menu's **Panel Layout** picks a built-in arrangement (Standard, Side by Side, Mixer Focus, Tall Mixer) and hides or shows any panel but Monitors, whose preview monitor can be hidden on its own, and **Arrange mode** moves them. The arrangement is kept per Mac, not in the project. Not to be confused with a **pane**, which an app-tier plug-in contributes to a sidebar.

**Arrange mode** — the main window state, entered from View > Arrange Panels, in which panels move instead of working: drag a panel to a new place, including above or below another panel to stack them, or select one and use the arrow keys (Option-Left and Option-Right stack it with its neighbor), and drag the split between two panels of a row to resize them; then click Done or press Escape. Panel controls do nothing until it ends, so a show is never rearranged by accident.

**Inspector** — the pane in the main window's trailing sidebar holding the selected layer's controls: its input, its position and size in program pixels or percent, placement presets, opacity, and its effect chain. Shown or hidden with ⌥⌘I or the toolbar's trailing button; empty until a layer is selected in the layer list or on the preview monitor.

**Library** — the pane at the bottom of the trailing sidebar, under the inspector and behind a draggable splitter, listing the files a show produces and uses in three tabs: media, snapshots, and recordings. One list shape for all three — thumbnail, date, size or duration, Quick Look, Reveal in Finder, and the tab's own way to let go of a file (Remove from Project for media, Move to Trash for snapshots and recordings). All three tabs are built (roadmap step 10).

**Preset** — a long term, persisted collection of settings you switch between during a live session and keep across sessions: its shots, layer arrangements, audio configuration, and connected inputs. Switching presets is seamless and does not interrupt what is already playing out.

**Camera preset** — in Tingra Cameras, a named, saved set of one camera's control values (brightness, white balance, exposure, focus, pan, tilt, zoom) that the operator **recalls** to select that camera and give it those values. One camera preset may be the **default**, applied at launch when its camera is the one opening; there is none until the first is saved, which becomes it. Kept for the operator in `camera-presets.json`, not in a project. Always qualified as a *camera* preset outside that app, because a plain *preset* is the composition term above (docs/UVC.md, "Camera presets").

**Project** — the saved document for a whole show: every preset, destination configuration, and setting needed to reopen the show exactly as it was. Tingra saves a project as a `.tingraproject` file (JSON inside). The app keeps one project open at a time and autosaves it; the File menu creates, opens, and saves it as a new file, and a launch reopens the project that was open last (the default project on a fresh install).

**Effect** — a processing step applied to media in the engine. A **video effect** applies to a layer, a shot, or the program: color adjustment, blur, a frame (rounded corners and a border), a crop, keying, stylization. An **audio effect** applies to a channel strip: gain, filtering, the dynamics effects (gate, compressor, limiter), and (later) EQ. **Filter** is the interchangeable term for a single video processing unit; an effect may chain several filters. Effects are plug-ins, so first- and third-party effects register through one seam.

**Fader** — a channel strip's or the monitor's level control: a vertical slider read in decibels, with silence at its bottom stop and unity (0 dB) three quarters of the way up its travel, where a double-click returns it. A strip's fader reaches +6 dB; the monitor's tops out at unity, since it only scales what the operator hears. The stored value is the linear gain the fader stands for, never the decibel figure.

**Parameter** — one adjustable setting a plug-in declares for something it registers — an effect's gain, a generator's frequency, an output's stream name — as a descriptor (key, name, range, default, unit, scale, or a color) the host draws a control from without knowing the plug-in. Every host-tier registration may declare parameters; the values persist with the thing they belong to (the effect's chain slot, the project's entry for the input, the destination, the recording file), never in the plug-in.

**Effect chain** — the ordered effects applied to one thing: a channel strip's audio chain, a layer's video chain. Order is signal order — each effect processes what the one before it produced — and the chain persists with the thing that owns it. An audio chain sits post-intake and pre-fader, so it shapes what the strip's meter reads and what its fader rides.

**Title** — a text graphic rendered by the engine: lower thirds, headings, tickers, credits.

**Overlay** — a graphic or input displayed on top of the program, independent of the current shot: a logo, a frame, an alert, a persistent title. Viewers see it; a **monitor overlay** (below) is the operator's alone.

**Transition** — the move from one shot or preset to the next. Types: **cut** (instant), **dissolve** (crossfade), **wipe** (directional reveal), and **shader** (a custom Metal-shader reveal, chosen from the built-in menu: **iris**, **diagonal**, **blinds**). A shot may carry a **default transition** — the transition it is taken with unless the operator overrides it with an explicit choice; a shot with no default is taken with a cut.

## Buses and monitoring

**Program** — what viewers see and hear: the composited, mixed result that feeds compression, recording, and every destination.

**Program format** — the size and frame rate the program is composited and delivered at, chosen per project from the Program menu (named sizes from SD to 4K, portrait included, or a custom even size; 24 to 60 frames per second). Changes apply live at a tick boundary and are refused while streaming or recording. Layer frames are normalized, so shots survive a format change; a change of aspect stretches what was placed for the old canvas (planned at roadmap step 10).

**Preview** — the staging bus: where the next shot or preset is composed and checked before being taken to program. Nothing on preview is visible to viewers.

**Switching mode** — what picking a shot does, set for a whole show on the transition panel. **Stage on Preview**, the default, stages the shot, and Take or Cut is the one step to program. **Take to Program** takes the shot to program at once with the selected transition, from a shot bank tile, a Shots menu item and its ⌘1–⌘9, or a sidebar shot row; ⌥-click, or Stage on Preview in the shot's context menu, stages it instead. A sidebar input row stages in both modes, and a take in this mode leaves preview holding what is staged. The mode is remembered per Mac and is not part of the project.

**Multiview** — a single view that tiles program, preview, and all inputs at once for monitoring. It is a monitor, not a bus: nothing is fed from it and nothing is taken out of it, and it tiles only the inputs already running — opening it never starts a device.

**Tally** — the lamp on an input's tile saying where that input is, wherever tiles and lamps are shown (the multiview window's input tiles, the main window's shot bank, and the sidebar's rows): **red** when it is contributing to what viewers see (including the outgoing half of a transition still on screen), **green** when it is contributing to the shot staged on preview, unlit when it is running but on neither bus. Red wins over green. Borrowed from the tally light on a studio camera, and it answers the same question.

**Monitor** — an operator-facing view or output of a bus: the on-screen program and preview monitors, and the **audio monitor** — the program mix played to an output device the operator chooses, at a monitor level, so they hear what viewers hear (or, while a strip is soloed, only the soloed strips). Nothing a monitor shows or plays reaches viewers, and no monitor control changes what does: the monitor level is the operator's own listening volume, never a stage of the program.

**Monitor overlay** — something a monitor draws over or in place of its picture for the operator alone: a safe area, a crop guide for another aspect ratio, a center cross, a tally border, or a view for checking the picture such as blue only or zebra stripes over highlights. Turned on per monitor from the **Overlays** submenu of its context menu, or from the Program menu; each one is a plug-in. It never reaches the program, a destination, a recording, or a snapshot. Which are on is saved with the project. Always qualified as a *monitor* overlay outside that submenu, because a plain **overlay** is an on-air graphic (PLUGINS.md, Decisions 52–57).

**Snapshot** — a still image of whatever frame a monitor is showing — program, preview, a multiview tile, or a layer monitor — saved as an ordinary image file and listed in the Library's Snapshots tab. It is the monitor's frame without its monitor overlays. The command is **Save Snapshot** — never "take", which is the switcher's verb — from a monitor's context menu, the Program menu (⌥⌘S for program), or the Layer menu. Snapshots are PNGs in `~/Pictures/Tingra Snapshots` by default (chosen in the General settings pane), named for what was saved and when (`Tingra Program 2026-09-10 14.03.12.png`). Being a still, a snapshot goes onto a layer through the Library's Add to Media.

**Sidebar** — one of the main window's side containers, named for where it sits: the **leading sidebar** on the left (presets, shots, inputs, media, destinations) and the **trailing sidebar** on the right (the inspector over the Library). A sidebar is a generic container; the **panes** inside it are whatever the window puts there, and a pane may move from one sidebar to another — or to a bottom sidebar, should one arrive — without changing what it is (Larry, 2026-09-10).

**Status bar** — the strip across the bottom of the main window and the multiview window saying whether the program is being **recorded** and whether it is being **streamed**, with the recording's elapsed time and the stream's delivery rate — and, only while it is on, that the **master is muted**. It reports and never acts: every control that starts or stops either one lives in its own panel. Shown by default; the View menu (⌘/) hides it. A plug-in's **status items** ride at its trailing end.

**Master** — the program mix's final stage: what leaves the mixer once every channel strip has contributed. V1 has one bus, so the master *is* the program mix; the master meter reads it post-fader.

**Master mute** — the master stage that takes only the program's **sound** off air while its picture keeps going: the stream, the recording, and the monitor go silent, the strips keep their settings and their devices, and unmuting brings back exactly the mix that was there. A latch like fade to black, and independent of it — the two multiply, so neither undoes the other. Session state: a show never reopens muted, and while the master is muted the status bar says so. Not a master fader: there is still no master level (decided 2026-10-28).

**Fade to black (FTB)** — the master stage that takes the whole program off air: it ramps the picture to black and the master to silence together, then **latches** there until the operator brings it back up. Not a transition — a transition is the move from one shot to the next, while FTB holds across shot switches: taking a shot while black changes what is behind the fade, and fading back up reveals whatever is on program then. It sits downstream of the layer tree and every channel strip, so everything fed from program inherits it — destinations, recordings, and the program monitor alike. Preview, multiview, and the strip meters stay live behind it: the operator keeps working while viewers see and hear nothing.

## Audio

**Mixer** — the audio surface of the engine: combines the audio inputs the operator has added to it, one channel strip each, into the program mix. A connected input is not on the mixer until it is added.

**Channel strip** — one input's slot in the mixer: its level, mute, pan, meter, routing, and audio effect chain.

**Solo** — a strip's listen button: while any strip is soloed, the audio monitor plays only the soloed strips, before their faders, instead of the program mix. It never changes the program mix, the stream, or the recording. Several strips can be soloed at once; Option-click solos one alone. Session state, never saved.

**Gate** — an audio effect that turns a channel strip down while its signal is under a threshold, so a microphone's room noise is gone between sentences. It opens at the threshold, closes a little under it once the signal has stayed there for the hold time, and a closed gate turns the signal down by its range.

**Compressor** — an audio effect that evens out a channel strip's level: what rises over the threshold is turned down by the ratio, and makeup gain raises the result. It is the audio staple, not **compression** (Delivery), which is encoding; the effect is always called a compressor, never "compression".

**Limiter** — an audio effect that holds a channel strip's signal at or under a ceiling. It limits the strip it sits on: its chain runs before the fader, and it does not limit the program mix, which is the sum of every strip.

**Audio follows video (AFV)** — a channel strip setting under which the strip feeds the program mix only while its input is in the program shot: staged on preview, or on no bus at all, it contributes nothing, and a take brings its sound up with its picture — at once on a cut, crossfaded over a transition's duration. Mute still wins. On by default for a video file's or a network feed's sound, off for microphones and generators, so that sound comes and goes with its picture while a microphone stays live across takes. The strip's device keeps running and its meter keeps reading while it is off program; only its contribution to the mix is gated.

**Meter** — a level display measured at each mix tick: the block's peak and RMS. A **strip meter** is **pre-fader** — it reads what the strip delivers to the fader, after intake and the strip's effect chain but before its level, pan, and mute — so it answers "what is this input delivering" and holds steady while the operator rides the fader. The **master meter** is **post-fader** and stereo: it reads the program mix itself, after every strip's chain, level, pan, and mute, so it shows what is actually going out and reveals the stereo image a hard-panned strip leaves behind. A meter's **peak hold** is the loudest sample since the operator last reset it, shown as a figure in dBFS above the meter and red once it reached full scale.

**Routing** — where a channel strip's signal goes: the bus its audio feeds. V1 has exactly one bus — the program mix — so a strip's routing is its membership in the preset's audio configuration: the authored channels, persisted with their level, pan, and mute, that the mixer rebuilds its strips from. Sends and additional buses are later.

## Timing

**Master clock** — the single time reference every timestamp in the engine is expressed against: the host time clock. Owned by the host as part of frame transport; no component compares times from two different clocks. See CLOCK.md.

**Timebase** — a timeline positioned on the master clock, such as a session's timeline starting at its `T0`. Every sink shares the session timebase so video and audio interleave correctly.

**Program tick** — the host's pacing heartbeat, firing at the program frame rate on absolute master clock deadlines. Each tick, the compositor pulls the latest frame from every input, renders the current shot, and stamps the program frame with the tick's time. Inputs feed the tick; nothing but the tick drives the program.

**Mix tick** — the mixer's pacing heartbeat, the audio counterpart of the program tick: it fires once per program audio block on absolute master clock deadlines, on its own tick stream from the same clock. Each tick, the mixer consumes one block from every channel strip's queue, sums them into the program mix, and stamps the block with the tick's time. A late mix tick catches up rather than skipping, so program audio stays contiguous. See CLOCK.md.

**Sync offset** — a signed millisecond adjustment applied to timestamps to correct unequal capture chain latency: a global A/V offset, plus per input offsets. A persisted, first class setting. Designed and not yet built; see CLOCK.md.

## Delivery

**Compression** — turning composited frames and mixed audio into an encoded bitstream (hardware H.264/HEVC). A compression session is configured per destination or recording.

**Recording** — writing the program to a local file, independent of streaming. The app records into `~/Movies/Tingra Recordings` by default (chosen in the Recording settings pane), each take named for the moment it starts, and lists that folder in the Library's Recordings tab.

**Output** — the engine component that sends compressed program media out of Tingra, to destinations or to a recording.

**Destination** — a configured target the program streams to: a streaming service ingest point, a custom server, or a local endpoint. A destination **belongs to the operator, not to a project**: its name, URL, and stable id are saved once in the destination store and are the same in every project, because a Twitch account is not per-show. A project *references* the destinations it streams to by id and records only whether each is enabled for that show. The stream key is never part of either document, living in secure storage under the destination's id.

**Destination template** — a well-known destination a new one can start from: a service's name ("Twitch"), its published URL, and the page where its stream key is found. Contributed by the streaming output plug-in that can reach it, and shipped with the release — never fetched. A template is not a destination: picking one adds an ordinary destination with the name and URL filled in, which keeps no link back to the template. Not a *preset*, which is a composition term (see DESTINATIONS.md, "Destination templates").

**Multiple destinations** — sending the program to several destinations simultaneously. It is **one stream fanned out**, not several streams: one capture, one composite, one timeline, one session. Each destination is a **leg** of that session, with its own connection and its own reconnect budget, so losing one leaves the others on air. Per-destination compression settings are a later iteration; today every leg carries the program's settings.

## Control and automation

**MCP tools** — the engine's controls exposed to AI agents through the built in MCP server (`tingra-cli serve` / `tingra-cli mcp`, see CLI.md and MCP.md). Every capability of the engine is reachable as a tool. App-tier plug-ins call the same tools over the app's own MCP endpoint (PLUGINS.md, Decision 10).

**MCP resources** — what the engine lets an MCP client *observe*, as tools are what it lets a client *do*: JSON documents at stable `tingra://` URIs (`tingra://session`, `tingra://program`, `tingra://inputs`) that a client reads and subscribes to, told of each change and never polling (MCP.md, "Resources and the program tools"). A resource carries value types and identifiers only, never an engine object.

**Daemon** — the persistent engine process run by `tingra-cli serve`: the one owner of the session, the pipeline, and the TCC identity. launchd managed and socket activated in the product path; every other process (the `mcp` proxy, scripts) is a client of its Unix domain socket. See MCP.md.

**Macro** — a saved, replayable sequence of engine actions: switch preset, start recording, enable an overlay, begin streaming. Macros can be triggered manually, by an agent, or by an event.

**Streamed session** — one stretch the program was on air: from the moment a stream starts publishing to the moment it ends, however many destinations it fanned out to. A start that every destination refused is not a streamed session. Numbered from 1 in the order they went on air. Distinct from the engine **session** below, which is the engine's live state whether or not anything is streaming.

**Stream history** — the kept record of every streamed session: its number, the destinations it went to, when it started and ended, and the program format, with the session count and the total time on air over all of them. Operator-global, like the saved destinations, and shown in the Streaming settings pane.

**Session** — the live running state of the engine in the persistent process: which inputs are active, what is on program and preview, what is streaming and recording. The session survives across individual tool calls.

## Events and observability

**Event bus** — the host's structured event spine: every part of the engine and every plug-in reports what happens (errors, stream state, device changes, stats) as events on the bus, and sinks turn them into logs, CLI output, and status. Always called the "event bus" in full — an unqualified "bus" means program or preview. Carries the control plane only, never per frame traffic. See EVENTS.md.

**Sink** — a subscriber to the event bus that delivers events somewhere: the system log, the CLI console (human or `--json`), a log file, or MCP status. Code emits events; only sinks produce log output.

**Event group** — the routing axis of an event: what kind it is (`app`, `error`, `event`, `network`, `tap`, `trace`). Generic across any application, closed, and stable; sinks route and level events by group.

**Event domain** — the attribution axis of an event: which part of the system emitted it. Well known domains mirror the engine services (`capture`, `output`, …); third party plug-ins use their plug-in identifier. Open ended by design.

**Log session** — the four-digit identifier every human log line carries in square brackets (`[0042]`), incrementing exactly once per cold start, so it anchors which process wrote which lines in an interleaved log file (see EVENTS.md, "The human log line format"). Not to be confused with the engine **session** above — a log session is purely a logging anchor.

**Log file** — the one text file the app's file sink appends every event to, in the human log line format, at `~/Library/Logs/Tingra/Tingra.log`: always on, every group, append-only, cleared by hand from the Logging settings pane and shared from there as a dated snapshot (see EVENTS.md, "Sinks"). Kept by Remove All Data. The CLI's `--log-file` writes the same lines to a file of the caller's choosing.

**Log window** — the app's window for reading the log file (Window ▸ Log): the file's most recent lines, followed live while the window is open, filtered by level, taps, domain, launch, and search. It reads the log file rather than keeping a copy, so it shows exactly what Share Log File hands over, earlier launches included. A window rather than a pane, because a log wants width and stays open across projects (decided and built 2026-09-12; ARCHITECTURE.md, "The log window"). Also opened from the Logging settings pane's Show Log.

**Error identifier** — the stable, machine-readable code every `error` event carries in its `identifier` param (`inputNotFound`, `authorizationDenied`, …), alongside a human `message` whose wording may change. Exit codes and MCP tool errors key off identifiers, never message text. The registry lives in CLI.md ("Error identifiers"); identifiers are append-only and never renamed.

## Extensibility

**Engine** — the whole media and control core: the host plus every loaded plug-in, organized as services (capture, composition, audio, compression, output, plug-in, MCP/control, platform — see ARCHITECTURE.md, "Engine services"). The engine has no UI; every front end — `tingra-cli`, AI agents over MCP, and eventually the app — is a client driving it through host-exposed protocols, never a fork of its pipeline. In the product path one engine runs per user, owned by the daemon; the **session** is its live running state.

**Plug-in** — a separately built bundle that adds capability to the engine: inputs, generators, effects, transitions, outputs, automation. Note the spelling: always "plug-in," the one sanctioned hyphenated word in Tingra writing. All of Tingra's own features are built as plug-ins that ship with the product; third party plug-ins use the identical protocol and registries. A plug-in has up to two halves, one per **tier** (below); an app-tier half is, in Apple's terms, an ExtensionKit extension, but in Tingra prose it is still a plug-in — **"extension point"** is used only where it is Apple's API (the app declares one to the system), and **"tool"** stays reserved for MCP tools, never for something a plug-in adds to the app.

**Tier** — which half of a plug-in a piece is, named for who hosts it. The **host tier** is loaded in process by the host's loader through `TingraPlugInKit` — inputs, generators, media, effects, outputs, MCP tools — and runs wherever the engine runs: the CLI, the daemon, and the app alike. The **app tier** is an ExtensionKit extension the app alone hosts out of process through `TingraAppPlugInKit` — panes, commands, settings panes, storage — so third party UI code never runs in the process that owns the compositor, the mixer, or the stream keys. A plug-in is host-only, app-only, or both, and both halves share one plug-in identifier (PLUGINS.md, Decision 1).

**Safe mode** — a launch that loads none of the plug-in bundles the operator installed, and changes nothing else: the plug-ins built into Tingra load as usual, app-tier plug-ins are untouched, and nothing is saved. It lasts that one launch. It is entered by holding Shift as the app opens, by choosing Open in Safe Mode when the app offers it after a run that ended unexpectedly with plug-ins loaded, or with `--safe-mode` on a CLI command. The main window's subtitle ends in "Safe Mode" while it lasts. Distinct from a plug-in that is **turned off**, which stays off at every launch, in every front end, until the operator turns it back on (PLUGINS.md, Decisions 31–34).

**Host** — the minimal core that is not a plug-in: the plug-in loader and lifecycle, the registries, frame transport, the session, the event bus, logging, secure storage, and authorization.

**Registry** — the seam where plug-ins attach: each capability type (inputs, effects, transitions, outputs, tools) has a registry that plug-ins register implementations into and the engine resolves from. The app tier adds its own beside them — a pane registry, a command registry, a settings registry — filled from descriptors before any plug-in runs. Always "registry": never "contribution point" or "extension point" for the thing a registry already is.

**Pane** — a view an app-tier plug-in contributes to a sidebar or to the Settings window. The app hosts it in shared chrome — a disclosure header carrying its title and symbol in the trailing sidebar, a row in the Settings source list — and the plug-in's own extension process draws what is inside, so every pane looks like it belongs without any author matching the chrome by hand. Distinct from the panes the app itself puts in a sidebar (the inspector, the Library), which are the same kind of thing without the process boundary.

**Command** — a menu item an app-tier plug-in contributes: always under the **Plug-ins** menu, in a submenu named for its plug-in, rendered from its descriptor before the plug-in has run. Invoking it launches the plug-in if it is not running; the app emits the `tap` for the click, then forwards the command, and the command's own effect is the plug-in's event.

**Plug-in window** — a window an app-tier plug-in contributes: a pane hosted in a window of its own instead of a sidebar, for a surface that wants room or a second display (a rundown). The app supplies the window — title, Window-menu entry, restored frame — and the plug-in's process draws inside it. Opened by a command of the same plug-in that names it; one window per declaration, so opening it again brings it forward.

**Bus monitor** — a monitor an app-tier plug-in puts in its own pane or window: the program or the preview drawn from the app's own frames, handed to the plug-in's process without a copy. Like every monitor it shows a bus and changes nothing; it follows the bus only while it is on screen. Program and preview are the buses offered — not an input, not multiview.

**Status item** — one reading an app-tier plug-in contributes to the status bar: a symbol the manifest declares and a short text the plug-in sets while it has something to report. The app draws it, in the bar's own style at the trailing end, so no plug-in's reading competes with *Recording* or *Live*. Like the rest of the bar it reports and never acts, and it leaves the bar when its plug-in stops running.

**Descriptor** — the static, `Codable` declaration of a pane, a command, a keyboard shortcut, a settings pane, a window, or a status item in a plug-in's manifest: what the app reads to register the thing and draw its menu item or header before the plug-in runs. A descriptor says what a plug-in offers; the plug-in's process supplies the behavior when asked.

**Manifest** — what an app-tier plug-in declares about itself, as one dictionary: its identifier, its name, its pane, command, and settings pane descriptors, and its activation conditions. It lives in the extension's Info.plist as the `TingraPlugIn` dictionary under `EXAppExtensionAttributes`, beside the extension point identifier ExtensionKit reads, so the app registers a plug-in at discovery with no process launched — and a manifest that does not decode is reported as an error naming the extension and the key, never a silently missing menu.

**Activation condition** — a bus event named in an app-tier plug-in's manifest that wakes the plug-in: the app launches its process on the first event meeting the condition, pane or no pane, and reports each such event to it, so a tally-light bridge with no view still comes alive when the stream starts. Written as the event's name, optionally qualified by one param and its value (`stream.started`, `device.connected:kind=camera`). The third way a plug-in's process starts, beside a pane shown and a command invoked (PLUGINS.md, Decision 6).

**Seam** — a deliberate protocol boundary where one implementation can be swapped for another without the code on the other side changing. `Input` is the seam for capture frameworks, `StreamingService` for streaming output (HaishinKit lives behind it), `EngineClock` for time, and a registry is the seam where plug-ins attach. A seam is both an isolation point (only the code behind it imports the underlying framework or library) and a test point (tests substitute generators, mocks, or a synthetic clock there). Borrowed from software engineering, where a seam is "a place where you can alter behavior without editing code in that place."

## System

**Authorization** — the state of the system permissions Tingra needs: Screen Recording, Camera, and Microphone. The engine reports authorization status and requests access; it never assumes it.

**Device connection and disconnection** — inputs appearing and disappearing while running (a camera unplugged mid show, a display added). The engine treats this as a normal event, not an error.

## Coming from other streaming software?

A rough translation for the concepts you already know:

| Elsewhere | Tingra says |
| :-------- | :---------- |
| Source | Input |
| Scene | Shot |
| Scene collection | Preset (roughly; a Tingra project can hold several presets) |
| Filter | Effect / filter |
| Studio mode preview/program | Preview / program (same idea) |
| Encoder | Compression |
| Stream (service settings) | Destination |
| Plugin | Plug-in |

## Words Tingra does not use

Source, scene, egress, ingest, fanout, encoder (as a component name), hot plug, permissions (for device access), and extension (for plug-ins). Each has a replacement above. One boundary exception: external protocols and services keep their own vocabulary at the boundary (a streaming service's "ingest endpoint" stays an ingest endpoint, an RTSP "source" stays a source in that protocol's terms), but everything becomes an input on Tingra's side.
