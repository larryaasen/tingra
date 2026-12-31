# Next

# 0.3.0 12/31/2026

- engine: Added TingraApplicationAudio, a standalone library capturing an application's sound by process tap.
- engine: Added the optional applications key to the project document.
- repo: Added code coverage to the CI unit test jobs, reported per package and app to Codecov.
- repo: Documented the monitor overlays design, PLUGINS.md Decisions 52 to 57.
- engine: Added TingraMonitorPlugIns, the first-party monitor overlays, and the optional monitorOverlays key.
- engine: Fixed the zebra render test, whose 0.5 grey sat on an 8-bit rounding tie and read back as 127.
- repo: Required running the unit tests of each changed package and app after every code change.
- repo: Added scripts/test-packages.sh, which runs swift test in every package, or in the ones named.
- repo: CI now builds and tests TingraJSONRPC and TingraAppPlugInKit, which its package list had left out.
- engine: Bounded every input's frame and audio streams, so a stalled consumer cannot grow memory.
- engine: Registered the display reconfiguration callback on the main actor, like the workspace observers.
- repo: Added a layer diagram to the README and ARCHITECTURE.md, with the HTML page it is drawn from.
- repo: Added Tingra.app's release, a notarized disk image and tingra cask, cut with the CLI by release.sh.
- engine: Added solo and a monitor feed of its own to AudioMixer, so solo never reaches the program.
- repo: Added render-tingra.swift, the SceneKit source of Tingra's icon, with its variants and a USDZ export.
- repo: Tingra.app's icon is now an Icon Composer file, AppIcon.icon, replacing AppIcon.appiconset.
- repo: Documented the NDI plug-in design, PLUGINS.md Decisions 58 to 66.
- engine: Replaced the fixed rtmp, rtmps, and srt scheme lists with OutputRegistry.servedSchemes.
- engine: Added receivers to the stream.stats event, for an output that reports them.
- repo: Documented the NDI input as built, and how a network sender's clock stays out of timestamps.
- repo: Added the rule for where NDI may be named: never in Tingra.app, elsewhere only as an example.
- engine: The shot renderer now writes program frames in the color space their BT.709 tags name.
- engine: Fixed a movie playback test that waited forever when a slow runner dropped a frame.
- engine: Added attributions to PlugInLoadReport entries, and PlugIn.shownAttributions to TingraHost.
- repo: CI now checks every package in one job and both apps in another, needing 2 xcode-27 runners, not 21.
- repo: Reviewed PERSONAS.md against the shipped app, correcting its statuses, sizes, and list of gaps.

