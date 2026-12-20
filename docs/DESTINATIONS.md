# Destinations: the named destination model

**Status: approved 2026-08-15; amended 2026-08-15 after v0.1.1 — the shared keychain access group is reverted for **both** `tingra-cli` and the app (see "Key sharing between the app and the daemon"). Steps 2, 3, and 4 of the sequencing are all built; how the daemon reaches an app-filed key is reopened. Destination templates — well-known services a new destination starts from — approved and built 2026-09-26 (see "Destination templates").** Each decision here lands in the doc that owns its area as it is built, per the decide-then-build rule: the store and the shared access group are in [TYPES.md](TYPES.md) and [README.md](../README.md), the tool surface in [MCP.md](MCP.md), and the two new error identifiers in [CLI.md](CLI.md). [GLOSSARY.md](GLOSSARY.md)'s Destination entry is rewritten with step 4.

## The problem

An operator says "stream to my Twitch" and "check my backup ingest" — and today no headless surface can resolve either phrase. Destination names live in the app's project document (`DestinationEdit`, GLOSSARY.md "Destination"): the operator's label ("Twitch"), the URL, and an enabled flag, with the stream key in the host's Keychain-backed secure storage under the destination's stable id. The daemon (MCP.md) deliberately holds keys only for the life of a session and knows nothing about projects, so an agent driving `stream_start` must be handed a raw URL and key every time. The MCP surface — the primary agent interface (CLI.md, design principle 4) — cannot answer the natural queries because it has no name→destination lookup at all.

This is the second of the two gaps the 2026-08-11 session-addressing decision (MCP.md, "Tool surface") left open: that decision made "stop the stream" and "give me the stream status" answerable; this model makes "my Twitch" answerable.

## The decision: destinations belong to the operator, not the project

**A destination is operator-global.** A Twitch account is not per-show: the same ingest endpoints recur across every project the operator makes, and the CLI and daemon have no project concept to scope them to. The destination — its stable id, name, URL, and key — is filed once, by the operator, and every surface resolves it by name or id. What stays with the project is the *use* of a destination: which destinations a show streams to and whether each is enabled remains project state, referencing the global destination by id.

This changes the GLOSSARY.md entry ("A project can hold many destinations") to: a project *references* destinations; the destinations themselves belong to the operator. Pre-release there is no migration (the no-versioning rule: the document format stays v1 until first release) — the app simply starts reading and writing the store, and any destinations authored in a pre-change project document are re-entered once.

## The store

**`DestinationStore` is a host service** (ARCHITECTURE.md "Engine services", Platform/Infrastructure — beside secure storage, which it builds on). Not a plug-in: the boundary test says host, because removing it breaks destination resolution for every surface, not one capability.

