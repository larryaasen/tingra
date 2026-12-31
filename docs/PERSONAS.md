# Tingra: Who Streams, and What They Need

**Status: first draft 2026-11-11, reviewed against the code and docs
2026-12-31.** A working list for checking the feature set against the people
who would use it. Each persona below says who they are, what they set up, and
what they need, with Tingra's answer today. The status of each need comes from
the docs as they stand (README.md, ARCHITECTURE.md, TODO.md, CHANGELOG.md,
CLI.md, MCP.md, DESTINATIONS.md, UVC.md, PLUGINS.md); a need with no record in
them counts as missing.

**The order is how easy each persona is to make successful.** Those Tingra
already serves come first, then the rest by the size of the work still between
them and success; neighbors of a similar size are in no strict order. Each
persona's section opens with a **To succeed** line naming that work. One
persona is placed by decision rather than by size: the plug-in developer (12)
can build engine plug-ins today, but stays after the eleven personas above it.
The sizes are estimates read from the architecture, not measured:

- **S** — a plug-in or a setting on a seam that already exists, such as one
  more effect or media provider.
- **M** — new engine or app work on existing seams, such as a new input kind
  or a change to the mixer or compositor.
- **L** — a new subsystem or a new kind of output, such as titles, captions,
  or a virtual camera.
- **XL** — waits on something outside Tingra's control, or on a design
  decision not yet made.

**What a user can install today.** Tingra.app and `tingra-cli` are at 0.3.0,
released 2026-12-31, and Tingra Cameras is at 0.2.1. All three install with
Homebrew. The CLI streams one camera and one microphone, with no shots and no
compositing, so every persona except 1 and 5 needs the app.

**Key:** ✅ has it · 🟡 has part of it, or a workaround · ❌ missing.
"Planned" means TODO.md or a design record already tracks it. "NDI plug-in"
means Tingra Network Video, which is built but not released.

## At a glance

| # | Persona | Fit today | To succeed | Size |
|---|---|---|---|---|
| 1 | Automation and agent operator | Strong without the app, and where Tingra stands apart | Nothing, without the app; driving the app needs an agent connection to it | — / XL |
| 2 | Solo talker | Strong | Nothing | — |
| 3 | Recorder | Strong in the app | Nothing in the app; a CLI `record` command | — / S |
| 4 | Screen streamer | Strong | Nothing | — |
| 5 | Set-and-forget camera | Good for someone at home in a terminal | Reconnect without a limit, start at login | S, M |
| 6 | Audio show | Fair | Ducking; a limiter on the whole mix | M, M |
| 7 | Fitness or yoga instructor | Weak | Flip, ducking | S, M |
| 8 | Musician | Fair | Channel choice, sync offset | M, M |
| 9 | Avatar streamer | Likely fair, once checked | Check window transparency, or a chroma key | S or M |
| 10 | Reaction or watch-along streamer | Fair | Ducking, clips that pause | M, M |
| 11 | Video podcaster | Fair | EQ and noise removal, automixer, a track per mic, sync offset | S to L |
| 12 | Plug-in developer | Strong for the engine, closed for the app | Nothing for host-tier plug-ins; a published kit and outside extensions for app-tier ones | — / M |
| 13 | Teacher or presenter | Good, with two big holes | Virtual camera, captions | L, L |
| 14 | Live seller | Weak to fair | Live titles, a web page input | L, L |
| 15 | Worship or community volunteer team | Fair | Lyric titles, macros, a scheduled start | L, L, M |
| 16 | Game streamer | Weak to fair | Chroma key, hotkeys, overlays, a web page input | M to L, many |
| 17 | Public meetings | Fair to weak | Automixer, captions, chapter marks | M, L, M |
| 18 | Company webinar or all-hands producer | Fair | Remote speakers, captions, branding | XL, L, M |
| 19 | Live event producer | Fair on switching, weak for a crew | ISO recording, replay, the NDI plug-in's release | Several L |
| 20 | Two-person team: talent and remote producer | Weak | A design decision, then remote control | XL |

## What the order shows

Five personas need no new feature. Four of them lead the list and succeed
today: the **automation operator** (1), the **solo talker** (2), the
**recorder** (3), and the **screen streamer** (4). Those four share a shape:
one or two video inputs, a voice from a microphone, and no web graphics. The
fifth is the **plug-in developer** (12), for host-tier plug-ins: the SDK is
published, and Tingra 0.3.0 loads what is built with it. App-tier plug-ins are
still closed to anyone outside this repo. That persona is placed later by
decision, so it sits lower than its size.

The next six (5 to 10) are each a few small or medium pieces away. Two of the
pieces are S, a flip effect and reconnecting without a limit, and one is only a
check, whether a captured window keeps its transparency. The rest are each M:
ducking, which three of the six want (6, 7, 10), clips that pause, sync
offset, channel choice, an effect chain on the master, and starting at login.
That makes these the cheapest personas to win next, and ducking the piece that
moves the most of them.

