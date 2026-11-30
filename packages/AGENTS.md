# Agent Rules for `packages/`

These rules add to the monorepo root [AGENTS.md](../AGENTS.md), which still applies in full. `CLAUDE.md` in this folder only imports this file (`@AGENTS.md`) and should not be edited separately.

## Architecture
- **Host or plug-in.** The host/core package holds what plug-ins in general need (plug-in loader/lifecycle, registries, frame transport, session/state, event bus, logging, secure storage, authorization) and no feature a user would directly see. Every feature ships as a plug-in registering against the same protocols and registries, first-party or third-party. The test: if removing it breaks plug-ins in general, it's host; if removing it breaks one capability, it's a plug-in.
- **Protocol first at every framework boundary.** Define the protocol (`Input`, `StreamingService`, ...) in the plug-in protocol package; the plug-in conforms to it; consumers depend on the protocol only — only the plug-in imports AVFoundation, ScreenCaptureKit, or HaishinKit. Services take dependencies by initializer injection.
- **Timing follows [CLOCK.md](../docs/CLOCK.md).** One master clock for every timestamp, injected as a protocol-typed dependency, never a global. Never pace the compositor from a display link or an input's cadence, and never derive audio PTS from a sample count.
- **Events follow [EVENTS.md](../docs/EVENTS.md).** Code never logs directly; sinks do. Never put per-frame events on the bus, and never put a secret in event params.
- **The daemon and transport follow [MCP.md](../docs/MCP.md).** Never add a second internal RPC protocol, and never open a TCP listener.
- **`TingraPlugInKit` and `TingraEventBus` are a stability contract** (ARCHITECTURE.md, "Plug-in API stability and versioning"). Outside a major, never remove or rename public symbols, change signatures or semantics, add protocol requirements without default implementations, or tighten `Sendable`/isolation; deprecate, naming the replacement, at least one minor before removal. Both are built with Library Evolution, so a `switch` over one of their public enums needs an honest `@unknown default` — only `JSONValue` is `@frozen`.
- **App-tier plug-ins are ExtensionKit extensions** ([PLUGINS.md](../docs/PLUGINS.md)): always out of process, talking to the app over the existing MCP JSON-RPC layer. `TingraAppPlugInKit` is the extension side and is never imported by the engine or the CLI.

### Package Dependency Rules
Each package's dependencies are declared in its `Package.swift`, and each app's in its manifest or Xcode target. These constraints are not visible there:
- `TingraEventBus`, `TingraUVC`, and `TingraApplicationAudio` take no engine-internal dependency.
- Plug-in packages depend on `TingraPlugInKit` and `TingraEventBus`, never on `TingraHost`; `TingraCapturePlugIns` registers through `InputRegistering` for that reason.
- `TingraCapturePlugIns` is the one engine package importing AppKit, for NSWorkspace notifications only, never UI.
- `TingraAppPlugInKit` is the only engine-family package importing SwiftUI.
- HaishinKit and Logboard are imported only by `TingraOutputPlugIns`. `TingraRecordingPlugIns` uses AVFoundation only, and `TingraMonitorPlugIns` Core Image only.
- `TingraMonitorPlugIns` is linked by the app alone.
- `TingraJSONRPC` depends on `TingraPlugInKit` for `JSONValue` only, and `TingraMCP` re-exports `TingraJSONRPC`.
- The app embeds the two kit frameworks. In the same project, the tingra-notes extension links `TingraAppPlugInKit` only, and tingra-fixture-plugin builds a test-only bundle, never embedded in the app.

### Data Flow Rules
- Device connection and disconnection are normal events, not errors — never surface them as failure states.
- One active stream session at a time in v1 (see [CLI.md](../docs/CLI.md)); don't design around concurrent sessions until that changes. One session may fan out to **N destination legs** — that is still one session, not concurrency.

## Media Pipeline
- Keep the media pipeline GPU-resident from capture through compositing to compression — frames move as `IOSurface`-backed `CVPixelBuffer`s; avoid CPU round-trips.
- **Color follows [ARCHITECTURE.md](../docs/ARCHITECTURE.md) ("Color and pixel format conventions").** Every `CVPixelBuffer` carries color attachments (an untagged buffer is a defect), and conversion happens once, at input normalization — composition and sinks never re-convert.

## Swapping an Implementation Behind a Seam
Third-party dependencies sit behind protocols (HaishinKit behind `StreamingService`, MediaMTX behind the simulator harness) so they can be swapped. A swap changes only the conforming type, its initializers, and code that depends directly on the swapped thing; before finishing, confirm the git diff shows nothing else.
