---
name: publish-sdk
description: Publish TingraPlugInSDK, the binary plug-in kit and event bus that plug-in authors build against, to its public GitHub repo. Use whenever Larry says "publish the SDK", "release the SDK", "cut an SDK release", "ship the kit", "release the plug-in kit", asks what the steps for publishing the SDK are, asks whether the SDK is ready to publish, or wants to resume an SDK release that stopped partway. Not for a Tingra.app, tingra-cli, or Tingra Cameras release, and not for building a local development SDK.
---

# Publish TingraPlugInSDK

The SDK is two signed arm64 XCFrameworks, `TingraPlugInKit` and `TingraEventBus`, served from the public repo `larryaasen/tingra-plug-in-sdk` by a `Package.swift` of two URL binary targets. One manual run of the `Release TingraPlugInSDK` workflow builds, signs, tags, and publishes it. That workflow is a thin wrapper over `scripts/release-sdk.sh --yes`, so the script's header is the authority on what happens and in what order. Read it when a step here is unclear, and trust it over this file if they differ.

Your job is to get from "is it ready?" to a published, verified SDK without surprises: check the setup, rehearse, get Larry's go-ahead, publish, then read the result back.

## Two facts that shape everything

**A published version is final.** SwiftPM caches a version by its tag, so once the SDK repo's release for a version is published, that number can never be reused. The kit's API at that commit becomes a promise. This is why the real run needs Larry's go-ahead in the same turn, naming the version, even if he asked for "the SDK release" in general terms earlier. Rehearsals and read-only checks need no go-ahead.

**The version is never chosen at release time.** It is `PlugInKitVersion.current`, and the event bus rides at the same number. It is raised in the change that alters the kit's API, never by the release. If the version is wrong, the fix is a code change with its own commit, not a flag.

## 1. Check the setup

Run these from the repo root. All are read only. Report what you find as a short list of what is ready and what is not, and stop before the rehearsal if anything in this section needs Larry.

**The version, and whether it is already out.**

```bash
grep -n "static let current" packages/TingraPlugInKit/Sources/TingraPlugInKit/PlugInKitVersion.swift
```

```bash
gh release view <version> -R larryaasen/tingra-plug-in-sdk --json isDraft,tagName,publishedAt
```

- No release: a first publish of this version. Continue.
- A draft: an earlier run stopped partway. The next run replaces it. Continue.
- Published: there is nothing to publish. If the kit's API has changed since, `PlugInKitVersion.current` must be raised first. To see what changed since the last published kit:

```bash
git diff plugin-kit-<last version>..HEAD --stat -- packages/TingraPlugInKit/Sources packages/TingraEventBus/Sources
```

**The tree.** The tags must name a commit others can fetch, so the script refuses a dirty tree or a commit that is not on the remote.

```bash
git status --short --branch
```

It should show `main`, level with `origin/main`, and no changes. Committing and pushing are Larry's calls, so tell him what is uncommitted or unpushed and let him decide.

**The SDK repo.**

```bash
gh repo view larryaasen/tingra-plug-in-sdk --json visibility,isEmpty
```

It must exist and be public. Empty is fine before the first release. If it does not exist, creating it is Larry's to approve: say so, and offer `gh repo create larryaasen/tingra-plug-in-sdk --public`.

**The secrets.** The workflow needs four, and checks for them before anything else:

```bash
gh secret list -R larryaasen/tingra
```

Look for `TINGRA_RELEASE_TOKEN`, `TINGRA_CERT_P12`, `TINGRA_CERT_PASSWORD`, and `TINGRA_SIGN_ID`. Only names are listed, never values, and that is all you need.

One thing no check here can see: `TINGRA_RELEASE_TOKEN` must have Contents read and write on **both** `larryaasen/tingra` (the tags) and `larryaasen/tingra-plug-in-sdk` (its files and release). The rehearsal only reads the SDK repo, which any token can do for a public repo, so a token that cannot write there passes the rehearsal and stops the real run after the tags are pushed. Before a first publish, or after the token was regenerated, ask Larry to confirm the token's repository access covers both.

**CI on this commit.** The release re-runs Format & Test as its gate, so a red run now predicts a red gate.

```bash
gh run list -R larryaasen/tingra --workflow format-test.yml --commit "$(git rev-parse HEAD)" --json conclusion,url
```

If it did not pass, look at why before going on. Jobs that were cancelled with "The job was not acquired by Runner of type hosted" are a runner shortage, not a test result: re-running is the fix, and the release run may stall the same way. A real test or formatting problem has to be fixed first.

## 2. Rehearse

The dry run does every preflight on the real runner with the real secrets, prints the plan, and changes nothing.

```bash
gh workflow run release-sdk.yml -R larryaasen/tingra --ref main -f dry_run=true
```

Find the run and wait for it. `gh run watch` blocks until the run ends, which is a wait, not a poll loop.

```bash
gh run list -R larryaasen/tingra --workflow release-sdk.yml --limit 1 --json databaseId,status,url
```

```bash
gh run watch <run id> -R larryaasen/tingra --exit-status
```

Then read the plan the script printed:

```bash
gh run view <run id> -R larryaasen/tingra --log | grep -A 8 "release-sdk: plan:"
```

Check each line against what you expect:

| Line | It should say |
|---|---|
| `version` | The version from step 1. |
| `toolchain` | The same Xcode as the floor. Each `.swiftinterface` records the compiler that wrote it, and an older Xcode may not read a newer one's, so an SDK built above the floor can shut out authors on the floor. The script refuses to publish unattended from any other compiler. |
| `signing` | `Developer ID Application (TINGRA_SIGN_ID)`. "unsigned" means the secret is missing or empty. |
| `tags` | `plugin-kit-<version>`, `event-bus-<version>` at the current commit. |
| `SDK repo` | `larryaasen/tingra-plug-in-sdk`, release `<version>`. |