From 11 down, every persona but the plug-in developer needs at least one L or
XL feature, and the same few recur: title templates, a web page input,
captions, and macros. Building those four would move most of the rest of the
list.

## 1. Automation and agent operator

No one sits at the switcher. A script runs a stream around the clock, a lab
streams a camera, a developer tests a streaming server, or an AI agent runs the
show on spoken orders: "go live to my Twitch". Today the agent reaches the
daemon, which streams one camera; it cannot reach the app's shots.

**To succeed:** nothing, for streams run without the app; it works today. Driving the app (taking shots, starting the program's stream) needs an agent connection to the app, which does not exist and needs a design decision. **Size:** none, then XL. The other extras (an agent seeing the program, event-driven steps) are wanted, not blocking.

| Need | Status | Notes |
|---|---|---|
| Stream from the command line | ✅ | `tingra-cli stream`, one camera and one mic |
| Stable machine-readable output | ✅ | `--json` events and exit codes as a contract |
| Reconnect on its own | 🟡 | RTMP yes; SRT drops go unseen |
| Run as a background service | ✅ | `serve`, started by launchd on demand |
| Let an AI agent drive it | ✅ | MCP server: stream, record with or without a destination, destinations, devices |
| Find a destination by name | ✅ | `destinations_list`, operator-wide store |
| Drive the app's shots from an agent | ❌ | The app's `shot_take`, `preview_set`, and `program_*` tools answer only app-tier plug-ins over XPC (PLUGINS.md, Decision 14); an agent through `tingra-cli mcp` reaches the daemon, which has no shots |
| Shots and compositing without the app | ❌ | The CLI has no compositor; display, window, and shots are app-only |
| Let the agent see the program | ❌ | Planned: a `program.snapshot` tool |
| Run steps when an event fires | ❌ | Macros not built |
| Test without hardware | ✅ | Bars, tone, black, PLUGE, and the time stamp, timer, and countdown generators |

## 2. Solo talker

Talks to camera: a weekly update, a coach's Q&A, a chat stream. One camera, one
microphone, one service. Wants to press one button and be live, and to trust
that nothing will go wrong.

**To succeed:** nothing; the app does this today. A simpler first run would help most. **Size:** none.

| Need | Status | Notes |
|---|---|---|
| Pick a camera and a microphone | ✅ | Sidebar and mixer; the CLI's `--camera` and `--mic` |
| Use an iPhone as the camera | ✅ | Continuity Camera appears as a camera; it has no picture controls (UVC.md) |
| Go live without knowing server URLs | ✅ | Destination templates: Twitch, YouTube, Facebook Live |
| Keep the stream key safe | ✅ | Keychain storage; keys never reach a log |
| One clear Go Live control and on-air state | ✅ | Start Streaming (⌘G), the status bar |
| Keep a copy of the show | ✅ | Local recording, separate from streaming |
| Fix the webcam's picture (exposure, white balance, focus) | ✅ | For a USB camera that offers controls: Input Settings on the camera's layer, or Tingra Cameras. Not yet checked against a camera in the running app (TODO.md) |
| Come back after a network drop | 🟡 | Three attempts per destination, with no setting to change it; SRT drops go unseen |
| Blur or replace the background without a green screen | 🟡 | Only macOS's own camera effects; nothing in Tingra |
| Come back after a crash | ✅ | Resume Stream offer after a crash while live |
| A simple first run | 🟡 | The app opens as a full switcher; no simple mode or setup guide on record |

## 3. Recorder

Never goes live. Makes a talking-head update, a screen walkthrough for a
teammate, a lesson to upload later. Wants to press Record, press Stop, and
find the file.

**To succeed:** nothing in the app; for CLI users, a `record` command that needs no `--url`. **Size:** none, or S.

| Need | Status | Notes |
|---|---|---|
| Record without streaming | 🟡 | Yes in the app, and for an agent through the daemon; not as a command, since `tingra-cli stream` needs a `--url` |
| Camera, screen, or both in one picture | ✅ | Shots and layers in the app |
| Choose `.mov` or `.mp4` | ✅ | The Recording pane; the file's extension in the CLI |
| Find the take afterwards | ✅ | The Library's Recordings tab: Quick Look, Reveal in Finder |
| Warn before the disk fills | ✅ | A free-space check before recording starts |
| Keep the file if Tingra quits | 🟡 | The file is written in fragments, so a take survives a force quit; a few dropped frames are still under study (TODO.md) |
| Pause and resume a take | ❌ | Not on record |
| Smaller files (HEVC) | ✅ | A Video Codec setting in the Recording pane; HEVC records at 60 % of H.264's video bit rate. `--video-codec hevc` in the CLI |
| Trim the ends | ❌ | Not on record |
| Name titles, a logo | 🟡 | Text and image files as layers |

## 4. Screen streamer

Codes live, draws, edits a photo, plays chess online, walks through a
spreadsheet. The screen or one app's window is the picture; a voice explains
it; a small face cam is optional.

**To succeed:** nothing; the app does this today, an application's sound included. Global hotkeys and chat on screen would help most. **Size:** none.

| Need | Status | Notes |
|---|---|---|
| Capture a display or one window | ✅ | One window keeps the rest of the desktop private |
| A voice from a mic | ✅ | |
| A small face cam in a corner | ✅ | Layers, Crop, Frame |
| Text sharp enough to read | ✅ | Program format up to 4K; the bit rate rises with the size |
| An app's sound (a build's alert, a video, a game) | ✅ | Add Application… puts one app's sound on its own strip. Safari and other WebKit apps cannot be captured (ARCHITECTURE.md, "Application audio"), and there is no input for the whole Mac's sound |
| Hide alerts and private windows from the picture | 🟡 | Window capture hides them; a whole-display capture shows them, with no way to leave a window out |
| Viewers' chat on screen | ❌ | No web page input |
| A "be right back" shot | ✅ | Shots, with an image or text layer |
| Switch shots while another app has focus | ❌ | No global hotkeys |