- **Names and URLs are not secrets** and live in a JSON document at `~/Library/Application Support/Tingra/destinations.json`: an array of `{id, name, url}` with stable camelCase keys under the Data Models rules. Human-inspectable, trivially backed up, and honest about what it is — there is nothing sensitive in it.
- **Keys stay in the host's Keychain-backed secure storage**, under the same `destination:<id>` account convention the app already uses today — the store changes who can *reach* a key, not where keys live. A destination without a stored key is legal (the app already streams keyless destinations to local endpoints); listings report `hasKey` so an agent can tell the difference.
- **Change events, not polling.** The store emits `destination.added` / `destination.changed` / `destination.removed` on the event bus (the app already emits the first and last from its panel; they become the store's), so every surface stays current the event-driven way.

## Key sharing between the app and the daemon

The host's `KeychainSecureStorage` already uses the data-protection keychain (`kSecUseDataProtectionKeychain`, service `com.moonwink.tingra`). Data-protection keychain items are partitioned by keychain access group, and the app and `tingra-cli` are different signed binaries — so today an item filed by one is invisible to the other.

**The decision: a shared keychain access group, `$(AppIdentifierPrefix)com.moonwink.tingra.shared`,** declared in the `keychain-access-groups` entitlement of both the app and `tingra-cli`, with `KeychainSecureStorage` gaining an optional access-group parameter it passes as `kSecAttrAccessGroup`. This is the mechanism Apple provides for exactly this shape — same team, several binaries, one secret store — and it needs no ACL prompts and no legacy file-based keychain.

> **Amended 2026-08-15, after v0.1.1: the CLI half of this decision is wrong and is reverted.** `keychain-access-groups` is a *restricted* entitlement — the kernel authorizes it from an embedded provisioning profile, and a bare Mach-O executable has nowhere to carry one. `codesign` applies it regardless, so v0.1.1 signed, verified, and notarized clean and was then SIGKILLed at every launch. The entitlement is removed from `tingra-cli` in 0.1.2. **The app half is removed too** — with no second party able to join a group, the entitlement had nothing left to do, and it was breaking the locally signed Xcode build (see "The entitlement needs the Keychain Sharing capability" below). **The app and the daemon do not share keys today**; a stream key filed in the app is unreachable from the daemon, which reports it absent and explains why. Everything else in this document stands — the store, the tool surface, and the resolution rules never depended on key sharing, and the raw `url`/`key` path is unaffected. The replacement mechanism is an open question below.
>
> **Amended again 2026-08-30: the app half is restored, and removing it was the more costly of the two mistakes.** The entitlement is not only how the app *shares* a key — it is how the app gets a keychain group at all, and without one the data-protection keychain refuses its writes outright. So the app persisted no keys between 2026-08-15 and 2026-08-30. The CLI half stays reverted and permanently so. See "What the probe measured".

Two constraints this respects:

- **Nothing personal in a tracked file** (apps/AGENTS.md, "Signing"): the entitlement carries a build variable — `$(AppIdentifierPrefix)` since 2026-08-30, see below — never a literal prefix. CI builds with `CODE_SIGNING_ALLOWED=NO` are unaffected — entitlements bind at signing, and unit tests use the in-memory `SecureStorage` mock as they do now.
- **A binary that declares no group** — which, after the amendment, is every `tingra-cli` build and every app build, signed or not — cannot join one. The store degrades honestly: names and URLs resolve (the JSON document needs no entitlement), and a key the process cannot read reports `hasKey: false` with a structured error explaining the split if the destination is used to stream. This was scoped as a development-only seam; the amendment makes it the shipped CLI's normal state.

### What v0.1.1 settled about the CLI and restricted entitlements

The failure is worth recording precisely, because three independent checks passed on a binary that could not run:

- **A verifying signature proves nothing about launching.** `codesign --verify --strict` passed, `spctl` accepted the pkg, and both artifacts notarized — Apple's service does not execute what it notarizes. The kernel's refusal happens at `exec`, after all of that, with no output, no log entry, and no crash report: just SIGKILL (exit 137).
- **The diagnostic that isolates it** is to re-sign the same binary with the same identity minus the suspect entitlement. If it then runs, the entitlement is the cause — that comparison is what identified this in minutes.
- **The asymmetry that hid it:** Xcode *silently drops* an entitlement it cannot provision, so the app kept launching (with key sharing quietly not working — the built app's signature contains no `keychain-access-groups` at all). `codesign`, driven by a script, has no such safety net and embeds whatever it is handed. The app never surfaced the problem the CLI died of.
- **Two guards now stand where the entitlement was.** `scripts/release-cli-package.sh` refuses a `$(TeamIdentifierPrefix)` in the CLI entitlements outright rather than expanding it, and runs the packaged binary (`tingra-cli version`) before notarizing. Tests could not have caught this: they run unsigned builds, which carry no entitlements at all.
- **The general rule for `apps/tingra-cli`:** it may declare only entitlements the hardened runtime grants on the signature alone. A restricted entitlement requires the CLI to move inside a bundle first, which is a distribution change, not an entitlements change.

## The transient-key policy, amended by reference

The daemon's policy (MCP.md, "Sessions and concurrency") was: keys arrive as tool input, live only for the session, and are never persisted by the daemon. The reasoning was that the daemon's caller already holds the key it passes, so persisting would create a secret at rest that no one owns. **The store changes the ownership answer, not the transience answer**: a saved destination is a document with an owner — the operator — exactly the reasoning MCP.md gave for why the app persists. The daemon still never writes a key, never returns one, and still releases every key on every teardown path; what changes is that `stream_start` may now *resolve* a key by reference from the operator's store instead of receiving it inline. Raw `url`/`key` input remains supported and remains transient — an agent handed a key for a one-off destination behaves exactly as today.

## The tool surface

- **`destinations_list`** — the operator's destinations: `id`, `name`, `url`, `hasKey`. Never a key, never a key fragment. The read that turns "my Twitch" into a URL an agent can also match against `stream_status` legs.
- **`stream_start` accepts `destination`** — in place of `url`/`key`, either at the top level (one destination) or as `{destination}` items in the `destinations` array, mixable with raw `{url, key}` items (each leg resolves independently, like mixed transports). Passing `destination` *and* `url` in one place is `invalidArgument`.
- **`probe` accepts `destination`** — validate a saved destination without going live, resolving its key the same way.
- **Selector resolution mirrors input selection** (CLI.md, "Selector resolution"), so agents learn one rule: an exact id wins outright; otherwise a case-insensitive name match that must match exactly one destination. Two new error identifiers complete the mirror, `destinationNotFound` and `destinationAmbiguous` (append-only, beside `inputNotFound`/`inputAmbiguous` in the registry).
- **Read-only for agents in v1 of the store.** The app remains the editor: creating and editing destinations — and filing their keys — is the operator's act, in the UI, where the key is pasted once and never transits an agent conversation. A `destination_add` tool (or a `tingra-cli destinations` subcommand) is deliberately deferred: it would put keys back into agent input, which is exactly what the store exists to end. If demand materializes, it lands as its own decision.

## What the app changes

The sidebar's destinations section and the streaming panel read and write the store instead of the project document; the project keeps per-show state (which destinations, enabled flags) as references by id. `DestinationEdit` stays the edit model; its persistence target moves. The app's never-overwrite and confirmed-delete behaviors are unchanged — a store-backed delete removes the key from secure storage exactly as the panel does today.

## Sequencing

1. ~~**This document** — the veto gate.~~ Approved 2026-08-15.
2. ~~**`DestinationStore` in `TingraHost`** + the shared access group (entitlements in both targets, the access-group parameter on `KeychainSecureStorage`), with store unit tests over a temporary directory and the in-memory secure storage.~~ Built 2026-08-15.
3. ~~**The MCP tools** — `destinations_list`, the `destination` selector on `stream_start`/`probe`, the two identifiers, round-trip tests, and the MCP.md/CLI.md records.~~ Built 2026-08-15.
4. ~~**The app adopts the store** — sidebar and panel move over; GLOSSARY.md's Destination entry is rewritten to the reference model.~~ Built 2026-08-15.

Steps 2–3 make every query in the motivating set answerable headlessly; step 4 removes the last duplicate ownership.

### What step 4 settled

- **The project's `destinations` key stays; its element becomes a reference.** `DestinationReference` is `{id, isEnabled}` — no `url`, no `name`. A document written by the earlier app decodes into it unchanged, because `Codable` ignores keys a type does not read, so every id and enabled flag survives and only names and URLs are re-entered. **No new key and no version bump**, which is what the pre-release rule asks for (a new `destinationReferences` key beside a dead `destinations` would have been the version bump in disguise).
- **The panel lists the store, in store order, not the project's references.** The list is operator-global, so it looks the same in every project; the project contributes only each row's enabled flag. Two consequences fall out and both are the wanted behavior: a destination saved in another show is **offered here but disabled**, never surprise-live; and a **dangling reference** — one naming a destination since deleted from the store — contributes no row, because deleting a destination removes it from every project that used it. That is what operator-global ownership means, and a project cannot hold one back.
- **A reference is written for every row, parked ones included.** The enabled flag is precisely the per-show state the project owns; dropping disabled rows would discard the operator's decision *not* to stream somewhere, which is a decision.
- **Two id types stay, converted at the app boundary.** `ProjectDestinationID` (document) and `DestinationID` (store) are the same string in different packages, because `TingraComposition` must not depend on `TingraHost`. Unifying them would mean moving the id into `TingraPlugInKit` — a change to a stability-contract package for a cosmetic win, so it is deliberately not done.
- **Keys did not move and did not need re-entry.** *(Corrected 2026-08-30: true of the account convention, wrong about the keys — there were none to move. The app's writes were being rejected for want of a keychain group, so what survived step 4 was the format, not any stored secret. See "What the probe measured".)* The app already filed them under `destination:<id>`, which is exactly the store's own convention, so `EngineModel` now delegates to the public `DestinationStore.secureStorageAccount(for:)` rather than keeping a second copy of the format — the way the two would otherwise drift. The app also keeps writing keys through its own synchronous secure storage rather than the actor-isolated store, so the panel's prefill stays synchronous.
- **The store is written through, not cached.** `EngineModel.destinations` remains the observable mirror the UI reads; edits update it and write to the store in a `Task`. A row whose URL is not yet usable is **not** written — a half-typed `rtm` must not reach a document every project and the daemon share.
- **What this does not fix:** `destinations_list` will report `hasKey: false` for every key the app filed, and a `destination` selector on `stream_start` will report it unreadable, until the reopened key-sharing question below is answered. Names and URLs resolve headlessly today; keys do not. *(Still true 2026-08-30, for a reason one layer down: the app now stores keys where it always claimed to, and the daemon still cannot read them until it ships as a bundle — half (b) of the decision below.)*

### What steps 2–3 settled that step 4 should know

- **`kSecAttrAccessGroup` needs the team-prefixed group string, and the prefix is not knowable from source.** `KeychainSecureStorage.sharedAccessGroup()` reads it back out of the running binary's own `keychain-access-groups` entitlement (`SecTaskCreateFromSelf`), which the signing process has already expanded — so the value is right at runtime and no Team ID ever appears in a tracked file. It returns nil for any binary that declares no group, which after the amendment above is every `tingra-cli` build; the seam remains correct for whatever replacement lands.
- **`codesign` does not expand `$(TeamIdentifierPrefix)`; Xcode does.** The app target gets the expansion for free. `scripts/release-cli-package.sh` briefly substituted the Team ID out of `TINGRA_SIGN_ID` into a throwaway entitlements copy at signing — the change that made v0.1.1 unrunnable, since expanding the variable is not what made the entitlement legal. It now refuses the variable instead.
- **The entitlement needs the Keychain Sharing capability on an explicit App ID, and automatic signing does not arrange that by itself.** With `keychain-access-groups` present, a locally signed Xcode build fails against the wildcard "Mac Team Provisioning Profile: \*", whose App ID (`*`) cannot carry a keychain group. `xcodebuild -allowProvisioningUpdates` does **not** fix it: a hand-edited entitlements plist never registers the capability against the App ID, so Xcode keeps resolving the same wildcard profile. Only adding the capability through Xcode's Signing & Capabilities tab does that — which then writes its own group entry into the entitlements file and can re-add `DEVELOPMENT_TEAM` to the `.pbxproj`, both of which have to be undone by hand. CI never saw any of this: it builds `CODE_SIGNING_ALLOWED=NO`. **Xcode's failure mode is also not uniform** — in one configuration it silently dropped the entitlement from the signature (the built app launched with key sharing quietly dead, which is how v0.1.1's cause stayed hidden) and in another it failed the build outright, so "the app still launches" was never evidence the group worked. Verify with `codesign -d --entitlements -` on the built bundle, never by whether it ran. Given all of this and the CLI's inability to carry the entitlement at all, the app's entry was removed rather than provisioned; restoring it belongs to the reopened question below.

  *(Corrected 2026-08-30 — the diagnosis in this bullet was wrong, and it is kept because the wrong reading is instructive. The wildcard profile does carry a keychain group; what it grants is the **App ID prefix**, and the entitlement was asking for the **team identifier**, which on this account is a different string. The error message names the entitlement, not the prefix, so it reads as "this profile cannot carry a keychain group" when it means "not that group". Writing `$(AppIdentifierPrefix)` makes a plain `xcodebuild build` succeed with no `-allowProvisioningUpdates`, no explicit App ID, no portal registration, and no Signing & Capabilities click — none of which were ever needed. What stands from this bullet is its last two sentences: Xcode's failure mode is not uniform, and a built bundle is verified with `codesign -d --entitlements -`, never by whether it launched.)*
- **Adding the entitlement changes which group *new* items go to.** With `keychain-access-groups` present, an item written with no explicit group lands in the first entry of that list rather than the app's application-identifier group. Keys the app filed before this change stay readable by the app and stay invisible to the CLI, so step 4 should file keys into the shared group and expect the operator to re-enter any authored earlier — the same one-time re-entry this document already accepted for pre-change project documents.
- **The store caches nothing.** Every read goes to the file, because the app and the daemon are separate processes over one document. That is a point read on demand, not a poll. The consequence for step 4: the change events reach in-process subscribers only, so the app's `@Observable` list stays current by reading after its own edits, and a cross-process observer stays current by reading rather than listening. If step 4 wants the app to react to a *daemon-side* change, that needs a file watcher and is its own decision — nothing in v1 needs it, since the agent surface is read-only.

## Open questions

~~**Open — how the daemon reaches a key the operator filed in the app**~~ — **answered 2026-08-30, and the question was wrong.** It assumed the app's keys were filed and only the daemon could not reach them. Measurement says otherwise: **neither binary had working secure storage**, and the app's half is a shipped defect that had nothing to do with sharing. See "What the probe measured" below for the evidence, and "The decision, in two halves" for what was settled.

## What the probe measured

The three candidates above were guesses about a mechanism nobody had run. Before picking one, the mechanism was measured directly on 2026-08-30 — real binaries signed with the project's own Developer ID and Apple Development identities, reading each other's keychain items:

| binary shape | data-protection keychain |
|---|---|
| bare Mach-O, Developer ID + hardened runtime | write **−34018** `errSecMissingEntitlement` |
| bare Mach-O, ad-hoc, or Developer ID without hardened runtime | −34018 |
| app bundle, no provisioning profile, either signing identity | −34018 |
| the same, launched through LaunchServices rather than exec'd | −34018 |
| app bundle **with** `embedded.provisionprofile` + `application-identifier` + `keychain-access-groups` | write and read **succeed** |
| bare helper inside that provisioned bundle, signed with the same entitlements | **SIGKILL at exec** (exit 137) |
| a second, separately signed provisioned bundle, different binary, same shared group | **reads the first bundle's item** |
| legacy file-based keychain: a different same-team Developer ID binary reading the writer's item | −25293 `errSecAuthFailed` |

Five findings, in the order they change the design:

- **The daemon's problem was never the *shared* group.** A bare executable cannot use the data-protection keychain under any signature, so it has no secure storage at all. Reads return −25300 (an empty group), which is exactly why `hasKey: false` looked like a sharing problem and was not one.
- **The app had the same problem.** Its bundle carried no `application-identifier` and no embedded profile — automatic signing embeds neither when no restricted entitlement asks for one — so every `setSecret` since the app became an Xcode project was rejected with −34018, reported as a `securestore.write` error and then carried in memory for the session. The "keys did not move and did not need re-entry" note under "What step 4 settled" is therefore describing keys that were never persisted.
- **Candidate one does not work as written.** "Ship `tingra-cli` inside a bundle" fails: a helper in `Contents/MacOS` beside the main executable does not inherit the bundle's profile, and is SIGKILLed exactly as v0.1.1 was. A provisioning profile belongs to a bundle's *main executable*. The daemon can only join by becoming its own bundle.
- **The original access-group design was right.** Two separately signed bundles sharing `<prefix>.com.moonwink.tingra.shared` read each other's items cleanly. Only the packaging of the party that had to join it was wrong.
- **Candidate two has no safe form, so it is rejected outright.** The legacy file-based keychain does not rescue it: same-team partitioning does not grant access, because the item's ACL trusts only its creator. Sharing there needs deprecated `SecTrustedApplication` ACLs keyed by absolute path — which breaks across Homebrew and app-bundle install paths, and is barred by AGENTS.md twice over (no deprecated APIs, no secrets outside Keychain-backed storage).

## The decision, in two halves

**(a) The app is provisioned — done 2026-08-30.** `keychain-access-groups` returns to `apps/tingra-app/tingra-app/tingra-app.entitlements`, which makes automatic signing embed a profile and gives the app a keychain group. That fixes the app's own storage, which is a defect independent of any agent question, and it is the prerequisite for (b) under every candidate — so it cannot be wasted work whatever (b) turns out to be. `EngineModel` now names the group explicitly rather than relying on the entitlement's array order, matching `DestinationStore`'s default.

One detail cost a build failure and is worth keeping: the entitlement must say **`$(AppIdentifierPrefix)`**, not `$(TeamIdentifierPrefix)`. They are the same string on most accounts and are not the same on this one, which carries a legacy App ID prefix distinct from its team identifier; the profile grants the App ID prefix, so `$(TeamIdentifierPrefix)` fails with *"Provisioning profile ... doesn't match the entitlements file's value for the keychain-access-groups entitlement"* — the same error the 2026-08-15 note read as "the wildcard App ID cannot carry a keychain group". It can: the wildcard profile grants that prefix's whole `*` group space, which is why no explicit App ID, no portal registration, and no Xcode capability click were needed after all. `sharedAccessGroup()` matches on the group's suffix, so no code knows which prefix it got.

**(b) The daemon joins by becoming a bundle — sequenced with the app cask, not now.** Its own bundle inside `Tingra.app` with its own embedded profile, and the LaunchAgent's `Program` pointing at that bundle's main executable. That belongs to the packaging iteration already decided on 2026-07-11 (`Tingra.app` bundles the CLI, one cask), where it also resolves the Login Items naming item in TODO.md. Deliberately not attempted here: it is distribution work, and (a) had to land first regardless.

**What falls out, and is now a rule: saved destinations *with keys* are an app-install feature.** The bare `tingra-cli` on the Homebrew path can never carry a restricted entitlement, so a headless install resolves destination names and URLs and takes keys only as `url`/`key` tool input. That is the honest form of candidate three — a scoped rule about which install path carries secrets, rather than a permanent shrug about the daemon. Until (b) lands, that is also the state of an app install.

The two questions below were both answered 2026-08-15.

- ~~Whether `destinations_list` should also report each destination's last-seen leg state from the status sink~~ — **no, one tool per question.** Beyond the "one tool per question" principle, there is no id to join on: MCP leg identity is positional (`destination-1`), never the store id, so the join could only match URL strings — the fragile inference the 2026-08-15 leg-state decision deliberately moved away from, and one that collides outright for two destinations sharing an ingest URL with different keys (a case the id-keyed key storage exists to support). A store read must also answer with nothing streaming, so the field would be absent on most calls. An agent wanting the join reads both tools and matches on `url`.
- ~~Whether the ingest simulator's test destinations warrant a seeded store fixture for integration tests~~ — **no; raw URLs remain the test surface.** The store is operator state at a real path in Application Support, with keys in the real Keychain: a fixture that seeds it is a test writing the developer's own destinations. The raw `url`/`key` path stays supported permanently and everything downstream of resolution is identical, so the integration tests lose no coverage; resolution itself is covered by unit tests over a temporary directory. The store's directory *is* injectable, which is what would let a fixture be added later without touching operator state — so this defers the option rather than closing it.

## Destination templates

**Approved and built 2026-09-26.** A new destination used to start blank: the operator had to know that Twitch lives at `rtmp://live.twitch.tv/app` before Tingra would stream anywhere, and until a usable URL was typed the toolbar's Start Streaming sat disabled with nothing saying why. That was the report that opened this — a destination named "Twitch", with its key filed, and an empty URL field. The URL was the one part of it Tingra could have known.

**A destination template is a well-known destination's name, its published URL, and the page where its stream key is found** (GLOSSARY.md, "Destination template"). It is not a destination: nothing is saved, filed, or referenced until the operator picks one, and what picking one makes is an ordinary destination — the store keeps no link back to the template, so editing the URL afterwards, or a later release changing the template, touches nothing already saved.

### Where the list comes from

**The streaming output plug-in contributes it, and the host lists it.** `StreamingServiceProvider` gains `destinationTemplates`, defaulting to empty — a requirement with a default implementation, which the plug-in API stability rules allow in a minor. `OutputRegistry.destinationTemplates` returns every registered provider's templates, sorted by name.

- **Why a plug-in and not the host:** the boundary test. Removing the list breaks one capability — suggestions — not plug-ins in general. It also puts the list with the only code that can vouch for it: a provider offers a template for a URL it can stream to, a third-party output (a WHIP plug-in, say) contributes its own services the same way, and a service is never offered that no registered output can reach.
- **A template on a scheme its provider does not serve is a plug-in defect**, rejected at registration with `OutputRegistryError.templateSchemeNotServed` — thrown, never trapped, like a duplicate scheme.
- **The list ships with the release; nothing is fetched.** Some streaming apps update their service lists from the network; Tingra deliberately does not — no request leaves the Mac to learn where to stream, and nothing polls. A service that moves its URL is fixed by a release, which on the Homebrew path is one `brew upgrade` away.

### The first-party list

The RTMP provider contributes three, each checked on 2026-09-26 against the service's own documentation and a DNS lookup:

| Template | URL | Stream key page |
|---|---|---|
| Facebook Live | `rtmps://live-api-s.facebook.com:443/rtmp/` | `https://www.facebook.com/live/producer` |
| Twitch | `rtmp://live.twitch.tv/app` | `https://dashboard.twitch.tv/settings/stream` |
| YouTube | `rtmps://a.rtmps.youtube.com/live2` | `https://www.youtube.com/live_dashboard` |

- **Twitch's URL is its auto-routing one.** `live.twitch.tv` resolves to Twitch's geo-routed contribution network (`g.contribute.live-video.net`), so it reaches the nearest server; the per-region servers are not offered, and neither is a region picker.
- **RTMPS wherever the service offers it**, since the stream key travels in the clear over plain RTMP. Twitch's documented URL is plain RTMP, so its template is.
- **Only services with one URL for every account.** A service that hands each account or each broadcast its own URL has no template to offer; the operator adds it as a custom server, as before.
- **The RTMP application name is the service's convention, not a checked value** — an aside from the same session. `rtmp://live.twitch.tv/apps` streamed to Twitch as well as `/app` does: RTMP carries the URL's path as the application name in its `connect` command and the stream key separately in `publish`, and Twitch identifies the channel by the key alone. The templates carry each service's documented name, since tolerance of any other is undocumented.

### What the app does with it

- **Add Destination is a pull-down menu:** the templates by name, a divider, then Custom Server — which adds a blank destination, exactly what the button did before. Picking a template adds a destination with its name and URL filled in (the URL is usable, so it is written to the store at once) and puts the cursor in its Stream key field, the one thing the operator still has to fetch from the service.
- **The URL field suggests templates as it is typed** (SwiftUI's `textInputSuggestions`, macOS 15, which is the deployment floor), matching the typed text against each template's name and URL with `localizedStandardContains`. Choosing one fills the URL. A URL that matches a template — chosen, typed, or pasted — fills the name too while the name is still blank. The match ignores case in the scheme and host, an explicit default port, and a trailing slash, so a pasted `rtmps://live-api-s.facebook.com/rtmp` is still Facebook Live.
- **A destination whose URL matches a template offers a link to that service's stream-key page**, as a row under the key field. It is a row and not a section footer on purpose: a footer that appears as the URL completes would change the section's identity and rebuild it under the operator's cursor, the defect that once dropped focus from the Name field after one keystroke.
- **Start Streaming says why it is disabled.** Its tooltip names what is missing — an enabled destination with a streaming URL, such as `rtmp://`, `rtmps://`, or `srt://` (any scheme a loaded output serves, PLUGINS.md, Decision 62) — rather than leaving a gray button to explain itself.

### Not in this slice

The agent and CLI surfaces. `OutputRegistry.destinationTemplates` is what an MCP read or a `tingra-cli stream --service twitch` would resolve through, and neither is built: nothing has asked for them yet, and a `--service` flag is a CLI.md scripting-contract decision in its own right.
