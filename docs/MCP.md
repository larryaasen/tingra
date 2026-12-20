# The Tingra MCP Server

How AI agents control Tingra, and how the pieces of `tingra-cli` talk to each other. This document defines the process architecture around the persistent engine daemon (`tingra-cli serve`), the transport between it and its clients, and the requirements that make the MCP surface product grade — it is a first class interface for macOS users and their agents, not an internal tool. CLI.md defines the tool surface itself; vocabulary follows GLOSSARY.md.

## Design principles

1. **One protocol.** The daemon speaks [MCP](https://modelcontextprotocol.io) JSON-RPC natively. There is no separate internal control protocol that MCP translates into — the MCP tool schemas (a stable contract per the Data Models rules in AGENTS.md) are the only control schema. Nothing can drift, because there is nothing to drift from.
2. **One owner.** `tingra-cli serve` is the only process that owns the engine: the session, the pipeline, and the TCC identity. Everything else is a client.
3. **Thin edges.** `tingra-cli mcp` is a transparent proxy, not a smart client. All intelligence lives in the daemon.
4. **No network listener.** v1 exposes a Unix domain socket only — never a TCP port. Remote control (MCP Streamable HTTP) is a possible later opt-in, out of scope for v1.

## Process architecture

```
Claude Desktop / Claude Code / any MCP host          scripts (python, nc, ...)
        │ spawns; MCP JSON-RPC over stdio                    │
        ▼                                                    │
  tingra-cli mcp                                             │
  (transparent proxy: stdio bytes ⇄ socket bytes)            │
        │                                                    │
        └────────────────┬───────────────────────────────────┘
                         ▼
   ~/Library/Application Support/Tingra/tingra.sock    (dir 0700, same user only)
                         │  launchd socket activation
                         ▼
                 tingra-cli serve
   (the engine daemon: session, pipeline, plug-ins, TCC identity)
```

- **The daemon** hosts the engine and its MCP tool registry (plug-in contributed, per CLI.md). It accepts multiple concurrent socket connections.
- **`tingra-cli mcp`** copies bytes between stdin/stdout and the socket, mapping lifecycles (stdin EOF → close connection; connection closed → exit). It contains no protocol logic — on the order of a hundred lines — which is what reconciles agent host process lifecycles with the persistent daemon, as CLI.md promises.
- **Direct socket clients** are supported and welcome: the wire format is documented (below), so users can script the engine from any language without the proxy.

## The transport

**A per-user Unix domain socket carrying MCP JSON-RPC with stdio framing** (newline delimited JSON-RPC messages, exactly as the MCP stdio transport defines). Using identical framing on both sides is what lets the proxy be a pure byte pipe.

- **Path:** `~/Library/Application Support/Tingra/tingra.sock`. Fixed and short — macOS caps UDS paths at 104 bytes, so the socket never lives under a deep project directory.
- **Permissions:** the containing directory is mode `0700`; only the owning user can connect. As defense in depth the daemon verifies the peer's uid via `getsockopt(LOCAL_PEERCRED)`; verifying the peer's code signature via its audit token (`LOCAL_PEERTOKEN`) is optional hardening, noted for later.
- **Sessions:** each accepted connection is an independent MCP session with its own `initialize` handshake. The `initialize` response carries the daemon's build version.

### Why not XPC

XPC is the native RPC, but it is wrong for this seam: a Mach service would couple the design to launchd naming while *also* introducing a second message format — every MCP request would be translated into XPC messages and back, doubling the schemas to maintain and test. XPC is also Apple-frameworks-only, closing the direct-socket scripting path. The one XPC advantage worth keeping — launchd lifecycle — is available to a UDS directly via socket activation (below). Codesigning peer checks, XPC's other advantage, are available via the audit token if ever needed.

### Why not localhost HTTP

A TCP listener on 127.0.0.1 is reachable by every local process **and by browser JavaScript** — DNS rebinding and CSRF against localhost servers are documented attack classes that the MCP spec itself warns about, requiring Origin validation and auth to mitigate. A Unix domain socket in a `0700` directory is immune by construction: same user only, and browsers cannot open one. If remote control ships later, it will be MCP Streamable HTTP as a deliberate, authenticated opt-in — not a default listener.

## Implementation: a hand-rolled JSON-RPC layer, not the official SDK

The daemon speaks MCP JSON-RPC through a small, first-party protocol layer in `packages/TingraMCP`, not the official [`modelcontextprotocol/swift-sdk`](https://github.com/modelcontextprotocol/swift-sdk) (decided 2026-07-05; TODO.md carried the open question). The SDK is a fine piece of work — Apache-2.0/MIT (license-compatible), Swift 6 with strict concurrency, and a `Transport` seam that could in principle carry our UDS — but adopting it is the wrong trade for Tingra:

- **Dependency weight against the grain.** The SDK pulls in SwiftNIO, swift-log, swift-system, and an SSE `eventsource` client transitively. That is a server-side networking stack for a Mac-only app that AGENTS.md says "never runs server side," and it drags **swift-log** back in — the exact dependency EVENTS.md rejected by name ("a third dependency for zero gain"). Our OSLog sink stays the system of record; nothing should smuggle swift-log underneath it.
- **The subset we need is tiny.** v1 speaks newline-delimited JSON-RPC 2.0 over a UDS — `initialize`, `tools/list`, `tools/call`, and one notification. That is a few hundred lines behind the MCP/Control seam, fully under our Swift 6 strict-concurrency and warning-clean rules, with no custom-transport impedance mismatch against a library built around its own async model.
- **We owe direct socket clients a documented wire format regardless.** MCP.md commits to letting users script the engine over the raw socket without the proxy (see "The transport"). Owning the framing and message types makes that contract explicit and unit-testable rather than an emergent property of a third-party library.

This is the flip side of ARCHITECTURE.md design principle 4: adopt the standardized *protocol* (MCP, verbatim on the wire), implement the *thin transport* ourselves rather than importing a heavy stack for it — the same reasoning that keeps HaishinKit (a genuinely large, differentiated body of work) as a dependency while the JSON-RPC framing is not. If the protocol layer ever grows past what is comfortable to maintain by hand (Streamable HTTP, sampling — resource subscriptions turned out to be a page of code, added 2026-09-14), revisit the SDK then, behind the same seam. The layer stays confined to `TingraMCP`; the rest of the engine sees only the tool registry and the MCP/Control service.

## Lifecycle: launchd socket activation

The daemon is a **LaunchAgent, socket activated**: the LaunchAgent plist declares the socket path, launchd owns the listening socket, and the first connection starts `tingra-cli serve` (which adopts the socket via `launch_activate_socket`).

**The deciding reason is TCC attribution.** macOS attributes a process's privacy access (Camera, Microphone, Screen Recording) to its *responsible process*. If the daemon were fork/exec'd by `tingra-cli mcp` — itself spawned by an agent app — the responsible process would be the agent app: camera prompts would say "Claude Desktop wants to access the camera," and grants would fragment across every agent host the user runs. A launchd-parented daemon is its own responsible process: prompts name Tingra, and authorization attaches to Tingra's stable signing identity (the same identity CLI.md commits to keeping stable across releases). This resolves the open question in CLI.md — the daemon is launchd managed, not manually launched, in the product path.

- **Registration:** the LaunchAgent (label `com.moonwink.tingra.serve`) is installed and bootstrapped on first use (`tingra-cli serve --install`, also run by the Homebrew formula). `serve --uninstall` removes it.
- **Idle exit:** the daemon exits after a quiet period with no connections **and** nothing streaming or recording. It never idle-exits mid-stream. launchd revives it on the next connection, so clients simply connect and the engine is there — no client ever manages daemon lifetime.
- **Manual mode:** running `tingra-cli serve` in a terminal (foreground, creating the socket itself) remains supported for development and debugging. Roadmap step 4 shipped manual mode; the launchd install path below (the `--install`/`--uninstall` flags and the plist) landed 2026-07-09 (`LaunchAgent`/`LaunchdSocket` in `TingraMCP`, over the `CTingraLaunchd` shim for `launch_activate_socket`). `serve` auto-detects its mode — it adopts a launchd-supplied socket when present and otherwise binds its own.
- **Crash recovery:** if the daemon dies, launchd restarts it on the next connection. Honest semantics: an active stream dies with the daemon, and v1 session state is rebuilt fresh — clients discover this through the `initialize` handshake and status tools, never by guessing.

**The LaunchAgent plist (as implemented).** `serve --install` writes `~/Library/LaunchAgents/com.moonwink.tingra.serve.plist` and bootstraps it (`launchctl bootstrap gui/$UID …`); `--uninstall` reverses it (`launchctl bootout` then remove the file). launchd owns the listening socket declared under `Sockets` and hands it to the daemon on first connection, which adopts it with `launch_activate_socket("Socket")` in place of `manual` mode's own `bind`/`listen`. The plist:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>            <string>com.moonwink.tingra.serve</string>
    <key>ProgramArguments</key>  <array><string>/opt/homebrew/bin/tingra-cli</string><string>serve</string></array>
    <key>Sockets</key>
    <dict>
        <key>Socket</key>
        <dict>
            <key>SockPathName</key> <string>/Users/USER/Library/Application Support/Tingra/tingra.sock</string>
            <key>SockPathMode</key> <integer>384</integer> <!-- 0600 -->
        </dict>
    </dict>
    <!-- No RunAtLoad: socket activation starts the daemon on first connect, not at login. -->
</dict>
</plist>
```

The key seam: `Daemon.init(listeningDescriptor:…)` takes a ready descriptor, so the launchd path constructs the daemon with the socket `LaunchdSocket.activate()` adopted while `Daemon.manual(socketPath:…)` creates its own — the accept loop, sessions, and idle-exit are identical either way. The `TCC attribution` reason above is why the launchd path matters for the product path even though manual mode is functionally complete.

## Sessions and concurrency

Many MCP sessions, one engine session (GLOSSARY.md: the session is the live running state of the engine). All connections are views onto the same engine state:

- Mutating tools operate first come; a conflicting `stream_start` while a stream is active returns a structured tool error naming the active session (one active stream, per CLI.md).
- **"One active stream" means one session with N destination legs**, not one destination (roadmap step 8). `stream_start` names its destinations either with the `url`/`key` pair (one destination, the common case) or with a `destinations` array of `{url, key}` objects — passing both is an error, since the order, and therefore each leg's identity, would be ambiguous. Either way it returns **one** session id, and `stream_stop` takes it down whole. `stream_status` reports each leg under `destinations` (`destination`, `url`, `state`, and that leg's own `elapsed`/`bytesSent`/`bitrate`/`fps`), while its flat top-level fields stay the **first** destination's — identical for a single destination, and never an average across legs that describes none of them. Legs are named `destination-1`, `destination-2`, … in the requested order. A raw `url` is checked only for a scheme when the arguments are parsed; whether an output serves that scheme is the output registry's answer when the legs are built, so a plug-in's scheme (`ndi:`) is accepted and an unserved one is an `invalidArgument` naming the served schemes (PLUGINS.md, Decision 62). Concurrent *sessions* remain out of scope: they would break both the coordinator and the idle-exit guard below.
- A destination that refuses the connection at start does **not** fail `stream_start` while another goes live (the CLI's best-effort start, per CLI.md); the refusal is reported on the event bus and the leg reads as `state: "rejected"` in `stream_status` (see "Tool surface", leg states). `stream_start` fails only when every destination is refused.
- **A `stream_start` with `record` and no destination starts a record-only session** (decided 2026-08-06, with the `record` field — see "Tool surface"). The engine has allowed a zero-destination session with a recording since "Recording in the app" (ARCHITECTURE.md); the daemon is the first headless surface to offer it. It occupies the one engine session like any other — a conflicting `stream_start` gets the same structured error — the idle-exit guard already reads "nothing streaming **or** recording", and a recording failure ends it (`stream.stopped`, `reason: recordingFailed`) because there is nothing left to keep running. A `stream_start` with neither a destination nor `record` is an `invalidArgument`, the tool-surface analog of the engine's "nothing to feed at all" guard. The CLI still requires `--url` — its contract is stream-shaped and its exit codes carry a stream's fate — so record-only remains deliberately unoffered there.
- Status changes broadcast to connected sessions as MCP notifications, fed by the event bus **status sink** (EVENTS.md). Agents never poll — consistent with the project-wide no-polling rule.
- **Stream keys are transient in the daemon** (decided 2026-08-05). A key arrives as `stream_start` tool input and is held only for the life of the session it starts — the coordinator keeps the requested legs so `stream_status` can report each one — then released on **every** teardown path: an explicit `stream_stop`, a duration elapse, a lost connection, and a start that never went live. The daemon never writes a key to secure storage, so nothing outlives the session and nothing outlives the daemon; a later `stream_start` supplies the key again. Keys are never returned by any tool or event, only referenced redacted (`live_xx…`), per the redaction policy in EVENTS.md.
- **Why the app persists keys and the daemon does not.** The app files each stream key in the host's Keychain backed secure storage, keyed by destination id, because an operator authors a destination once and returns to it — the key belongs to a document with an owner. The daemon's caller is an agent that already holds the key it is calling with, so persisting would create a secret at rest that no one owns and nothing expires. Durable keys arrive with the destination model, and they arrive as *the destination's* property, not the daemon's. **That model landed 2026-08-15** (DESTINATIONS.md): `stream_start` may now *resolve* a key by reference from the operator's store, and the resolved key is transient in the daemon on exactly the same terms as an inline one — the daemon still never writes a key, never returns one, and releases every key on every teardown path.

## The app tier: the same MCP over XPC

App-tier plug-ins (PLUGINS.md, decided 2026-09-13) are ExtensionKit extensions the app hosts out of process, and they speak to the app the way an agent speaks to the daemon: the extension is an MCP client, the app an MCP endpoint. Nothing new travels the wire — the JSON-RPC 2.0 types, `MessageTransport`, and the message coder moved from `TingraMCP` into `TingraJSONRPC` (re-exported by `TingraMCP`, so direct socket clients see no change), and `XPCMessageTransport` carries one JSON payload per XPC message over the `NSXPCConnection` ExtensionKit hands each side. The one Objective-C protocol on that connection, `TingraXPCMessageChannel`, has two methods — `open()` and `deliver(_:)` — and is a byte channel, not a second RPC protocol (AGENTS.md). `open()` exists because an XPC connection is established on its first message, and a pane's connection is one the extension only ever reads on until the app speaks.

The app's endpoint is `MCPSession` itself, now public, over the app's own `ToolRegistry` and status sink, with a `SessionMethodHandler` serving the methods the app tier adds beside MCP's own:

| Method | Direction | Purpose |
|---|---|---|
| `initialize`, `notifications/initialized`, `ping`, `tools/list`, `tools/call` | extension → app | MCP as documented above; the tools are the app's registry — the program tools `shot_take`, `preview_set`, and `fade_to_black` since 2026-09-14 (see "Resources and the program tools") |
| `resources/list`, `resources/read`, `resources/subscribe`, `resources/unsubscribe` | extension → app | MCP's resource primitive over the app's `ResourceRegistry`: `tingra://session`, `tingra://program`, `tingra://inputs` (see "Resources and the program tools") |
| `notifications/resources/updated` | app → extension | A subscribed resource changed; the extension reads it again |
| `tingra/event` (notification) | extension → app | An event for the app's bus: `name`, optional `params`, optional `group` (`event` or `error`). It lands under the plug-in's id as its domain, so the log file, OSLog, and the log window carry it with everything else (EVENTS.md) |
| `tingra/storage.get`, `tingra/storage.set` | extension → app | The plug-in's stored value for a `scope` of `project` (in the document under `plugInData`, dirtied and autosaved like any edit) or `application` (a JSON file under `~/Library/Application Support/Tingra/Plug-ins/<id>/`). The plug-in id is the connection's, never a param: a plug-in cannot reach another's data |
| `tingra/secrets.get`, `tingra/secrets.set` | extension → app | One of the plug-in's own secrets by `name` (`token`): read as `{value}` (a string, or `null` when none is stored), stored as a string `value`, removed with `null`. Filed in the engine's Keychain-backed secure storage under `plugin:<PlugInID>.<name>` — the plug-in id is the connection's, so a plug-in reaches its own secrets and never another's or a stream key. A store that refuses answers an internal error naming the operation and the store's reason, never the value (PLUGINS.md, "Phase 2 as built, fourth slice") |
| `tingra/command.perform` | app → extension | One of the two requests the app makes: perform a command the manifest declared, after the app emitted the `tap` and revealed the pane the command names |
| `tingra/statusItem.set` | extension → app | The text of one of the plug-in's declared status items: `item` (the id within the plug-in) and `text` (a string; `null` or empty takes the reading off the bar). The app draws the reading on the windows' status bar beside the item's declared symbol — no scene is hosted for it — and drops it when the plug-in's last connection closes. An item the manifest does not declare is invalid params (PLUGINS.md, "Phase 2 as built, fifth slice") |
| `tingra/activation` | app → extension | The other: a bus event met an activation condition the manifest declared — `condition` in its manifest form (`device.connected:kind=camera`) and the `event` itself as `EventBusEvent` encodes to JSON. The first such request is what launched the process, when no pane or command had (PLUGINS.md, "Phase 2 as built, second slice") |

**The stream and recording tools** (built 2026-09-18, PLUGINS.md Decision 17 and "Phase 2 as built, sixth slice"). Beside `shot_take`, `preview_set`, and `fade_to_black` the app registers `program_stream_start`, `program_stream_stop`, `program_record_start`, and `program_record_stop`. They take **no arguments** — the project's enabled destinations and the program are what they act on, the stream keys are read from the Keychain as the toolbar button's are, and the recording goes where the operator's settings say — so the daemon's `stream_*` schemas stay untouched and one tool name never carries two. Each names a state rather than a toggle: a start while on air, or a stop while off, answers the state with `changed: false` and is not an error. Results carry `tingra://session`'s own `stream` or `recording` state members (plus `changed`, and the recording's `path`); a start returns once the session is *starting*, and the resource reports what becomes of it. Errors: `destinationNotFound` when the project has nothing enabled with a usable URL, `pipelineError` or `recordingFailed` when a start settles on an error at once.

**Meters and frames** (built 2026-09-18, PLUGINS.md Decision 18 and "Phase 2 as built", seventh and eighth slices) are the two things a plug-in observes that are not resources, because each is a stream of values stale the moment it is read:

| Method | Direction | What it carries |
|---|---|---|
| `tingra/meters.subscribe`, `tingra/meters.unsubscribe` | extension → app, requests | Opt this connection in to, or out of, the meters. No params; `{}`. Subscribing twice is one subscription; it ends with the connection |
| `tingra/meters` | app → extension, notification | One **window** of the mix, at most ten a second and none while the mixer is stopped: `time` (the window's last mix tick, seconds on the master clock), `strips` (an object keyed by input id, each `{"peak", "rms"}`, pre-fader), and `master` (`left` and `right`, post-fader). Levels are linear sample magnitudes — `1` is full scale, a peak above it an over — a window's peak the largest of its blocks', its RMS the blocks' own |
| `tingra/frame.next` | extension → app, request | A demand for the next frame of a bus: `bus` (`program` or `preview`). Answered `{}` at once; one demand per bus is outstanding at a time, and asking again meanwhile changes nothing. An unknown bus is invalid params |
| `tingra/frame` | app → extension, notification | The frame a demand asked for, sent as soon as the bus has one newer than the last this connection was sent: `bus`, `time`, `empty` — and the frame's `IOSurface` **attached to the same XPC message beside the JSON** (`SurfaceMessageTransport`), shared memory, not a copy. `empty: true` carries no surface: the bus has nothing on it (preview with no shot staged) |

Neither is served by the daemon, which has no mixer and no compositor, and whose socket cannot carry a surface. The session's part is small and generic: a `SessionMethodHandler` is handed a `SessionNotifier` when its session opens (`sessionOpened(notifier:)`) and told when it closes, so an endpoint can send notifications of its own; the daemon's sessions have no handler and behave as before. The attachment is not a second protocol — the payload is still JSON-RPC and still names the method; the surface is the one value JSON cannot carry.

Identity is per connection: the app opened the connection for a known extension, so the handler is built with that plug-in's id. Secrets are not a storage scope: a plug-in's keys go through `tingra/secrets.*`, narrowed to its own Keychain items, never a plaintext file.

### Resources and the program tools

**Resources are how a client sees what the engine is doing; tools are how it acts** (PLUGINS.md, "Phase 2 — seams into the engine", first slice built 2026-09-14). The layer implements MCP's resource primitive verbatim, the way it implements the tools:

| Method | Purpose |
|---|---|
| `resources/list` | Every registered resource: `uri`, `name`, `title`, `description`, `mimeType` (always `application/json` today) |
| `resources/read` | `{uri}` → `{contents: [{uri, mimeType, text}]}`, the document as compact JSON text |
| `resources/subscribe`, `resources/unsubscribe` | `{uri}` → `{}`; from a subscribe until the matching unsubscribe or the session's end, every change to the resource reaches the client as a `notifications/resources/updated` carrying `{uri}`, and the client reads again. Changes coalesce: a burst arrives as one notification |
| `initialize` | advertises `capabilities.resources: {subscribe: true, listChanged: false}` — the set is fixed for the life of a session, like the tools |

A `uri` no resource is registered at answers with MCP's own code, `-32002`, with the URI in the error's `data`; a missing or non-string `uri` is invalid params; a read that throws is an internal error naming the resource. The registry is the host's `ResourceRegistry`, the `Resource` protocol lives in `TingraPlugInKit` beside `Tool`, and the daemon serves the same methods over an empty registry until the engine it owns has state worth observing beyond `stream_status`. Every document is a scripting contract on the tools' terms: camelCase keys, append-only.

The app registers three, each rendered from `EngineModel` and each signalling a change only when its rendered document differs — value types and identifiers only, never the compositor, the mixer, or a registry:

| Resource | Document |
|---|---|
| `tingra://session` | `stream` — `state` (`idle`, `starting`, `live`, `reconnecting` with `attempt`/`maxAttempts`, `stopping` while a stop closes the connections, `stopped`, `error` with `message`), `bitrateKbps`/`fps` while live (an output that counts no bytes, such as NDI, gives no `bitrateKbps` rather than a zero that reads as a stall, and one that reports receivers adds `receivers`), and `destinations`, one per project destination (`id`, `name`, `url`, `enabled`, and while streaming its own `state` of `live`/`reconnecting`/`rejected`/`lost` with its counters); `recording` — `state` (`idle`, `starting`, `recording`, `finalizing`, `error` with `message`), `path`, `container`, and `startedAt` while a file is open. Never a stream key |
| `tingra://program` | `presets` and `activePreset` (`id`, `name`), `shots` of the active preset (`id`, `name`, `origin` of `authored` or `automatic`, `inputs`), `programShot` and `previewShot` (`id`, `name`, or null), `programInputs` and `previewInputs` (the tally, as sorted input ids), `fadedToBlack` |
| `tingra://inputs` | `inputs`, every input the engine knows: `id`, `name`, `kind` (`camera`, `microphone`, `display`, `window`, `generator`, `media`), `media` (`video`, `audio`), and a media input's `path` |

**The program tools are the app's** — registered by `ProgramToolsPlugIn` in the app target through the same `ToolRegistering` seam, because only the app has a program (the daemon streams one input and has no compositor to take a shot on):

| Tool | Arguments | Result | Notes |
|---|---|---|---|
| `shot_take` | `shot` | `{shot: {id, name}}` | Takes a shot of the active preset to program with the switcher's selected transition — the operator's own take, so the compositor's `program.take` reports it |
| `preview_set` | `shot` | `{shot: {id, name}}` | Stages a shot on preview; program is untouched |
| `fade_to_black` | `faded` (boolean), `duration` (seconds, optional, default 0.5) | `{fadedToBlack}` | Picture and sound together, as the app's own control does |
| `monitor_overlay_set` | `monitor` (`program`, `preview`, `input`, or `layer`), `overlay` (id or name), `on` (boolean) | `{monitor, overlay: {id, name}, on, changed, overlays}` | A monitor overlay's checkmark in that monitor's Overlays submenu; `input` is every multiview input tile. State, not a toggle: `changed` says whether anything moved, and `overlays` lists every id now on that monitor. Registered by `MonitorOverlayToolsPlugIn` (PLUGINS.md, "Slice 3 as built") |

The `shot` selector follows the rule the input and destination selectors teach: an exact id wins outright; otherwise a case-insensitive name that must match exactly one shot; there is no index form, because a switcher position is not stable across an edit. The failures are the append-only identifiers `shotNotFound` (the message points at `tingra://program`) and `shotAmbiguous` (the message lists the matches, so the caller can use an id) beside `invalidArgument` for a missing or empty selector. `monitor_overlay_set`'s `overlay` selector follows the same rule; its failure is `monitorOverlayNotFound`, for no match or a name two overlays share, and the message lists every overlay's id and name. Turning on an overlay with nothing to show on that monitor (Show Alpha on program, VU Meters on preview) is `invalidArgument`; turning one off never is.

## Product grade requirements

The MCP surface is a shipping feature for end users, so it carries product obligations:

- **Stable contract.** Tool names, input schemas, and result shapes follow the Data Models rules in AGENTS.md: camelCase, stable across releases, round-trip tested. Renames are breaking changes.
- **Version skew.** After an upgrade a stale daemon may still be running. Clients compare the `initialize` build version with their own and surface a clear advisory; the stable contract keeps mismatched-but-compatible versions working meanwhile.
- **Errors that teach.** Tool errors are structured and actionable — what failed, why, and what to do (e.g. authorization denied → which permission and how to grant it in System Settings). Exit-code semantics from CLI.md map to error identifiers, not message wording.
- **TCC never bypassed.** Authorization prompts appear on the Mac's screen for the user; an agent cannot self-approve. Tools report authorization state (`GLOSSARY.md: authorization`) so agents can explain to the user what to do rather than failing opaquely.
- **Diagnosable.** The daemon reports health through a tool and through `tingra-cli version` (daemon reachable, version, uptime); everything it does is observable through the event bus sinks (EVENTS.md).

## Tool surface

Defined in CLI.md ("`tingra-cli serve` and `tingra-cli mcp`"): the initial host and first party tool set (`devices_list`, `probe`, `stream_start`, `stream_status`, `stream_stop`) mirrors the CLI flags, and plug-ins contribute tools to the host's tool registry, aggregated and namespaced by the MCP/Control service — the agent facing API and the plug-in API stay the same shape.

**The session id is optional on `stream_status` and `stream_stop` — decided 2026-08-11.** With one active stream in v1 there is never ambiguity to resolve, and requiring the id made the natural queries ("give me the current stream status", "stop the stream") unanswerable for an agent that reconnected to a daemon already mid-show — the id is a random mint (`stream-xxxxxxxx`) it never held. An omitted (or JSON null) `sessionId` addresses the active stream; an explicit id must still match it (`invalidArgument` otherwise, unchanged); a present-but-non-string value is `invalidArgument`, never a silent omission. The two tools diverge deliberately when nothing is active: `stream_status` returns `{"state": "idle"}` — "nothing is streaming" is a truthful status, not a failure — while `stream_stop` returns a structured `noActiveStream` error, because there is nothing truthful to have stopped. The schema change is append-only (`required` dropped), so a caller passing the id behaves exactly as before.

**Leg state is derived, not inferred from counters — decided 2026-08-11.** Each destination leg in `stream_status` reports a `state` derived from the status sink's retained per-leg events (the same events CLI.md defines): `pending` (no per-leg event yet — start still settling), `live` (the leg's connection opening — `stream.destination.started` — a `stream.reconnected` recovery, or a stats sample is the newest word), `reconnecting` (a `stream.reconnecting` newer than the last recovery and the last stats — the leg dropped and its budget is being spent), `lost` (`stream.destination.lost` — budget exhausted, terminal for the run), and `rejected` (`stream.destination.rejected` — refused at start, terminal for the run). Previously a leg read `live` from the mere presence of a stats sample, so a dropped leg wore stale counters as current. A degraded leg keeps its last counters — they are the last truth, and `state` says whether they are current. Because leg ids are positional (`destination-1` in every session) and the sink retains across sessions, every per-leg read is floored at the session's start time — without the floor, a fresh session's leg would inherit the previous session's counters and verdicts. The flat top-level fields remain the first destination's. The connection opening counts as delivery because `stream_start` only returns once a leg is connected — waiting for its first stats sample would report a delivering leg as `pending` for a whole stats interval.

**The top-level `state` is derived from the legs — decided 2026-08-15.** The session state was previously hardcoded `live` for any active session, on the reasoning that the session *is* running while its legs carry their own condition. A live run showed what that costs: with the session's only healthy leg reconnecting, the report read `"state": "live"` above a leg reading `"reconnecting"` — the headline contradicting the detail, and an agent that reads only `state` (the obvious field to read) getting the wrong answer. The session's `state` now answers *is this stream delivering?*, since the session's mere existence is already told by there being a report at all:

- `live` — every leg that has reported is delivering, or the session has no destinations at all (a record-only session is doing exactly what it was asked to).
- `degraded` — some legs delivering and some not, or none delivering while a reconnect budget is still being spent. Something is wrong; recovery is still possible.
- `lost` — every leg ended terminally (`lost` or `rejected`); nothing recovers without a new session.
- `pending` — legs exist and none has reported yet.
- `idle` — no session at all (unchanged).

A leg that has not reported yet is not evidence either way, so `pending` legs are set aside unless *every* leg is pending — without that, a two-leg session would read `degraded` on the way up, before its second leg had been heard from. They are **not** set aside when judging terminality: one pending leg among ended ones leaves the session `degraded`, because it may still come good. Pre-release this is an addition to the value set, not a version bump (the no-versioning rule).

**Recording joins the tool surface as the `record` field on `stream_start` — decided 2026-08-06** (it had been deliberately left out on 2026-07-05, roadmap step 5; this lands the additive path that deferral planned for). `record` is an optional file path for a simultaneous local recording of the program, reusing the same `RecordingService` the CLI's `--record` drives: the extension selects the container (`mov`/`mp4`) through `OutputRegistry.recordingProvider(forFileExtension:)` — the same resolution the CLI and the app use, no second path — and any other extension is a structured `invalidArgument` (the analog of the CLI's exit 64). There is still no `record_start`/`record_stop` pair, and that is a decision, not an omission: the coordinator owns one engine session whose sinks are configured at start, so a recording is a property of the session, not an independent lifecycle — mid-show record control is the app's surface, where a human sits (ARCHITECTURE.md, "Recording in the app"). If an agent ever needs the pair, it reuses the app's second-session shape and the coordinator generalizes then, not now.