## 5. Set-and-forget camera

A bird feeder, a fish tank, a building site, a parking lot, a barn at
lambing time. One camera, sometimes a microphone, streaming day and night
to one service. No one watches the Mac; the owner checks in once a day, if at
all.

**To succeed:** reconnect without a limit, and start on its own at login. **Size:** S, then M.

| Need | Status | Notes |
|---|---|---|
| Stream one camera, with or without sound | ✅ | `tingra-cli stream`, `--no-audio` |
| Keep the Mac awake while streaming | ✅ | A running `stream` holds off idle and display sleep |
| Reconnect after a network drop | 🟡 | `--reconnect <n>` per destination; a count, not "forever", and SRT drops go unseen |
| Start on its own at login or after a power cut | ❌ | Nothing starts `stream` at login; the owner would write their own launchd job |
| Set it up without a terminal | ❌ | The app streams, but has no unattended mode or start at launch |
| Recover when the camera is unplugged and plugged back in | ❌ | The unplug and the return are reported as events, but nothing in a running CLI stream starts the camera again |
| Check health from afar | 🟡 | `--json` stats and `--log-file`; nothing pushes a notice when it stops |
| A date and time stamp on the picture | 🟡 | In the app, the time stamp generator is a layer over the camera; `tingra-cli stream` does no compositing, so there `--video-generator time-stamp` replaces the camera |
| Low power, cool Mac | ✅ | Hardware compression, GPU-resident frames |

## 6. Audio show

A radio-style show, a DJ set, a sermon or reading streamed as sound, a talk
show with no cameras. Mics and music carry it; the picture is a still image,
a logo, or black.

**To succeed:** ducking, and a limiter on the whole mix (each strip has one). **Size:** M, M.

| Need | Status | Notes |
|---|---|---|
| Stream sound with a still picture | ✅ | An image file as a layer, or the black generator |
| Sound only | 🟡 | `tingra-cli stream --no-video`; some services refuse a stream with no video |
| Several mics on faders | ✅ | The console mixer |
| Play music files (MP3, AAC, WAV) | ✅ | An audio file is a media input with its own channel strip; it loops while its strip is unmuted |
| A playlist, or play a clip on a button press | ❌ | A file loops from the moment it starts — a video when staged, an audio file when unmuted; once-only play is a planned slice |
| Music from a music app on the Mac | ✅ | The app's sound on its own strip, taken off the speakers while it is in the mix |
| A limiter so the stream never clips | 🟡 | A limiter effect on each strip, before its fader. Nothing limits the program mix, so several loud strips can still add up past full scale; that needs an effect chain on the master, which is not built |
| Talk over the music (ducking) | ❌ | Not on record |
| A higher audio bit rate | ✅ | An Audio Bit Rate setting, up to 320 kbps, for the stream and for the recording; `--audio-bitrate` in the CLI |

## 7. Fitness or yoga instructor

Leads a class from a studio or a living room: one wide camera, a wireless
mic, music, and students who follow along live, often on a private server or
inside a video call. Moves the whole time, so cannot reach the keyboard.

**To succeed:** a flip effect and ducking. Classes held inside a video call also need virtual camera output (L). **Size:** S, M.