- app: You can now take a shot to program with one click by setting Shot Click to Take to Program.
- app: Tally borders are now 1 point wide everywhere, and you can change their width from the View menu.
- app: You can now hide the shot bank or the mixer from the View menu.
- app: Show Status Bar left General settings; the View menu now shows and hides the status bar.
- app: The mixer lines up its channels, shows a dB scale by each meter, and puts Monitor in its heading.
- app: You can now solo channels to hear them alone on the monitor, while the program mix stays unchanged.
- app: You can now draw tally borders as a one pixel hairline from View > Tally Border Width > Hairline.
- app: Each section of the main window is now its own titled panel, so the window reads as clean rectangles.
- app: You can now pair panels side by side from View > Panel Layout, and hide or show any panel but Monitors.
- app: You can now move panels in View > Arrange Panels by dragging them or with the arrow keys, with undo.
- app: You can now resize two paired panels in Arrange mode, and a pair stacks when the window is too narrow.
- app: A row of the main window can now hold three panels side by side when the window is wide enough.
- app: You can now add a video popped out of a browser into picture in picture from Add Window.
- app: The Shots panel now wraps your shots onto more rows when it is too narrow, so none is cut off.
- app: You can now stack panels in a row, like Shots over Layers beside the Mixer in the Tall Mixer layout.
- app: Tingra has a new icon, a silver T-bar on blue, like the transition lever on a video switcher.
- cli: You can now list network feeds, such as NDI sources, with devices --type network and devices_list.
- cli: You can now stream or probe to any destination scheme a loaded output plug-in serves, such as ndi.
- app: You can now stage NDI sources a plug-in finds from the new Network section and Add Shot submenu.
- app: You can now give a destination any URL scheme a loaded output plug-in serves, such as ndi.
- app: An output that counts no bytes, such as NDI, now shows its receivers and stalls only when frames stop.
- app: Tingra's Local Network prompt now says why it is asked, and its permission prompts are localized.
- app: Fixed a crash when your monitor device reconnects but is not ready to play sound yet.
- app: You can now put a network feed's sound on the mixer from its sidebar row or the Add Channel menu.
- app: Fixed dragging sidebar camera, display, network, and media rows onto the Shots and Mixer panels.
- app: The mixer's Add Channel menu now lists applications under Audio Inputs, as the sidebar does.
- app: Fixed the program looking brighter than its inputs in streams, recordings, monitors, and snapshots.
- app: Fixed the picture jumping brighter as a fade to black begins.
- app: You can now change a loaded plug-in's own settings in Settings > Plug-in Settings, saved on this Mac.
- app: Each shot's shortcut now comes before its name in the Shots panel, so a long name never hides it.
- app: Fixed mixer channels having different heights, so their faders, meters, and mutes line up.
- app: You can now hide the preview monitor from the View menu, for a larger program monitor.
- app: Every View menu item now has a keyboard shortcut, from showing panels to tally border widths.
- app: Settings > Shortcuts now lists every keyboard shortcut, grouped by menu, plug-in commands included.
- app: You can now make the shots larger or smaller with the size slider in the Shots panel's corner.
- app: While Tingra starts, the window now says which project is opening instead of looking empty.
- app: Fixed the main window opening at a smaller size after an update, which stacked its panels.
- app: A plug-in's attributions, such as a trademark line and its link, now show in its settings pane.
- cli: The plug-ins listing now shows each plug-in's attributions, as attributions under --json.

- app: A sidebar row's tap event now says if it came from a click, Space, or an assistive technology.

# 0.2.0 12/31/2026

- sdk: Added the application input kind, for an application's sound captured as an audio input.
- sdk: Added the monitor overlay seam, so a plug-in can draw on any monitor for the operator alone.
- sdk: You can now register a network input, a feed found on the local network such as an NDI source.
- sdk: You can now light an input's own tally lamp from a plug-in, through Input.setTally.
- sdk: You can now report a streaming output's connected receivers, and say it counts no bytes sent.
- sdk: You can now give a plug-in settings of its own, and Tingra.app draws a pane for them.
- sdk: Fixed sound handed to an output plug-in claiming to last hundreds of times its real length.
- sdk: The plug-in kit is now 0.2.0, so an older Tingra refuses a plug-in built for it and says why.
- sdk: You can now give a plug-in attributions, such as a trademark line, and Tingra shows them.

# 0.2.1 11/25/2026

- cameras: Fixed the compact window forgetting its collapsed controls when you quit and reopen the app.

# 0.2.0 11/23/2026

- cameras: You can now collapse the compact window's controls, leaving just the camera picker and preview.
- cameras: Tingra Cameras now quits when you close its last window.

# 0.2.0 11/23/2026

- Bounded the plug-in pane's restart loop: a scene that will not start is reported on the bus, retried four times, then shown as "Plug-in Could Not Start" with Try Again.
- Added Input Settings… to the layer row's context menu.
- app: You can now add an application's sound to the mixer, and it moves off your speakers into the program.
- app: Settings > Permissions now lists System Audio Recording, which the first application capture asks for.
- app: You can now show safe areas, crop guides, and a tally border on a monitor from its Overlays menu.
- app: You can now flip, show blue only, zebra stripes, or alpha on any monitor, input tiles included.
- app: You can now set overlay colors and line widths, show VU meters, and turn overlays on over MCP.
- app: Muting a video file's channel strip no longer freezes its picture in the shot.
- app: Fixed an SRT stream reporting too low a frame rate just after your Mac woke from sleep.
- app: Fixed a crash that could happen when a window input started capturing.

- app: Split the engine model's methods into one source file per area, leaving its state in the main file.
