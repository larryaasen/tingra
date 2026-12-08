# Next

- Added CHANGELOG.md to this project.
- sdk: Added the application input kind, for an application's sound captured as an audio input.
- sdk: Added the monitor overlay seam, so a plug-in can draw on any monitor for the operator alone.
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