| Need | Status | Notes |
|---|---|---|
| A wide camera and a wireless mic | ✅ | Any camera and any audio input |
| Flip the picture left to right, so "raise your right arm" matches | ❌ | Flip Horizontal is a monitor overlay, which only the operator sees; no flip effect for viewers |
| Music under the voice | 🟡 | An audio file plays on its own channel strip, looping; no playlist, and no play-once or pause |
| Music that dips when the instructor speaks (ducking) | ❌ | Not on record |
| An interval or session timer on screen | ✅ | The timer and countdown generators as layers over the camera; an interval is one length that repeats, with no separate work and rest lengths, and starting or resetting is a click in Input Settings |
| Teach inside a video call | ❌ | No virtual camera output |
| Stream to a private server | ✅ | A custom RTMP(S) or SRT destination |
| Switch shots without touching the Mac | ❌ | No global hotkeys, pedal, or control surface; an app-tier plug-in could call the shot tools, but outside authors cannot ship one yet (persona 12), and no agent can reach the app |
| Record the class for members who missed it | ✅ | Local recording |

## 8. Musician

Plays guitar, keys, or a drum kit, and sings. Sound comes in through an audio
interface; one camera shows the player, another the hands. Sound quality
matters more than anything else.

**To succeed:** channel choice on the interface, and sync offset. **Size:** M, M.

| Need | Status | Notes |
|---|---|---|
| An audio interface as an input | ✅ | It appears as an input with its own strip |
| Choose which interface channels feed a strip | ❌ | Not on record |
| Headphone mix of the program | ✅ | The monitor path; most players will monitor from the interface |
| A limiter so a loud chord never clips | ✅ | The limiter effect on the interface's strip holds it under a ceiling. It works before the fader, so keep the fader at or under 0 dB; not yet judged by ear |
| Picture and sound in step | ❌ | Planned: sync offset, not built |
| Two cameras: the player and the hands | ✅ | Shots, multiview |
| A higher audio bit rate | ✅ | An Audio Bit Rate setting, up to 320 kbps, for the stream and for the recording; `--audio-bitrate` in the CLI |
| A separate track per instrument in the recording | ❌ | The recording holds the stereo program mix only |
| Several services at once | ✅ | Multiple destinations |

## 9. Avatar streamer

Streams as an animated character. A face-tracking app reads their face from
the camera and draws the character; the streamer puts the character over a
game, a backdrop, or a chat shot. Otherwise needs what the game streamer (16)
needs.

**To succeed:** check that window capture keeps transparency with a real avatar app; if not, a chroma key. **Size:** S, or M.

| Need | Status | Notes |
|---|---|---|
| Capture the avatar app's window | ✅ | Window capture |
| Keep the window's transparency, so only the character shows | 🟡 | Should work: windows are captured with an alpha channel, and layers are drawn over one another by it. Not tried with an avatar app |
| Green screen, for avatar apps that draw on a flat color | ❌ | No keying effect |
| A voice changer that appears as a mic | 🟡 | Likely works, since a virtual audio device macOS lists as an input appears as one; not checked |
| Game and app sound | ✅ | Each app's sound on its own strip |
| Alerts, chat, and global hotkeys | ❌ | As for the game streamer |

## 10. Reaction or watch-along streamer

Watches a trailer, a match, a video, or a web page with viewers and talks over
it, face in a corner. The clip's sound is half the show.

**To succeed:** ducking, and clips that pause. **Size:** M, M.

| Need | Status | Notes |
|---|---|---|
| Capture the browser or player window | ✅ | Window capture |
| The clip's sound | 🟡 | The player's or browser's sound on its own strip, but not Safari's: its sound comes from a process all WebKit apps share, so the streamer must use another browser |
| Hear the clip while its sound is captured | ✅ | Captured sound leaves the speakers; the audio monitor plays the mix, or a setting on the strip leaves the app audible |
| Play a downloaded video with its sound | ✅ | Video file input with its own strip |
| The clip's sound dips when the streamer talks | ❌ | No ducking |
| Pause or restart the clip on air | ❌ | Not on record; play once, hold, and restart on take are planned slices |
| Face cam over the clip | ✅ | Layers, Crop, Frame |
| A web page as an input, not a captured window | ❌ | No web page input |
| Viewers' chat on screen | ❌ | No web page input |

## 11. Video podcaster

Two to four hosts around a table, each with a mic and often a camera, sometimes
a guest who calls in. Cares most about sound, and edits the recording after.

**To succeed:** EQ and noise removal (the gate, compressor, and limiter are built), an automixer, a track per mic in the recording, and sync offset. Shows with remote guests wait on a call-in path (XL). **Size:** S to L.