**The identity consideration the deferral named resolves rather than lingers.** The daemon runs as a LaunchAgent in the operator's GUI session (see "Lifecycle"), so a file it writes is created under the operator's own uid and home exactly as an app-written file is — there is no other identity for it to write under. What the deferral was actually protecting is **location**: Desktop, Documents, and Downloads are TCC-protected, and a files-and-folders prompt raised by a headless tool call can appear with nobody at the screen. The answer is guidance, not an enforced allowlist — the documented recommendation for agents is `~/Movies` (unprotected, where macOS already puts video, and the app's default for the same reasons), and a TCC-refused location surfaces as the same `recordingFailed` any unwritable path does — because the operator's agent carries the operator's own authority, just as their shell running `tingra-cli stream --record ~/Desktop/take.mp4` does, and a folder allowlist would be a policy the CLI does not have and no one owns. The path must be absolute, with a leading `~/` expanded against the daemon's home as the one convenience (anything else is `invalidArgument` — the daemon's working directory is meaningless). The daemon adds no filename policy, no date stamp, and no overwrite protection beyond the service's own — the path is the caller's, verbatim; the app's never-overwrite rule stays the app's. A recording path is not a secret and appears as-is in events and results (EVENTS.md redaction governs keys, not paths).

**Semantics are the CLI's, inherited through the seam.** A recording that cannot open fails `stream_start` (`recordingFailed`) before anything connects, including the five-minute free-space floor that lives in the service's `start(to:)`; a write failure once rolling is reported on the bus and the stream carries on; `stream_stop` already promised to "finalize any recording," and now does, as do the other teardown paths. `stream_status` gains an optional `recording` object (`path`, `container`), present while the recording is open and absent once it has finalized or failed — the same absence contract a rejected destination leg has. `recording.started`/`recording.stopped` already broadcast through the status-sink notification path like every other session event; nothing new is emitted, and the session `label` stays nil for the daemon.

**Named destinations landed as `destinations_list` and a `destination` selector — approved and built 2026-08-15** ([DESTINATIONS.md](DESTINATIONS.md) is the decision record; this is what the tool surface now says). An agent can resolve "my Twitch" without ever holding a key:

- **`destinations_list`** returns the operator's saved destinations: `id`, `name`, `url`, and `hasKey`. **Never a key and never a fragment of one** — `hasKey` is the whole of what an agent needs to know about the secret. It takes no arguments.
- **`stream_start` and `probe` accept `destination`**, a selector naming a saved destination by id or by name, in place of `url`/`key`. On `stream_start` it appears either at the top level (one destination) or as `{"destination": …}` items in the `destinations` array, **mixable with raw `{url, key}` items** — each leg resolves independently, exactly as mixed transports do, and leg ids stay positional (`destination-1`, …) whichever form named them. Passing more than one form at once is `invalidArgument`, as is a `key` beside a `destination`: a saved destination carries its own key, and silently choosing between two would make the result unreadable.
- **Selector resolution mirrors input selection**, so an agent learns one rule: an exact id wins outright; otherwise a case-insensitive name match that must match exactly one. There is deliberately **no index form** — a store index is not stable across an edit and never appears in an agent's context, where the name it was given is the point. The failures are the two new append-only identifiers `destinationNotFound` and `destinationAmbiguous` (CLI.md, "Error identifiers"), beside `inputNotFound`/`inputAmbiguous`.
- **The agent surface is read-only, and that is the decision.** There is no `destination_add`: putting keys back into agent input is exactly what the store exists to end. The app remains the editor, where the operator pastes the key once.
- **The transient-key policy is unchanged in substance.** A key resolved from the store is held for the life of the session and released on every teardown path, exactly as an inline one is; the daemon still never writes a key and no tool ever returns one. What changed is only where a key may be *read* from — the store amends the ownership answer (the operator owns a saved destination), not the transience answer.
- **`destinations_list` deliberately carries no live leg state** (the first of DESTINATIONS.md's two open questions, answered 2026-08-15: no). One tool per question. There is also no id to join on — MCP leg identity is positional, never the store id, so a join could only match URL strings, which is the fragile inference the 2026-08-15 leg-state decision moved away from — and a store read must answer with nothing streaming, where the field would be absent on most calls. An agent that wants both reads both and matches on `url`.
- **An unsigned development build degrades honestly.** Names and URLs resolve from the JSON document, which needs no entitlement; a key the process cannot read reports `hasKey: false` in the listing, with the reason on the event bus, and a `pipelineError` naming the fix (run a signed binary) if that destination is actually used to stream. The shipped CLI is Developer ID signed, so this is a development seam, not a product state.

## Open questions

- Whether one-shot CLI subcommands (`stream`, `devices`, `probe`) should route through a running daemon when present, or stay fully in-process as v1 assumes (current answer: in-process — simple, reliable, no daemon dependency for scripting; revisit when the app arrives and daemon-first becomes the norm).
- Version-skew policy beyond the advisory: auto-restart an idle stale daemon after upgrade?
- Signed-peer verification (`LOCAL_PEERTOKEN` + `SecCode`) — worth the complexity, or is same-uid enough given the `0700` directory?
- Remote control via MCP Streamable HTTP — demand, auth model, and whether it lives in the daemon or a separate front end.
