# Events and Logging

How Tingra observes itself. This document defines the event bus — the structured event spine every part of the engine reports through — and the sink model that turns those events into logs, CLI output, files, and MCP status. Vocabulary follows GLOSSARY.md; the terms defined there (**event bus**, **sink**, **event group**, **event domain**) originate here.

The event bus is **host infrastructure**, not a feature service or a plug-in (ARCHITECTURE.md already lists it in the host). Apply the host test: remove the bus and every plug-in loses its voice — no errors surface, no stats flow, nothing reaches a log. It sits beside the clock (CLOCK.md) and secure storage as a cross cutting host component.

The design adopts the `EventBusBasics` pattern (a proven personal package of Larry's): a single `EventBus` publishes structured events, and independent subscribers — the sinks — fan them out. Logging is not something code does; it is something a sink does with events that code emits.

## Design principles

1. **Code emits events; sinks decide what becomes a log line.** No engine or plug-in code ever formats a log message, opens a log file, or imports a logging framework. It calls the bus. Every destination for that information — OSLog, the CLI console, a file, an MCP tool result — is a subscriber.
2. **Two orthogonal axes: group and domain.** The **group** says what kind of event it is (error, trace, tap, …) and drives routing and severity in every sink. The **domain** says which part of the system emitted it (capture, output, a plug-in) and drives filtering and attribution. Neither axis leaks into the other: groups stay generic across any app; domains stay Tingra specific.
3. **Control plane only.** The bus carries session, stream, device, and error events plus periodic stats — never per frame traffic. At 30 fps across several inputs, frame events would flood every sink; frames belong to the host's frame transport, full stop. A failure that repeats on the frame path is per frame traffic too — see "Reporting a repeating failure" below for how it becomes control plane.
4. **Secrets never ride the bus.** See Redaction below.

### Reporting a repeating failure (decided 2026-08-06, after a stalled generator proved indistinguishable from a hang)

Principle 3 bans per frame traffic, and a failure *on* the frame path is per frame traffic: a generator whose pixel buffer pool is exhausted fails on every tick, so reporting each occurrence would put 30 error events per second per input on the bus — precisely the flood the principle exists to prevent. The generators' original answer was to drop the failure silently and skip the tick, and that is the worse end of the trade: an input producing nothing, with nothing on the bus, looks exactly like a hang. An observability spine may bound what it reports, but it may never leave a stopped thing unnamed.

**Report the state transition, not the occurrence.** A repeating failure is an *episode* with two edges, and only the edges are control plane:

- **Entering the stalled state** — the first tick that produces no output — emits one `error` event naming the cause.
- **Resuming** — the first tick that produces output again — emits one `event` carrying how many ticks were skipped while stalled.

That is two events per episode however long it runs, so the cost is bounded no matter how badly or how often something breaks. An episode that never resolves emits its one `error` and then stays quiet, which is right: the operator has been told once, with a reason, and the missing resume line is itself the standing signal that it is still down.

**The cause recorded is the first one.** A second cause appearing inside an open episode is not re-reported — re-reporting on every change of cause would reintroduce the unbounded case this rule exists to close, and the first cause is the one that actually started the episode. Recovery closes the episode; the next stall reports its own cause afresh.

**Tracking is per stream, not per input.** The failing resource — a buffer pool, a format description — belongs to the renderer living inside one consumer's synthesis task, so two consumers of the same generator stall and recover independently, and each reports for itself.

First applied to the generators as `generator.stalled` and `generator.resumed` in the `capture` domain (params: `id`, `reason`, and a numeric `status` where the framework gave one; `skipped` on resume). The shape is deliberately generic — it suits any tick-paced producer that can fail the same way on every tick, not generators specifically.

The compositor applies it second, per bus: `program.stalled`/`program.resumed` and `preview.stalled`/`preview.resumed` in the `composition` domain (params: `reason` — `pixelBufferPool`, `pixelBuffer`, or `render` — and a numeric `status`, the Core Video status or Core Image error code; `reason` and `skipped` on resume). A `render` stall is Core Image unable to finish a frame, most often because it could not allocate an intermediate `IOSurface` under memory pressure — the condition that aborted the process before the renderer moved to Core Image's throwing render-destination API. Each bus reports for itself because program and preview render in separate passes; a bus nobody is watching renders nothing, so its open episode stays open until it renders again.

### Stream statistics: the readout and the log (decided 2026-10-01)

A streaming panel wants a fresh figure every second; a log wants a record of how delivery went. One `stream.stats` cadence cannot serve both: at the panel's rate the log grows by a line per destination per second, and at the log's rate the panel goes stale. So the two are split at the session, not filtered at a sink.

- **The readout is not the bus.** With `StreamSession.Policy.liveStatistics` on, the session reads every live leg's counters once a second onto `StreamSession.liveStatistics`, an `AsyncStream<[LegStatistics]>` that keeps only the newest reading and finishes when the run does. It is a display's feed, like the mixer's meter stream, not a control plane event. A leg that is reconnecting or lost is left out, and the app's panel fills in numbers only for a destination its own bus events call live, so a reading can never bring a row back to Live.
- **The log line summarizes its window.** The same once-a-second tick closes a `stream.stats` window: the first `statsFirstWindowSeconds` after the start (10 by default — changed from 1 on 2026-10-03, because a connection's first second carries its handshake and first keyframe and misstates the stream; ten seconds lets delivery settle while still giving the log opening figures without waiting out a whole interval), then every `statsIntervalSeconds` after it. Each line reports the window rather than the one reading that landed on its tick: `bitrate` is the bytes delivered over the window's length on the master clock, `fps` the readings' average, `minFps` the dip an average would hide, and `window` the seconds it covers. A counter that went down (a reconnect's fresh connection) counts as fresh delivery, not negative. An output that reports connected receivers (an NDI output) adds `receivers`, the count at the window's latest reading; for every other output the key is absent.
- **The app logs once a minute** (`EngineModel.streamStatsLogIntervalSeconds`, 60): a 16 minute stream writes 16 stats lines per destination instead of 193.
- **The CLI and the daemon are unchanged.** `liveStatistics` is off by default, so `--stats-interval` and `stream_start`'s `statsInterval` keep emitting one instantaneous reading per interval, exactly as CLI.md defines it; for the CLI the console line *is* the readout.
- **Rejected:** a sink that drops most `stream.stats` lines (a sink would have to know what an event means, and the log would keep arbitrary readings rather than a summary), and a once-a-second `stream.stats` at a lower level (the file sink records every group, so the log would grow five times faster).

## The event

An event has five parts (sketch follows `EventBusBasics`, adapted to Tingra's rules):

| Field | Type | Meaning |
| :---- | :--- | :------ |
| `group` | closed enum | What kind of event: `app`, `error`, `event`, `network`, `tap`, `trace`. |
| `domain` | open, string backed | Which part of the system: an engine service or a plug-in identifier. |
| `name` | `String` | Dotted lowercase identifier, e.g. `stream.started`, `device.disconnected` (letters, digits, `_`, `.`). |
| `params` | `[String: EventValue]?` | Structured payload; `EventValue` is a small `Sendable`, `Codable` enum (string, int, double, bool). |
| `from` | `String` | Call site, captured via `#fileID`/`#function` default arguments. |

### Groups (the routing axis — generic, closed, stable)

The six groups come from `EventBusBasics` unchanged; they are deliberately application agnostic, so every sink can route any event without knowing the domain that produced it:

| Group | Meaning | Default sink level |
| :---- | :------ | :----------------- |
| `app` | Process lifecycle: launch, version, shutdown. | info |
| `error` | Any error. | error |
| `event` | A notable occurrence: stream started, recording finalized. | info |
| `network` | Network requests, connections, reconnects. | debug |
| `tap` | User tapped/clicked something. | info |
| `trace` | Engine activity tracing for debugging. | debug |

The group enum is closed: sinks must handle every case, so new groups are a deliberate, rare design change.

**The `tap` convention (decided 2026-07-06, once the app had its first button; amended 2026-07-28 — see "Where a picker's tap is reported" below):** every direct user action in `apps/tingra-app` — a `Button`'s action closure, a `Picker`'s selection binding — calls `eventBus.tap(_:domain:params:)` before doing anything else, recording the user's action as its own event. **No control is exempt**: close/back/cancel/OK buttons and any future alert, sheet, or toolbar dismissal get the same call as a content-producing button like the shot switcher — "just navigation" or "just dismissal" is not a reason to skip it. This call is made **in the view code itself, at the exact point the action executes** (`ContentView`, not `EngineModel`) — `EngineModel.eventBus` is deliberately not `private` so the view can reach it directly, keeping the tap a record of what the *view* did rather than something the model infers on the view's behalf. It is distinct from whatever `event`-group record the resulting action produces (e.g. the shot switcher's `composition/camera.button` tap precedes the compositor's own `composition/program.take`; the camera/display pickers' `capture/camera.picker` and `capture/display.picker` taps preceded the resulting `capture/input.started`/`input.stopped`, until both pickers were removed on 2026-09-13). **Tap names are per-control, not per-screen or per-app** (Larry, 2026-07-06): the shot switcher's three buttons each get their own name (`camera.button`, `display.button`, `pip.button` — see `ProgramLayout.tapName(forShotID:)`) rather than one generic `shot.switcher` name told apart only by params; a name only needs to be clear and unique on the screen it's on, not across the whole app. Two events for one action is deliberate: the tap is the input, the `event` is the effect, and keeping them separate is what makes the bus a faithful record for later macro capture/replay (GLOSSARY.md, "Macro") rather than a single blended log line.

**How a sidebar row was activated (decided 2026-12-20):** a tap from a sidebar row that stages or switches carries `via`: `click`, `space`, or `accessibility` (any assistive technology, since the system does not say which). The row handles each way itself, so it knows (`RowActivation`). No other control reports `via`: a standard `Button` is told only that it was pressed, and inferring how from the last keyboard or mouse event would sometimes be wrong, which is worse in this record than saying nothing.

**Where a picker's tap is reported (amended 2026-07-28, after a phantom tap at boot):** a picker reports its tap from **its own selection binding**, never from `.onChange`. The original convention said `onChange`, and that was wrong in a way only a running app showed: `onChange` fires whenever the *value* changes and cannot tell an operator's edit from the model assigning a default during boot — so `apps/tingra-app` recorded a `capture/camera.picker` tap, with a device name and everything, at every launch, with no user involved. That is precisely the corruption the two-events-for-one-action rule exists to prevent: a synthetic tap in the record is worse than a missing one, because macro capture and replay would faithfully reproduce a click nobody made. A control's binding setter is called only when the control is operated, so it can tell the difference; the shared `Binding.reportingTap(to:_:domain:params:)` helper makes this one line per picker rather than a bespoke binding each. The **effect** of the change stays in `onChange`, where it belongs — it must run however the value changed, including programmatically. The rule generalizes past pickers: **report a tap from the thing the user operated, never from an observation of the state it changed.**

The CLI's console sink filters `tap` out by default (surfaced only under `--verbose`), since it has no UI to tap. The app's own dev console (`ConsoleEventSink`) does **not** copy that filter — it has no `--verbose` equivalent, and `tap` is exactly what a developer watching it wants to see now that there's a button to click — so its default groups are `app`/`error`/`event`/`tap`, one wider than the CLI's.

### Domains (the attribution axis — Tingra specific, open)

The domain answers "who said it." Well known domains mirror the engine services in ARCHITECTURE.md — `capture`, `composition`, `audio`, `compression`, `output`, `plugin`, `control`, `platform` — plus `session`. Third party plug-ins use their plug-in identifier as the domain. The set is open (string backed with static constants, not a closed enum) because plug-ins must be able to add their own without touching the host.

The two axes compose without ambiguity: a stream connection failure is `group: .error, domain: .output, name: "stream.connect.timeout"` — it routes as an error in every sink, and filters as output activity.

`error` events additionally carry a stable `identifier` param (plus a human `message`): the machine-readable failure code scripts and exit-code mapping key off, drawn from the append-only registry in CLI.md ("Error identifiers").

## Sinks

```
engine services & plug-ins
        │  eventBus.send(...)
        ▼
    EventBus (host)
        ├──►  OSLog sink        Console.app, `log stream`, sysdiagnose; every CLI run, and every app launch but a developer's console run
        ├──►  Console sink      tingra-cli human output, or NDJSON under --json
        ├──►  File sink         attached by --log-file; always on in the app (~/Library/Logs/Tingra/Tingra.log)
        ├──►  Log window sink   the app's Log window, attached only while it is open and not paused
        └──►  Status sink       feeds MCP stream_status and --stats-interval
```

- **OSLog sink** — the system of record. Uses `os.Logger` with `subsystem` = `com.moonwink.tingra` and `category` = the event's **domain** (a 1:1 mapping). Group maps to level per the table above. Event names and groups interpolate as public; **params interpolate as `privacy: .private` by default**.

  **The app attaches it unconditionally (decided 2026-09-07).** Until then `apps/tingra-app` attached only its stdout `ConsoleEventSink`, so a Tingra.app launched from the Finder recorded nothing anywhere — the console sink's own comment called OSLog "always-on", but only the CLI ever attached it. It attaches `OSLogSink` at boot beside the file sink, and `shutDown` awaits every drain.

  **A developer's run prints the log file's lines to stdout instead (decided 2026-09-29, Larry).** The `tingra-app` scheme's Run action and `scripts/run-app.sh` both set `TINGRA_CONSOLE_LOG=1`. The app then attaches its `ConsoleEventSink`, printing every group in the house line format with its level and time, and does **not** attach `OSLogSink`. Since Xcode 15, Xcode's console shows the app's unified-log messages itself, so with both sinks attached every event printed twice there, and the OSLog copy carried no level or time in its text. A terminal shows no unified log at all, so `run-app.sh` needs stdout either way. A launch without the variable (the Finder, the shipping app) keeps OSLog as its system of record. Every launch keeps the file sink, so a developer run loses nothing but its presence in Console.app.

  **`tingra-cli` attaches it for every run (decided 2026-09-29), a terminal's included.** From 2026-07-04 it skipped the sink whenever standard error was a terminal, on the premise that macOS mirrors a process's `os_log` traffic to its terminal, so the sink would double every line. Measured on macOS 26.6 on 2026-09-29, the premise is false: `os_log` reaches a terminal only when `OS_ACTIVITY_DT_MODE` is set, which neither a shell nor Xcode's scheme sets for these runs. So every interactive run was missing from Console.app, `log stream`, and a sysdiagnose, while printing each event only once. With the sink always attached, an interactive run still prints each event once, through the console sink, and is now in the unified log too. A developer who sets `OS_ACTIVITY_DT_MODE` sees each line twice, and that is the variable's purpose.
- **Console sink** — owned by `tingra-cli`. In human mode it prints formatted lines (the shared format below); under `--json` it serializes the same events as newline delimited JSON (`{"ts": …, "group": …, "domain": …, "name": …, "params": …}`). The `--json` status events in CLI.md (started, stats, reconnecting, stopped, error) *are* bus events — one source of truth for humans, scripts, and agents. `--verbose`/`--quiet` are group/level filters on this sink; timestamps use `Date.FormatStyle`, never legacy formatters.
- **File sink** — the same formatted lines as the console's human mode, byte for byte, appended to a file; every group, no filter. `tingra-cli` attaches it when `--log-file` is passed. **The app attaches it always, to one fixed file (decided 2026-09-07, Larry approved; the record is in ARCHITECTURE.md, "The log file and the Logging settings pane").** The sink moves from `tingra-cli` into `TingraHost` as public API with that work — two front ends needing the same sink is the exact trigger that moved `LogLineFormatter` there — and the CLI keeps using it unchanged.
  - **Where:** `~/Library/Logs/Tingra/Tingra.log`, the folder Mac apps put their logs in and the one Console.app's Log Reports lists. Not Documents (an iOS sandbox choice) and not Application Support, which holds the show.
  - **Always on, every group, append-only, cleared by hand.** A support log that was switched off when the defect happened is useless, and the `network`/`trace` debug lines are what a developer reading a shared log wants. There is no rotation yet: the size after a real production session is measured first (`stream.stats` was the line that grew it, until the app's line became a once-a-minute window summary — "Stream statistics: the readout and the log" above), and a rollover is proposed only if that number says so — instrument before guessing (TODO.md).
  - **Clearing truncates in place**, never deletes: the sink opens a fresh handle per line and seeks to the end, so an emptied file keeps working with no window between a delete and the next write recreating it. The clear itself is recorded as one `log.cleared` event (domain `platform`, param `previousBytes`), so a short log read later says it was deliberately cleared rather than looking truncated by accident; a clear that could not complete is a `log.clear` error. Remove All Data (the Data settings pane) **keeps** the log file, listed the way recordings are: the removal and the quit that follows are exactly what a developer checking a first run by hand wants on record, and the sink would recreate the file on the very next event anyway.
  - **Sharing copies a snapshot.** Share Log File hands the share picker a dated copy (`Tingra Log 2026-09-08.txt`) rather than the live file being appended to — taken **at share time**: the pane's `ShareLink` carries a `Transferable` whose file representation runs the copy when the share happens, and the Help menu's item copies before showing the system picker. A snapshot that cannot be taken (no file, or an unwritable one) is a `log.snapshot` error carrying the reason.
  - **Params are written in the clear**, like the console sink and the CLI's `--log-file`: the file sink relies on Redaction's first layer — secrets never become params — and adds no second one, so the OSLog sink remains the only sink with privacy redaction of its own.
- **Log window sink** — the app's **Log** window reading the log file back (decided and built 2026-09-12, `LogWindowSink`; the record is in ARCHITECTURE.md, "The log window"). It keeps no events of its own: the window reads the file's last lines for history and attaches this sink only while it is open and not paused, formatting each event with the same `LogLineFormatter` so a live line matches the file's byte for byte, and cancelling the attach when the window closes or pauses. It is the reason a closed log window costs nothing — there is no in-memory ring filling up behind it.
- **The first line of every app log is `app.launched`** (group `app`, domain `platform`; decided 2026-09-07): the app version and build (`appVersion`, `appBuild`), the macOS version and build (`systemVersion` from `ProcessInfo`, `systemBuild` from `sysctl kern.osversion`), and the hardware model identifier (`hardwareModel`, from `sysctl hw.model`, e.g. `Mac15,3` — Apple exposes no marketing name); a reading that is missing drops its key rather than writing a placeholder (`LaunchDiagnostics` in the app). The reason: a shared log that does not start by identifying the build it came from cannot be lined up with a report. Emitted in `EngineModel.start()` before anything else, so the sinks attached a line earlier receive it first; until then the only `app` event the app emitted was `app.terminating`. No launch count for now.

### The human log line format

One line format is shared by every text sink — the CLI's console (human mode) and file sinks and the app's console and file sinks:

```
LEVEL MM-DD-YYYY HH:MM:SS.mmm TZ [SSSS] @ domain name key=value …
```

It is produced by a single `LogLineFormatter` that lives in the host package (`TingraHost`), not any one front end, so every app renders events identically; `LogLineFormatter` and its `LogSession` cold-start anchor moved there (from `tingra-cli`) the moment a second front end — `apps/tingra-app` — needed the same format.

— a fixed-width, **right-justified** level (`" INFO"`, `"DEBUG"`, `"ERROR"`: the group's default sink level from the table above, leading-space padded so every level ends in the same column), a local-time timestamp with milliseconds and time zone, the four-digit **log session ID** in square brackets, `@`, then the body. For every group but `tap`, the body is the event's domain, name, and sorted `key=value` params. Example:

```
 INFO 07-04-2026 15:50:02.250 EDT [0042] @ capture device.connected id=BuiltInMicrophoneDevice kind=microphone name=MacBook Pro Microphone
```

**A `tap` event's body renders differently** (decided 2026-07-06, matching the style of Larry's Dart `EventBusBasics` tap line): `tap=>name - {key: value, key2: value2}` — the domain is dropped from view entirely (a tap's params already carry whatever attribution matters), params use a colon-space, comma-separated map literal rather than `key=value`, sorted by key like every other group. Example, for the app's shot switcher:

```
 INFO 07-06-2026 15:50:02.250 EDT [0086] @ tap=>pip.button - {name: Picture in Picture, shot: pip}
```

The log session ID increments exactly once per cold start (persisted in Application Support; for `tingra-cli` today every launch is a cold start, and the `serve` daemon's warm starts will keep the same ID). That makes it a reliable cold-start anchor: a change from `[0042]` to `[0043]` marks a new process, and grouping lines by session ID separates the sessions interleaved in one file. It is a log anchor only — distinct from the engine **session** in GLOSSARY.md.
- **Status sink** — retains recent stats/state events so MCP's `stream_status` and the CLI's `--stats-interval` report from live data without polling the pipeline.

Sinks subscribe over `AsyncStream` and each applies its own filtering; attaching or detaching a sink never affects emitters or other sinks.

### Why OSLog and not swift-log

The bus is the API code actually calls, so the logging framework is invisible outside the OSLog sink — which makes this choice low stakes and swappable. OSLog wins on Tingra's own rules: it is the native framework (swift-log would be a third dependency for zero gain; Tingra never runs server side), it has built in privacy redaction, and its output lands in Console.app and sysdiagnoses where Mac users and bug reporters can retrieve it.

## Redaction

Two layers, strongest first:

1. **Secrets never become event params.** Stream keys and secure storage contents are referenced by identifier or fingerprint (`live_xx…` at most), never by value. This is the policy; the bus does not inspect or alter params — a heuristic key-name matcher (`key`, `streamKey`, `token`, `password`, …) was tried and dropped: it cannot be made bullet proof (it both over-matches innocuous keys and under-matches spellings it doesn't anticipate), so it added false confidence without a real guarantee. Emitters are the only correct place to keep a secret off the bus.
2. **OSLog privacy.** Params interpolate `.private` by default in the OSLog sink, so anything that shouldn't have been a param in the first place still stays out of retrievable logs on release builds.

This implements the "never log secrets" rule in AGENTS.md end to end.

## Package and porting notes

The bus ships as a **zero dependency leaf package** under `packages/`. The plug-in protocol package depends on it so third party plug-ins can emit events — which works precisely because the bus depends on nothing.

**`TingraEventBus` stays a Tingra named port (decided 2026-08-05).** The scaffold started it as a port with the alternative left open — evolve the shared personal `EventBusBasics` package upstream and depend on it — and the table below is why the answer is no. Every implementation choice in the original was replaced, so what the two packages share is the *pattern* and the six group names, not code; there is no diff left to upstream. Upstreaming would also be breaking in both directions that matter for the existing consumers, since dropping `[String: Any]` and moving off Combine changes every call site. And it would convert a zero dependency leaf into an external dependency of a public, notarized product, putting a coordinated two repository release in front of every plug-in API change — under the SemVer and `swift package diagnose-api-breaking-changes` obligation ARCHITECTURE.md places on this package. That obligation therefore lands on `TingraEventBus`, which is where CI already points it.

None of this argues the pattern was not worth having: it supplied the group taxonomy, the sink idea, and the tap line format, which is most of the design. Carrying the Swift 6 lessons *back* into `EventBusBasics` stays worthwhile — as that package's own work, on its own schedule, with no coupling to Tingra.

The table is therefore a provenance record rather than a list of changes to upstream — what the pattern contributed, and what Tingra's rules in AGENTS.md changed:

| `EventBusBasics` today | Tingra port |
| :---- | :---------- |
| Combine (`PassthroughSubject` / `AnyPublisher`) | `AsyncStream<EventBusEvent>` with multi subscriber support |
| `params: [String: Any]?` (not `Sendable`) | `[String: EventValue]?` with `EventValue: Sendable, Codable` — also what makes NDJSON serialization trivial |
| `class EventBus` (unisolated) | `Sendable` (lock protected `final class`, or an actor) |
| `Thread.callStackSymbols` for `from` | `#fileID`/`#function` default arguments — free and strict concurrency safe |
| `DateFormatter` in the logger | `Date.FormatStyle` in the sinks |
| No domain axis | `domain` parameter added alongside `group` |
| `EventBusLogger` (one class, three flags) | Separate sink implementations behind one subscriber protocol |
| Platforms: iOS 18 / macOS 15 / Catalyst | macOS 15 |

## Open questions

- Buffering policy per sink when a subscriber is slow (drop oldest vs. suspend emitter — a slow sink must never back pressure the engine).
- Whether the status sink's retained state is the same store the session manager uses, or a read model derived from it.