| Need | Status | Notes |
|---|---|---|
| A strip per mic: fader, mute, pan, meter | ✅ | The console mixer, in dB |
| Headphone mix for the operator | ✅ | The monitor path to a chosen output device |
| Clean up voices: compressor, limiter, gate, EQ, noise removal | 🟡 | Gate, compressor, and limiter effects on each strip, beside gain, high-pass, and low-pass; not yet judged by ear. No EQ and no noise removal |
| Turn down the mics nobody is speaking into (automixer) | ❌ | Not on record |
| Listen to one mic alone (solo) | ✅ | Solo on each strip, before its fader, heard only on the monitor |
| Line up sound with slow cameras (sync offset) | ❌ | Planned: designed in CLOCK.md, not built |
| Sound that follows the shot | 🟡 | Audio follows video works for a video file's or a network feed's sound; it keys on the strip's own input, so turned on for a mic it silences it. Tying a mic to its host's camera is a planned slice |
| Cut to whoever is talking, on its own | ❌ | Not on record |
| A remote guest calling in | ❌ | No call-in path; WHIP/WHEP waits on `RTCHaishinKit` |
| A track per mic in the recording | ❌ | The recording holds the stereo program mix only |
| A file per camera (ISO recording) | ❌ | Not on record |
| Name titles (lower thirds) | 🟡 | A text file as a layer; no title templates |
| Stream to several services at once | ✅ | One program, many destinations |

## 12. Plug-in developer

Builds what Tingra does not: a network camera input, a new streaming protocol,
an effect, a rundown pane, a chat panel. Needs a stable API and a way to reach
users.