The script's last line must be its "dry run" line, saying nothing was changed. If the run stopped earlier, the line starting `release-sdk: ERROR:` says what to fix, in words written for exactly this moment.

## 3. Get the go-ahead, then publish

Tell Larry the version, the commit it will be built from, and that the number is final once published. Wait for a yes in that turn.

```bash
gh workflow run release-sdk.yml -R larryaasen/tingra --ref main
```

Watch it as in step 2. The run gates on Format & Test, archives and verifies the kits, signs them, tags this repo, pushes the SDK repo's files, publishes the release, then downloads the zips back and checks them against the manifest's checksums.

Never echo or print a signing identity, in a command or in your reply: its name carries the Team ID, and this repo and its logs are public.

## 4. Read the result back

The run's own last step already checks the published zips, but confirm what authors will actually see instead of trusting a green tick.

```bash
git ls-remote --tags origin "plugin-kit-<version>" "event-bus-<version>"
```

Both tags exist and name the commit the release was built from.

```bash
gh release view <version> -R larryaasen/tingra-plug-in-sdk --json isDraft,assets --jq '{isDraft, assets: [.assets[].name]}'
```

`isDraft` is false, and the assets are `TingraPlugInKit-<version>.xcframework.zip` and `TingraEventBus-<version>.xcframework.zip`.

For a first publish, or whenever the manifest template in `packaging/sdk/` changed, also resolve the package the way an author would. Do this in a scratch directory outside the repo, and delete it afterward:

```bash
swift package init --type library --name Probe
```

Add `.package(url: "https://github.com/larryaasen/tingra-plug-in-sdk", from: "<version>")` to its dependencies, then:

```bash
swift package resolve
```

A resolve that downloads both binary targets without a checksum error is the proof.

## 5. Close out the release

The release scripts do not touch the docs, so whoever cuts the release does.

- **`CHANGELOG.md`:** move every `sdk:` entry from `# Next` into a new section directly beneath it, headed `# <version> <M/D/YYYY>` (the SDK has no build number). Other products' entries stay in `# Next`. The section's top list becomes the release notes.
- **`docs/TODO.md`:** delete any item this publish finishes.
- **Tell Larry** the line an author adds: `.package(url: "https://github.com/larryaasen/tingra-plug-in-sdk", from: "<version>")`, and that plug-ins built against a local development SDK can now switch to it.

These are ordinary edits. Leave them uncommitted unless Larry asks for a commit.

## When a run stops partway

The release is resumable until the SDK repo's release is published. Run the workflow again: tags that already name the same commit are reused, an unpublished draft is replaced, and the zips are rebuilt so the manifest always matches the assets. If the Format & Test gate already passed for this commit, skip it:

```bash
gh workflow run release-sdk.yml -R larryaasen/tingra --ref main -f skip_tests=true
```

| What the log says | What it means and what to do |
|---|---|
| `missing required repository secrets: …` | A secret named in the message is unset. Larry adds it under the repo's Actions secrets. |
| `The job was not acquired by Runner of type hosted` | No runner was assigned. Nothing ran. Run it again later. |
| `tag … already names …, not HEAD` | This version was tagged at an earlier commit, so it has shipped or begun to. Publishing from a newer commit under the same number is refused. Either release from the tagged commit, or raise `PlugInKitVersion.current` in a change of its own. Never move or delete the tag to get past this. |
| `has already published <version>` | The version is final. A new SDK needs a new version. |
| The run stops after "pushed plugin-kit-… and event-bus-…" with a clone or push error on the SDK repo | The token cannot write to the SDK repo. Larry extends its repository access, updates the secret if the token was regenerated, and the next run resumes. |
| `refusing to publish unattended an SDK built by Xcode …` | The runner's Xcode is not the floor. Check `DEVELOPER_DIR` in the workflow against the image. Do not work around it. |

Only one release runs at a time, and a run in flight is never cancelled by a new one. Do not cancel a run that has reached the publish step: a cancelled run can leave pushed tags with no published SDK. That state is recoverable by running again, but it is not a state to create on purpose.

## Publishing from this Mac instead

The same script publishes locally when the workflow cannot run, with `TINGRA_SIGN_ID` set in the environment. Prefer the workflow: it builds at the pinned floor and signs with the stored certificate, so two releases cannot differ by whose Mac cut them.

If Larry asks for the local path:

- Rehearse first with `scripts/release-sdk.sh --dry-run`, and read its plan as in step 2.
- The Mac's Xcode must be the floor, which the script reads from `DEVELOPER_DIR` in the workflow. Select it with `DEVELOPER_DIR`. On a newer Xcode the script warns and asks before publishing, and the right answer is almost always no.
- The real run signs with a Developer ID identity and prompts at a terminal. Run it only when Larry asks for that run in that turn, or have him run it in his own terminal.

## What this skill does not cover

- A development SDK for building a plug-in locally: `scripts/release-sdk.sh --build-only`, which signs nothing and publishes nothing.
- The Tingra, `tingra-cli`, and Tingra Cameras releases: `scripts/release.sh` and `scripts/release-cameras.sh`, described in `docs/RELEASE.md` and `docs/CLI.md`. None of them touches the kits or cuts a kit tag.
- Why the SDK is built the way it is: `docs/PLUGINS.md`, Decisions 28 and 37.