**To succeed:** nothing for host-tier plug-ins (inputs, effects, outputs, tools), which build against the published SDK and load in Tingra 0.3.0 and later. App-tier plug-ins (panes, windows, status items, the app's meters and video) need two things: a published `TingraAppPlugInKit`, which the SDK does not carry, and an app that finds extensions outside its own bundle (PLUGINS.md, "Phase 3"). **Size:** none, then M.

| Need | Status | Notes |
|---|---|---|
| A stable, versioned API | 🟡 | SemVer and Library Evolution; 0.x until NDI, then 1.0 |
| A binary SDK to build against | 🟡 | Host tier: `TingraPlugInSDK` 0.2.0, a Swift package in the public `larryaasen/tingra-plug-in-sdk`. App tier: none |
| Add inputs, effects, outputs, and MCP tools | ✅ | Host-tier `*.tingraplugin` bundles; those built with SDK 0.2.0 need Tingra 0.3.0 or later |
| Add panes, windows, commands, and status items | 🟡 | Built as app-tier ExtensionKit plug-ins, but the app loads only those embedded in it |
| Read the app's meters and video | 🟡 | Built as `tingra/meters` and `tingra/frame`, for app-tier plug-ins only |
| Store secrets and data | 🟡 | Keychain secrets, and project and app storage, for app-tier plug-ins; host-tier ones have no secrets of their own |
| Settings drawn for you | ✅ | Declared `Parameter`s become native controls, and a plug-in's own settings get a pane in Settings > Plug-in Settings |
| Safe when a plug-in crashes | 🟡 | App-tier plug-ins run out of process, so a crash spares the app. Host-tier bundles run in process, so a crash takes Tingra and a live stream down; the load-crash guard and safe mode only help the next launch |
| A worked example | ✅ | The Notes plug-in, the fixture plug-in |
| A place to list and share plug-ins | ❌ | Planned: the plug-in gallery, proposed |

## 13. Teacher or presenter

Teaches a class, runs a webinar, or makes software tutorials. Shows a screen or
one window with their face in a corner, flips between slides, a demo, and a
full-face shot, and often records for later rather than going live.

**To succeed:** virtual camera output and captions. **Size:** L, L.

| Need | Status | Notes |
|---|---|---|
| Capture a display or one window | ✅ | ScreenCaptureKit display and window inputs |
| Face in a corner, rounded, cropped | ✅ | Layers, the Frame and Crop effects |
| Flip between slides, demo, and face | ✅ | Shots, ⌘1–⌘9, Take on ⌘↩, or a take with one click |
| Slides, images, and text as inputs | ✅ | Media plug-in: images, video files, text, Markdown |
| Play a video file with its sound | ✅ | Video file input with its own channel strip |
| An app's sound (a demo clip, a web page) | ✅ | The app's sound on its own strip; for a web page, a browser other than Safari |
| Send the program into a video call as a camera | ❌ | No virtual camera output |
| Speaker notes beside the program | 🟡 | The Notes plug-in pane; no prompter |
| Record for upload later | ✅ | `.mov`/`.mp4`, the Library's Recordings tab |
| Mark chapters in the recording | ❌ | Not on record |
| Captions | ❌ | Not on record |
| Draw or point on the screen | ❌ | Not on record |

## 14. Live seller

Sells live: shows each product to the camera, reads out the price, counts down
a timed deal, and answers questions as orders come in. Often a phone as the
face camera and a second camera looking down at the table.

**To succeed:** titles that change on air, and orders on screen through a web page input. **Size:** L, L.

| Need | Status | Notes |
|---|---|---|
| Two cameras: the seller and the product table | ✅ | Any two cameras, an iPhone included, as shots |
| Product photos | ✅ | Image files as layers |
| Price and deal titles, changed on air | 🟡 | Text files as layers; no title templates and no quick way to change a price live |
| A countdown for a timed deal | ✅ | The countdown generator as a layer: a duration, started, paused, and reset in Input Settings |
| Orders and questions on screen | ❌ | No web page input |
| Portrait for phone viewers and landscape for others, at once | ❌ | One program format per show; a 9:16 crop guide on the monitors helps frame for both |
| Jump to the product shot quickly | 🟡 | ⌘1–⌘9, while Tingra is in front |
| Several services at once | ✅ | Multiple destinations |

## 15. Worship or community volunteer team

A church, a temple, a school assembly. Two to five cameras, often through
capture cards; a computer showing lyrics or slides; a house mixing desk
feeding sound in. The same show every week, run by whichever volunteer turned
up. (Council and board meetings, with their legal duties, are persona 17.)

**To succeed:** lyric and scripture titles, macros, and a scheduled start. **Size:** L, L, M.

| Need | Status | Notes |
|---|---|---|
| Several cameras, capture cards included | ✅ | Capture cards appear as cameras |
| Pan, tilt, and zoom a camera | 🟡 | USB cameras that offer it, in Input Settings or Tingra Cameras; no network camera control |
| The same setup every week | ✅ | Projects, presets, shots, autosave |
| Preview, then take; fade to black | ✅ | Preview and program, Take on ⌘↩, ⇧⌘B |
| Sound from the house desk | ✅ | An audio interface appears as an input |
| Lyrics and scripture on screen | 🟡 | Text and Markdown files; no lyric or slide feed, no title templates |
| A feed from the slides computer over the network | 🟡 | An NDI source as an input, through the NDI plug-in |
| Walk-in music before the start | 🟡 | An audio file on its own channel strip, looping until muted; no playlist |
| A countdown before the start | ✅ | The countdown generator as a layer, counting to a time of day or through a duration |
| Start at a set time | ❌ | Not on record |
| One button for "record, go live, show welcome" | ❌ | GLOSSARY.md defines macros; not built |
| Simple for a new volunteer each week | 🟡 | Shortcuts follow common switcher keys; macros and a simple mode would help most |
| Line up sound with the cameras | ❌ | Planned: sync offset, not built |
| Survive a crash mid-service | ✅ | Resume Stream offer, autosave |
| The app in Spanish or German | ✅ | English, German, Spanish |
| Captions for those who cannot hear | ❌ | Not on record |

## 16. Game streamer

Plays a game on the same Mac, with a face cam, a logo, alerts for new
followers, the chat on screen, and switches between "playing", "be right back",
and "just talking". Often streams to more than one service, and makes short
portrait clips. Tabletop and board game streams belong here too, with an
overhead camera and players who may join from afar.

**To succeed:** chroma key, global hotkeys, overlays above every shot, and a web page input. Each is M or L; the size is in the number of pieces. **Size:** M to L, many.

| Need | Status | Notes |
|---|---|---|
| Capture the game's window or display | ✅ | Window and display inputs |
| Game sound and voice-chat sound | ✅ | Each app on its own strip, with its own fader |
| Face cam, cropped, framed | ✅ | Crop and Frame effects |
| An overhead camera on a table or board | ✅ | Any camera, as its own shot |
| Players joining from afar | ❌ | No call-in path |
| Green screen (chroma key) | ❌ | GLOSSARY.md names keying; no effect yet |
| Background removal without a green screen | ❌ | Not on record |
| A logo or frame above every shot | 🟡 | A layer in each shot; no overlay that sits above all shots |
| Alerts, chat, goal bars (web widgets) | ❌ | No web page input |
| Switch shots while the game has focus | ❌ | ⌘1–⌘9 work only while Tingra is in front; no global hotkeys |
| A button deck or other control surface | ❌ | An app-tier plug-in could drive one through the app's `shot_take` and `preview_set` tools, but outside authors cannot ship one yet (persona 12) |
| Video transitions (stingers) | ❌ | Cut, dissolve, wipe, and shader transitions only |
| Several services at once | ✅ | Multiple destinations, each with its own reconnect |
| Landscape and portrait at the same time | ❌ | Portrait sizes exist, and a 9:16 crop guide, but one program format per show |
| Save the last 30 seconds (replay buffer) | ❌ | Not on record |
| Low cost while the game runs | ✅ | GPU-resident frames, hardware compression |

## 17. Public meetings

A city council, a school board, a court, a zoning hearing. Many mics open
around a table, two or three fixed cameras, sessions that run four hours or
more, and a legal duty to stream, caption, and keep the record. Clerks run it,
not video staff.

**To succeed:** an automixer, captions, and chapter marks. Hybrid meetings also need call-in (XL). **Size:** M, L, M.

| Need | Status | Notes |
|---|---|---|
| Many open mics, turned down when no one speaks into them (automixer) | ❌ | Not on record; each strip is a manual fader |
| Choose channels on the room's audio interface | ❌ | Not on record |
| Several fixed cameras | ✅ | Shots |
| A "recess" or "starting soon" shot | ✅ | Shots with image or text layers |
| Captions, often required by law | ❌ | Not on record |
| Long sessions recorded without a gap | 🟡 | Fragmented recording survives a crash; dropped frames under study; splitting by hour or size not on record |
| Mark each agenda item in the recording (chapters) | ❌ | Not on record |
| The agenda item on screen | 🟡 | Text files as layers; no title templates |
| Remote members and public comment by call-in | ❌ | No call-in path |
| Start at a set time | ❌ | Not on record |
| Easy for a clerk | 🟡 | As for volunteers: macros and a simple mode would help most |

## 18. Company webinar or all-hands producer

Runs a product launch, an all-hands, or a customer webinar. Slides come from a
presenter's Mac, speakers join from other cities, every shot carries the
company's look, the stream often goes to a private server, and IT installs
the software.

**To succeed:** remote speakers, captions, and branding above every shot. **Size:** XL, L, M.

| Need | Status | Notes |
|---|---|---|
| Slides from the presenter's computer | 🟡 | Through a capture card, which appears as a camera, or over the network as an NDI source, through the NDI plug-in |
| Remote speakers | ❌ | No call-in path; WHIP/WHEP waits on `RTCHaishinKit` |
| The company's look on every shot | 🟡 | Layers in each shot; no overlay above all shots, no title templates |
| Captions | ❌ | Not on record |
| Stream to a private server | ✅ | A custom RTMP(S) or SRT destination |
| A countdown before the start | ✅ | The countdown generator as a layer, counting to a time of day or through a duration |
| Audience questions on screen | ❌ | No web page input |
| Installed and set up by IT on managed Macs | 🟡 | A signed, notarized disk image for the app and `.pkg` for the CLI; managed settings not on record |
| Stream keys kept out of logs and files | ✅ | Keychain storage, redaction at every boundary |
| A recording for those who missed it | ✅ | Local recording |

## 19. Live event producer

Sports, conferences, weddings, concerts, tournaments: a small crew, many
cameras, sometimes a feed sent to a far site over SRT. Expects the tools of a
broadcast switcher.

**To succeed:** ISO recording, replay, and the NDI plug-in's release, among others. **Size:** several L.

| Need | Status | Notes |
|---|---|---|
| See every input at once (multiview) | ✅ | Multiview window with tally |
| Preview and program, many transitions | ✅ | Cut, dissolve, wipe, shaders |
| Up to 4K, up to 60 frames a second | ✅ | Program format menu |
| A camera per player at a tournament | ✅ | Capture cards and cameras as inputs, multiview |
| Send over SRT | 🟡 | SRT output works; a dropped SRT link is never reported, so it never reconnects (TODO.md) |
| Send to several services, each reconnecting | ✅ | Multiple destinations |
| A file per camera (ISO recording) | ❌ | Not on record |
| Instant replay | ❌ | Not on record |
| Scoreboards and data-driven graphics | ❌ | No title engine or web page input |
| NDI in and out | 🟡 | Both built, in the NDI plug-in |
| Tally lights on the cameras | 🟡 | NDI sources, through the NDI plug-in; nothing for other cameras |
| Delay a slow input's sound | ❌ | Planned: sync offset, not built |
| Solo, sends, and extra buses for crew feeds | 🟡 | Solo is built; sends and extra buses are planned as later mixer slices |
| One audio track per language, for interpreters | ❌ | The stream and the recording carry one stereo mix |
| A log to review after the show | ✅ | Log window, log file, stream history |
| A hardware control surface | ❌ | Not on record |

## 20. Two-person team: talent and remote producer

One person is on camera; another runs the show from another room, another
Mac, or a tablet. Common for a creator with an editor or a partner, and for
small companies.

**To succeed:** a decision on how anything outside the Mac may control Tingra, then remote control built on it. **Size:** XL, after a design decision.

| Need | Status | Notes |
|---|---|---|
| Switch shots from another device | ❌ | MCP is local by design: a per-user Unix socket, and MCP.md forbids a TCP listener. Remote control needs a design decision first |
| The producer sees the program | 🟡 | By watching the stream, with its delay, or on the same network by NDI output, through the NDI plug-in |
| Cues from the producer to the talent | ❌ | Not on record |
| Both work on one project | ❌ | One project, open on one Mac |
| Control from a phone or tablet | ❌ | Not on record; Tingra is Mac-only |
| An AI agent as the producer | ❌ | An agent reaches the daemon, not the app's shots (persona 1) |

## Out of scope: streaming on the move

Streamers who walk and talk, with a phone and a cellular link, are not
Tingra's. Tingra is a Mac app for a desk, by design (ARCHITECTURE.md, design
principles). They are listed here so the question stays answered.

## The gaps, easiest first

Sized as above. Within a size, the gaps that block more personas come first.
"Blocks" lists the personas whose tables or **To succeed** lines name the gap.

| Gap | Size | Blocks | Tracked? |
|---|---|---|---|
| Release the NDI plug-in: inputs, output, and tally | — | 15, 18, 19, 20 | Yes, TODO.md; built, the release is left |
| Reconnect without a limit, in the CLI and the app | S | 2, 5 | No |
| A `record` command in the CLI | S | 3 | No |
| Leaving chosen windows out of a display capture | S | 4 | No |
| A notice when an unattended stream stops | S | 5 | No |
| Flip the picture left to right, for viewers | S | 7 | No |
| Check that window capture keeps transparency | S | 9 | No |
| EQ as an audio effect | S | 11 | No |
| Global hotkeys | M | 4, 7, 9, 14, 16 | No |
| Sync offset | M | 8, 11, 15, 19 | Yes, TODO.md and CLOCK.md |
| Playlists, and clips that play once or pause | M | 6, 7, 10, 15 | Play-once is a planned slice, TODO.md |
| Ducking: music or a clip dips under a voice | M | 6, 7, 10 | No |
| Starting on its own: at login, or at a set time | M | 5, 15, 17 | No |
| Chroma key and background removal | M | 2, 9, 16 | Keying named in GLOSSARY.md only |
| A simple mode or a guided first run | M | 2, 15, 17 | No |
| Overlays above every shot | M | 16, 18 | Defined in GLOSSARY.md only |
| Choosing channels on a multichannel audio interface | M | 8, 17 | No |
| Pausing, splitting, and trimming a recording | M | 3, 17 | No |
| Automixer for many open mics | M | 11, 17 | No |
| Chapter marks in a recording | M | 13, 17 | No |
| Letting an agent see the program (`program.snapshot`) | M | 1 | Yes, TODO.md |
| Compositing in the CLI: shots, or a time stamp over the camera | M | 1, 5 | CLI.md names it as a later addition |
| Starting a CLI stream's camera again after a replug | M | 5 | No |
| An effect chain on the master, so a limiter can hold the whole mix | M | 6 | No; DONE.md names it as what re-opens the master section |
| Sound that follows a mic's own camera, and cuts to whoever is talking | M | 11 | The sound half is a planned slice, TODO.md |
| App-tier plug-ins from outside authors | M | 7, 12, 16 | Yes, PLUGINS.md, "Phase 3" |
| Drawing or pointing on the screen, and a prompter | M | 13 | No |
| Pan, tilt, and zoom for network cameras | M | 15 | No |
| Video transitions (stingers) | M | 16 | No |
| Settings IT can manage on many Macs | M | 18 | No |
| Sends and extra buses | M | 19 | Yes, TODO.md |
| Title templates, changed on air (lower thirds, lyrics, prices, scores) | L | 3, 11, 14, 15, 17, 18, 19 | Titles defined in GLOSSARY.md only |
| Web page input (alerts, chat, orders, scoreboards) | L | 4, 9, 10, 14, 16, 18, 19 | No |
| Macros and control surfaces | L | 1, 7, 15, 16, 17, 19 | Macros defined in GLOSSARY.md only |
| Captions | L | 13, 15, 17, 18 | No |
| ISO and per-track recording, one track per language included | L | 8, 11, 19 | No |
| Virtual camera output | L | 7, 13 | No |
| Landscape and portrait at the same time | L | 14, 16 | No |
| Replay | L | 16, 19 | No |
| Noise removal | L | 11 | No |
| The plug-in gallery | L | 12 | Yes, TODO.md; proposed, awaiting approval |
| Remote guests and call-in | XL | 11, 16, 17, 18 | WHIP/WHEP waits on `RTCHaishinKit` |
| SRT reconnect after a dropped link | XL | 1, 2, 5, 19 | Yes, TODO.md; waits on HaishinKit |
| An agent connection to the app | XL | 1, 7, 20 | No; agents reach only the daemon, and the app's tools answer only its extensions; needs a decision |
| Sound from Safari and other WebKit apps | XL | 4, 10, 13 | Recorded in ARCHITECTURE.md; one process plays for all of them |
| Remote control from another device | XL | 20 | No, and MCP.md forbids a TCP listener; needs a decision |

## Where Tingra already leads

A native Mac app with a GPU-resident path, several services at once with
per-destination reconnect, an application's sound captured without a loopback
driver, recovery after a crash, and, above all, control by scripts and AI
agents through the CLI and MCP, where Tingra stands apart. The published SDK
gives outside authors a path to fill the engine's gaps above, such as effects,
inputs, and outputs, without waiting on the core.
