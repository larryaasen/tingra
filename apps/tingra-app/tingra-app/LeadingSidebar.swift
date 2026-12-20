//
//  LeadingSidebar.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-08-08.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraComposition
import TingraEventBus
import TingraPlugInKit

/// The main window's leading sidebar: the project's **presets** and the active
/// one's **shots**, the **generators** that synthesize a picture or a sound,
/// the hardware this Mac can see — cameras, displays, audio input devices,
/// audio output devices — the **network** feeds found on the local network,
/// the **windows** and **media** the operator added, and the
/// **destinations** the program streams to, in twelve sections.
///
/// **It is the standard macOS sidebar, and that is what makes it Liquid
/// Glass.** The sidebar is the leading column of the window's
/// `NavigationSplitView`, styled `.sidebar`, so on macOS 26 it picks up the
/// Liquid Glass material automatically from being a standard component
/// compiled against the current SDK. Nothing here applies a glass material by
/// hand, and nothing should: the HIG's rule is that the system draws the
/// sidebar's material, and the app's deployment floor is macOS 15,
/// where `glassEffect` does not exist at all — so a
/// hand-rolled version would be both wrong on 26 and unavailable on 15.
///
/// **Every section collapses, and stays that way.** Each is a `Section` over
/// its own expansion binding, so macOS draws the standard source-list
/// disclosure; which sections are folded away persists in
/// ``SidebarPreferences``, because every source list an operator has used
/// remembers that and one that forgot would read as a bug.
///
/// **The order is the signal path.** Presets hold shots, so they sit above
/// them; a shot is what actually goes to air and is the app's own vocabulary
/// (GLOSSARY.md), so it sits above the inputs it is built from; those run
/// captured picture (cameras, displays, network feeds, then the windows the
/// operator added), synthesized picture, captured sound, synthesized sound,
/// then where sound is monitored; and the destinations the program leaves by
/// are last. Top to bottom, the sidebar reads the way the signal flows.
///
/// **A shot row stages that shot; a camera, display, or generator row stages
/// that input; a preset row switches to that preset.** The staging rows are the
/// preview bus, through the two calls that already own it —
/// ``EngineModel/setPreview(_:)`` for a shot (identical to the shot bank's
/// tiles; clicking the staged shot again leaves it staged) and
/// ``EngineModel/stagePreview(showing:)`` for an input, which stages it
/// **full frame and nothing else** as a **transient** shot — a dashed tile in
/// the bank that is kept only if the operator keeps, edits, or airs it
/// (ARCHITECTURE.md, "The shot bank"). They all carry the same **tally** the
/// bank's tiles do, from the shared `Tally` tints, so a lamp cannot mean red
/// here and green there. Nothing reaches program from the sidebar: staging is
/// not taking, and Take remains the one step to air. The one exception is a
/// shot row in Take to Program, which takes the shot as a bank tile does
/// (``ShotClick``); an input row stages in every mode, since its click may
/// make a transient shot (ARCHITECTURE.md, "Taking a shot with one click").
///
/// **An input row is also how an input becomes a shot.** Each camera,
/// display, and generator row is draggable (``DraggedInput``): dropped on the
/// shot bank it inserts a full-frame authored shot of that input, dropped on
/// the layer editor's list it adds a layer. Its context menu offers the same
/// as a command — **Add Shot Showing …** — for the operator working from the
/// list rather than the bank. The rows are not buttons, because a button's
/// press never becomes a drag (``stagingRow(_:symbol:help:menu:action:)``).
///
/// A preset row is the odd one and is marked differently on purpose: switching
/// preset is not staging, so ``EngineModel/switchPreset(to:)`` is what it
/// calls, and the active preset wears a **checkmark** rather than a lamp —
/// red means on program everywhere else in this app, and a preset is not on a
/// bus. Preset *management* — duplicate, rename, reorder, remove — is the
/// row's context menu (``PresetContextMenu``), and a shot row carries the
/// matching one (``ShotContextMenu``: duplicate, rename, default transition,
/// reorder, delete — the last asking first). **Adding a preset** is the
/// Presets section header's context menu — an **Add Preset** item — the
/// sidebar being the one place presets are always listed (the main window's
/// preset switcher row was removed 2026-09-06 as a repeat of this list). It
/// replaced a borderless `plus.circle` Add Preset button pinned to the
/// sidebar's bottom edge (2026-09-27), so the sidebar carries no control of
/// its own beneath the sections and both things the operator makes here are
/// made the same way. **Adding a shot** is the Shots section header's
/// context menu — an **Add Shot** submenu of the same items the plus button
/// beside the bank's Shots heading and the menu bar's Shots menu offer
/// (``AddShotMenuItems``: an empty shot, or a full-frame shot of any camera,
/// display, or video generator). It replaced an Add Shot row over Add Preset
/// at the bottom edge (2026-09-07): with the bank's button and the Shots
/// menu both in reach, a third always-visible control for the same action
/// was one more than the sidebar needed.
///
/// The audio sections and the destination section do not stage, which is the
/// same rule rather than an inconsistency: staging has no meaning for a
/// microphone, a tone, an output device, or a destination — a preview bus
/// carries picture — and which output the operator monitors through and
/// which destinations are streamed to have controls that own those
/// decisions: the master strip's monitor picker and the streaming panel. The
/// one thing a destination row does offer is **Delete**, behind the same
/// confirmation the shot rows raise.
///
/// **An audio input row is how an input reaches the mixer** (ARCHITECTURE.md,
/// "Per-strip routing", the amendment of 2026-11-07). The sections list every
/// discovered input, because they are the inventory the operator adds from;
/// a row whose input is on the mixer carries a fader mark, and one whose
/// strip is feeding the program lights the program tally. The row's context
/// menu offers **Add to Mixer** or **Remove from Mixer**, and the row drags
/// onto the mixer's strips. An input row whose input has sound beside its
/// picture, such as a network feed or a video file, offers the same items
/// and carries the same mark, since its sound is added by hand too
/// (PLUGINS.md, Decision 59).
///
/// **The lists are live and event-driven, with no work of their own.** Each
/// device section reads a model list the engine already keeps current from the
/// event bus — `device.connected`/`device.disconnected` for the capture
/// devices (``EngineModel/readDeviceLists()``) and the monitor's Core Audio
/// device stream for the outputs — so a device that comes or goes reaches the
/// sidebar as an event rather than a poll. Listing a device also
/// starts nothing: a name in a list needs no frames, so nothing here lights a
/// camera indicator or opens a microphone — a camera starts when a shot
/// references it, including the transient one a click on its row stages, and
/// stops again when that shot is discarded.
struct LeadingSidebar: View {
    /// The engine model. Read for every list; written only through the two
    /// preview calls a row's action makes, and the one delete its shot context
    /// menu confirms.
    let model: EngineModel

    /// The shot row whose Delete is awaiting confirmation, or nil while no
    /// confirmation is up. View-local, like the rename dialogs' subjects in
    /// `ContentView`: which row a dialog is asking about is transient session
    /// state and never reaches the model.
    ///
    /// The **shot** rather than the `ShotID` so the confirmation can name it
    /// without looking it up again — and so a shot removed by another
    /// surface while the dialog is up simply resolves to nothing when
    /// ``EngineModel/removeShot(_:)`` cannot find the id.
    @State private var shotPendingDeletion: Shot?

    /// The destination row whose Delete is awaiting confirmation, or nil while
    /// no confirmation is up — the shot subject's twin, one section down.
    ///
    /// A second property rather than one shared subject told apart by a flag:
    /// the two confirmations ask different questions (a destination's stream
    /// key goes with it; a shot's does not exist), so they are two alerts, and
    /// an alert presents from its own subject.
    @State private var destinationPendingDeletion: SidebarRow?

    /// The shot the rename dialog is editing, or `nil` while it is closed —
    /// transient session state, like ``shotPendingDeletion``, for the
    /// sidebar's shot rename dialog (``ShotRenameDialog``).
    @State private var shotBeingRenamed: Shot?

    /// The shot rename dialog's working text, prefilled with the shot's
    /// current name when the dialog opens.
    @State private var shotRenameText = ""

    /// The preset the rename dialog is editing, or `nil` while it is closed —
    /// transient session state, like ``shotPendingDeletion``, for the sidebar's
    /// rename dialog (``PresetRenameDialog``).
    @State private var presetBeingRenamed: Preset?

    /// The preset rename dialog's working text, prefilled with the preset's
    /// current name when the dialog opens.
    @State private var presetRenameText = ""

    /// The sections currently open, seeded from ``SidebarPreferences`` at
    /// launch and written back as the operator opens and closes them.
    ///
    /// Held in `@State` as well as in preferences rather than read straight
    /// from `UserDefaults` through a binding: a binding whose setter only
    /// wrote to the defaults database would publish nothing, so the section
    /// would not redraw around the click that collapsed it.
    @State private var expandedSections: Set<SidebarSection>

    /// Where the open/closed state persists across launches.
    private let preferences: SidebarPreferences

    /// Creates the sidebar.
    ///
    /// - Parameters:
    ///   - model: The engine model whose shots, devices, and buses it lists.
    ///   - preferences: Where section expansion persists (the standard defaults
    ///     database by default; a throwaway suite under test).
    init(model: EngineModel, preferences: SidebarPreferences = SidebarPreferences()) {
        self.model = model
        self.preferences = preferences
        _expandedSections = State(initialValue: preferences.expandedSections())
    }

    /// The narrowest the sidebar may be dragged: enough for a section header
    /// and a typical shot or device name beside its symbol.
    private static let minimumWidth: CGFloat = 190

    /// The width the sidebar opens at.
    private static let idealWidth: CGFloat = 230

    /// The widest the sidebar may be dragged. Capped because it is a reference
    /// and staging list rather than a working surface — every point it takes
    /// comes off the monitors, which are what the operator actually watches.
    private static let maximumWidth: CGFloat = 340

    /// The sections, in signal order: the presets, then the active one's
    /// shots, then the two kinds of picture — captured, then synthesized —
    /// then the two kinds of sound in the same order, then where sound is
    /// heard, then where the program goes.
    var body: some View {
        List {
            presetSection

            shotSection

            cameraSection

            displaySection

            networkSection

            windowSection

            generatorSection

            mediaSection

            audioInputSection

            audioSection(
                .audioGenerators,
                header: Text("Audio Generators", comment: "Sidebar section heading over the audio generators"),
                rows: SidebarRow.audioRows(
                    from: model.audioInputs, ofKind: .generator, strips: model.mixerStrips,
                    onProgram: model.programInputIDs),
                symbol: "waveform",
                emptyLabel: Text(
                    "No audio generators available",
                    comment: "Sidebar placeholder when no audio generator is registered"
                )
            )

            section(
                .audioOutputs,
                header: Text("Audio Outputs", comment: "Sidebar section heading over the audio output device list"),
                rows: SidebarRow.rows(from: model.monitorDevices),
                symbol: "speaker.wave.2",
                emptyLabel: Text(
                    "No audio outputs connected",
                    comment: "Device rail placeholder when no audio output device is discovered"
                )
            )

            destinationSection
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(
            min: Self.minimumWidth,
            ideal: Self.idealWidth,
            max: Self.maximumWidth
        )
        .accessibilityLabel(Text("Shots and Devices", comment: "Accessibility label of the main window's sidebar"))
        .presetRenameDialog(
            model: model, surface: .sidebar, preset: $presetBeingRenamed, text: $presetRenameText
        )
        .shotRenameDialog(model: model, surface: .sidebar, shot: $shotBeingRenamed, text: $shotRenameText)
        .alert(
            Text("Delete this shot?", comment: "Confirmation alert title before deleting a shot from the sidebar"),
            isPresented: isDeleteConfirmationPresented,
            presenting: shotPendingDeletion
        ) { shot in
            Button(role: .destructive) {
                model.eventBus.tap(
                    "sidebarShotDeleteConfirm.button",
                    domain: .composition,
                    params: ["shot": .string(shot.id.rawValue), "name": .string(shot.name)]
                )
                Task { await model.removeShot(shot.id) }
            } label: {
                Text("Delete", comment: "Sidebar shot context menu item, and its confirmation's confirm button")
            }
            Button(role: .cancel) {
                model.eventBus.tap(
                    "sidebarShotDeleteCancel.button",
                    domain: .composition,
                    params: ["shot": .string(shot.id.rawValue)]
                )
            } label: {
                Text("Cancel", comment: "Rename dialog cancel button, for a shot or a preset")
            }
        } message: { shot in
            Text(
                "\(shot.name) will be removed from the preset. This cannot be undone.",
                comment: "Confirmation alert message before deleting a shot; the placeholder is the shot's name"
            )
        }
        .alert(
            Text(
                "Delete this destination?",
                comment: "Confirmation alert title before deleting a destination from the sidebar"
            ),
            isPresented: isDestinationDeleteConfirmationPresented,
            presenting: destinationPendingDeletion
        ) { row in
            Button(role: .destructive) {
                // The destination id is a param, never the URL and never the
                // key: a destination's secret is in the Keychain and an event
                // param is not where a secret goes (EVENTS.md).
                model.eventBus.tap(
                    "sidebarDestinationDeleteConfirm.button",
                    domain: .output,
                    params: ["destination": .string(row.id)]
                )
                model.removeDestination(ProjectDestinationID(rawValue: row.id))
            } label: {
                Text("Delete", comment: "Sidebar shot context menu item, and its confirmation's confirm button")
            }
            Button(role: .cancel) {
                model.eventBus.tap(
                    "sidebarDestinationDeleteCancel.button",
                    domain: .output,
                    params: ["destination": .string(row.id)]
                )
            } label: {
                Text("Cancel", comment: "Rename dialog cancel button, for a shot or a preset")
            }
        } message: { row in
            Text(
                "\(row.name) and its stored stream key will be removed. This cannot be undone.",
                comment: """
                    Confirmation alert message before deleting a destination; \
                    the placeholder is the destination's name
                    """
            )
        }
    }

    /// Whether the delete confirmation is up — presented while a shot row is
    /// awaiting confirmation, and clearing that row when the alert dismisses
    /// (so Escape and the Cancel button both leave no pending subject behind).
    private var isDeleteConfirmationPresented: Binding<Bool> {
        Binding {
            shotPendingDeletion != nil
        } set: { presented in
            if !presented { shotPendingDeletion = nil }
        }
    }

    /// Whether the destination delete confirmation is up — the shot
    /// confirmation's twin, over its own subject.
    private var isDestinationDeleteConfirmationPresented: Binding<Bool> {
        Binding {
            destinationPendingDeletion != nil
        } set: { presented in
            if !presented { destinationPendingDeletion = nil }
        }
    }

    /// The preset section: one row per preset in the project, switching to it
    /// when clicked, with the active one checked.
    ///
    /// The rows are the staging rows in every respect an operator can see —
    /// same helper, same label, same whole-row target — because a list of
    /// things you click to work in should behave one way. Only the call
    /// differs: ``EngineModel/switchPreset(to:)`` rather than a preview call,
    /// which is why the help tag names switching rather than staging.
    ///
    /// Each row carries the preset context menu — duplicate, rename, reorder,
    /// remove — through ``PresetContextMenu``, with the sidebar's own `tap`
    /// names and Move Up / Move Down, since a vertical list moves things
    /// vertically (``PresetMenuSurface``).
    ///
    /// **Adding a preset is the header's context menu**, the Shots header's
    /// shape one section up: a right-click on the heading that names the
    /// presets offers **Add Preset**, a new empty one at the end of the list
    /// (``EngineModel/addPreset()``). A plain item rather than a submenu, since
    /// a preset has no kinds to choose among. It replaced the Add Preset
    /// button pinned to the sidebar's bottom edge (2026-09-27, Larry). Never
    /// disabled: a project can always hold one more preset. The whole header
    /// row answers the right-click, not just the word.
    ///
    /// Switching **never interrupts what is on program** (GLOSSARY.md,
    /// "Preset"), so this row is safe to click while live.
    private var presetSection: some View {
        stagingSection(
            .presets,
            header: Text("Presets", comment: "Sidebar section heading over the project's presets")
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
                .contextMenu {
                    Button {
                        model.eventBus.tap("sidebarPresetAdd.menuItem", domain: .composition)
                        model.addPreset()
                    } label: {
                        Text("Add Preset", comment: "Button adding a new empty preset to the project")
                    }
                },
            rows: SidebarRow.rows(presets: model.presets, active: model.activePresetID),
            symbol: "square.stack",
            emptyLabel: Text(
                "No presets in this project",
                comment: "Sidebar placeholder when the project has no presets"
            ),
            help: Text("Switch to this preset", comment: "Tooltip on a sidebar preset row"),
            menu: .preset { preset in
                presetRenameText = preset.name
                presetBeingRenamed = preset
            }
        ) { row, activation in
            model.eventBus.tap(
                "sidebarPreset.row",
                domain: .composition,
                params: activation.tapParams(for: row, idKey: "preset")
            )
            // Exact: `PresetID` is a raw-string wrapper, so the row's id is
            // the preset's own identifier and nothing is inferred.
            Task { await model.switchPreset(to: PresetID(rawValue: row.id)) }
        }
    }

    /// The shot section: one row per **authored** shot in the active preset,
    /// staging it on preview when clicked, or taking it in Take to Program
    /// (``ShotClick``), and lit with that shot's tally.
    ///
    /// The transient shot the app creates to stage a clicked input is left
    /// out (``SidebarRow/rows(shots:onProgram:onPreview:)``); it is the
    /// bank's dashed tile, so nothing becomes unreachable by being absent
    /// here.
    ///
    /// The header carries the section's own context menu: an **Add Shot**
    /// submenu of the shared items (``AddShotMenuItems``), so a right-click on
    /// the heading that names the shots is a way to make one — one of the two
    /// section headers with a menu, beside the Presets header's Add Preset,
    /// because they are the two sections listing things the operator makes
    /// here (devices are discovered). The whole header row answers the
    /// right-click, not just the word.
    private var shotSection: some View {
        stagingSection(
            .shots,
            header: Text("Shots", comment: "Sidebar section heading over the active preset's shots")
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
                .contextMenu {
                    Menu {
                        AddShotMenuItems(model: model, surface: .sidebar)
                    } label: {
                        Text("Add Shot", comment: "Button adding a new empty shot to the preset")
                    }
                },
            rows: SidebarRow.rows(
                shots: model.shots,
                onProgram: model.activeShotID,
                onPreview: model.previewShotID
            ),
            symbol: "rectangle.stack",
            emptyLabel: Text(
                "No shots in this preset",
                comment: "Sidebar placeholder when the active preset has no shots"
            ),
            help: model.switchingMode.shotHelp,
            menu: .shot(
                onRename: { shot in
                    shotRenameText = shot.name
                    shotBeingRenamed = shot
                },
                // The menu item only *requests* the deletion (its `tap`
                // reported by the menu); the alert's own button removes.
                onRemove: { shot in shotPendingDeletion = shot }
            )
        ) { row, activation in
            let click = ShotClick(on: .sidebar, mode: model.switchingMode)
            model.eventBus.tap(
                click.tapName,
                domain: .composition,
                params: activation.tapParams(for: row, idKey: "shot")
            )
            // Exact: `ShotID` is a raw-string wrapper, so the row's id is the
            // shot's own identifier and nothing is inferred.
            model.perform(click.action, on: ShotID(rawValue: row.id))
        }
    }

    /// The camera section: one row per discovered camera, staging that camera
    /// full frame on preview when clicked and lit with its tally.
    ///
    /// The heading carries no casting picker (removed 2026-09-13;
    /// ARCHITECTURE.md, "The casting pickers are removed"): which device a
    /// layer shows is the inspector's Input popup, and what to stage is a row
    /// click — a third control over the same decision only disagreed with them.
    private var cameraSection: some View {
        stagingSection(
            .cameras,
            header: Text("Cameras", comment: "Device rail section heading over the camera device list"),
            rows: SidebarRow.rows(
                from: model.cameras,
                ofKind: .camera,
                onProgram: model.programInputIDs,
                onPreview: model.previewInputIDs
            ),
            symbol: "video",
            emptyLabel: Text(
                "No cameras connected",
                comment: "Device rail placeholder when no camera is discovered"
            ),
            menu: .input
        ) { row, activation in
            model.eventBus.tap(
                "sidebarCamera.row",
                domain: .composition,
                params: activation.tapParams(for: row)
            )
            Task { await model.stagePreview(showing: InputID(rawValue: row.id)) }
        }
    }

    /// The display section: one row per discovered display, staging that
    /// display full frame on preview when clicked and lit with its tally.
    ///
    /// The camera section with one word changed, and deliberately so: a
    /// display is a discovered `kind` exactly as a camera is, it produces
    /// picture the same way, and ``EngineModel/stagePreview(showing:)``
    /// already handles it — so anything the two sections did differently would
    /// be an inconsistency rather than a distinction.
    ///
    /// An empty section is more often an **authorization** answer than a
    /// hardware one: every Mac has a display, so nothing listed here usually
    /// means Screen Recording has not been granted, which is why the caption
    /// says "available" rather than "connected".
    private var displaySection: some View {
        stagingSection(
            .displays,
            header: Text("Displays", comment: "Sidebar section heading over the display list"),
            rows: SidebarRow.rows(
                from: model.displays,
                ofKind: .display,
                onProgram: model.programInputIDs,
                onPreview: model.previewInputIDs
            ),
            symbol: "display",
            emptyLabel: Text(
                "No displays available",
                comment: "Sidebar placeholder when no display is discovered"
            ),
            menu: .input
        ) { row, activation in
            model.eventBus.tap(
                "sidebarDisplay.row",
                domain: .composition,
                params: activation.tapParams(for: row)
            )
            Task { await model.stagePreview(showing: InputID(rawValue: row.id)) }
        }
    }

    /// The network section: one row per network feed a plug-in has found,
    /// a picture sent from another computer, staging that feed full
    /// frame on preview when clicked and lit with its tally (PLUGINS.md,
    /// Decision 59).
    ///
    /// The display section over another kind, and deliberately so: a
    /// network feed is discovered as a display is and produces picture the
    /// same way. Its row shows the name its plug-in gives it, which puts the
    /// feed's own name before its computer's, so a name cut at its end still
    /// tells one computer's feeds apart. Listing a feed connects to nothing; it is
    /// received only once a shot shows it.
    ///
    /// A feed's sound reaches the mixer only by hand, as Decision 59 has it:
    /// the row's **Add to Mixer**, a drag of the row onto the strips, or the
    /// mixer's Add Channel menu, which lists the feed under the same
    /// **Network** heading. A feed with a strip carries the on-the-mixer mark.
    ///
    /// An empty section says "found" rather than "connected": nothing listed
    /// means no plug-in has found a feed, which may be no sender on the
    /// network, no network feed plug-in installed, or Local Network access
    /// declined.
    private var networkSection: some View {
        stagingSection(
            .network,
            header: Text(
                "Network",
                comment: "Sidebar section heading over the network feeds a plug-in finds on the local network"),
            rows: SidebarRow.rows(
                from: model.networkInputs,
                ofKind: .network,
                onProgram: model.programInputIDs,
                onPreview: model.previewInputIDs,
                onMixer: Set(model.mixerStrips.map(\.id))
            ),
            symbol: "network",
            emptyLabel: Text(
                "No network feeds found",
                comment: "Sidebar placeholder when no plug-in has found a network feed"
            ),
            menu: .input
        ) { row, activation in
            model.eventBus.tap(
                "sidebarNetwork.row",
                domain: .composition,
                params: activation.tapParams(for: row)
            )
            Task { await model.stagePreview(showing: InputID(rawValue: row.id)) }
        }
    }

    /// The window section: one row per window the project holds as an input,
    /// staging that window full frame on preview when clicked and lit with
    /// its tally — the display section over the project's windows rather
    /// than the discovered displays (ARCHITECTURE.md, "Window capture").
    ///
    /// **Adding a window is the header's context menu**, the Presets
    /// header's shape: windows are the third thing the operator makes here
    /// rather than the Mac discovering, so a right-click on the heading
    /// offers **Add Window…**, which opens the picker
    /// (``WindowPickerSheet``). The Add Shot menu's Window submenu ends in
    /// the same item. A row's own menu adds **Remove Window** under the
    /// input rows' Add Shot Showing …; removing asks nothing first, because
    /// it deletes no file and no shot — a layer bound to the window stays
    /// bound and dormant, and adding the window again is two clicks.
    ///
    /// A row stays listed while its window is closed: the input is waiting
    /// for the window, not gone, and a row that vanished would take the
    /// way to remove it with it.
    private var windowSection: some View {
        stagingSection(
            .windows,
            header: Text("Windows", comment: "Sidebar section heading over the project's window inputs")
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
                .contextMenu {
                    Button {
                        model.eventBus.tap("sidebarWindowAdd.menuItem", domain: .capture)
                        model.isWindowPickerPresented = true
                    } label: {
                        Text("Add Window…", comment: "Menu item opening the sheet that adds a window as an input")
                    }
                },
            rows: SidebarRow.rows(
                from: model.windowInputs,
                ofKind: .window,
                onProgram: model.programInputIDs,
                onPreview: model.previewInputIDs
            ),
            symbol: "macwindow",
            emptyLabel: Text(
                "No windows added",
                comment: "Sidebar placeholder when the project holds no window inputs"
            ),
            menu: .window
        ) { row, activation in
            model.eventBus.tap(
                "sidebarWindow.row",
                domain: .composition,
                params: activation.tapParams(for: row)
            )
            Task { await model.stagePreview(showing: InputID(rawValue: row.id)) }
        }
    }

    /// The Audio Inputs section: the microphones, then the applications the
    /// project holds as audio inputs (ARCHITECTURE.md, "Application audio",
    /// A8).
    ///
    /// **Adding an application is the header's context menu**, the Windows
    /// heading's shape: an application is chosen rather than discovered, so a
    /// right-click on the heading offers **Add Application…**, which opens
    /// the picker (``ApplicationPickerSheet``). An application's row adds
    /// **Remove Application** to the audio rows' menu, and it stays listed
    /// while the application is not running — the input is waiting for it,
    /// not gone.
    private var audioInputSection: some View {
        audioSection(
            .audioInputs,
            header: Text("Audio Inputs", comment: "Sidebar section heading over the audio input device list")
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
                .contextMenu {
                    Button {
                        model.eventBus.tap("sidebarApplicationAdd.menuItem", domain: .capture)
                        model.isApplicationPickerPresented = true
                    } label: {
                        Text(
                            "Add Application…",
                            comment: "Menu item opening the sheet that adds an application as an audio input")
                    }
                },
            rows: SidebarRow.audioRows(
                from: model.audioInputs, ofKind: .microphone, strips: model.mixerStrips,
                onProgram: model.programInputIDs)
                + SidebarRow.audioRows(
                    from: model.audioInputs, ofKind: .application, strips: model.mixerStrips,
                    onProgram: model.programInputIDs),
            symbol: "mic",
            emptyLabel: Text(
                "No audio inputs connected",
                comment: "Device rail placeholder when no audio input device is discovered"
            ),
            symbolForRow: { row in model.isApplication(InputID(rawValue: row.id)) ? "app" : "mic" }
        )
    }

    /// The destination section: one row per destination the program streams
    /// to, inert, each carrying a Delete that confirms first.
    ///
    /// **Inert on purpose.** Editing a destination — its URL, its name, its
    /// stream key, whether it is enabled — is the streaming panel's, and a
    /// second place to make those decisions is a second place for them to
    /// disagree. What the section adds is the answer to "where does this
    /// project stream", visible while the panel is scrolled away.
    ///
    /// **Delete is the exception, and it asks first.** Removing a destination
    /// also clears its stored stream key (``EngineModel/removeDestination(_:)``
    /// — deleting a destination must not leave its secret in the Keychain),
    /// which is exactly the kind of consequence a compact row in a scanned
    /// list should not have on one click. So it takes the shot rows' shape: the
    /// menu item only *requests* the deletion, and the alert's own destructive
    /// button is the sole caller.
    private var destinationSection: some View {
        section(
            .destinations,
            header: Text("Destinations", comment: "Sidebar section heading over the streaming destination list"),
            rows: SidebarRow.rows(destinations: model.destinations, servedSchemes: model.servedSchemes),
            symbol: "antenna.radiowaves.left.and.right",
            emptyLabel: Text(
                "No destinations yet. Add one to stream.",
                comment: "Empty state under the streaming panel's destination list"
            ),
            onDelete: { row in
                model.eventBus.tap(
                    "sidebarDestinationDelete.menu",
                    domain: .output,
                    params: ["destination": .string(row.id)]
                )
                destinationPendingDeletion = row
            }
        )
    }

    /// The video generator section: one row per **generator** that produces a
    /// picture — the bars, PLUGE, alignment, and black patterns — staging it
    /// full frame on preview when clicked and lit with its tally
    /// (GLOSSARY.md, "Generator": an input that synthesizes its content rather
    /// than capturing it).
    ///
    /// Drawn from ``EngineModel/videoInputs`` rather than every registered
    /// generator, and that filter is the point: the 440 Hz tone is a generator
    /// too, and a row that staged it would put an audio input on a video layer
    /// that renders nothing. The tone is listed a section below instead,
    /// inert, beside the microphones it mixes with. Filtering the
    /// **media-role** list by `kind` is the Add Shot menu's own arrangement,
    /// one surface over.
    ///
    /// The heading says **Video** Generators for the same reason: with both
    /// kinds listed, an unqualified "Generators" would name only half of what
    /// the sidebar shows.
    private var generatorSection: some View {
        stagingSection(
            .generators,
            header: Text("Video Generators", comment: "Sidebar section heading over the video generators"),
            rows: SidebarRow.rows(
                from: model.videoInputs,
                ofKind: .generator,
                onProgram: model.programInputIDs,
                onPreview: model.previewInputIDs
            ),
            symbol: "rectangle.checkered",
            emptyLabel: Text(
                "No video generators available",
                comment: "Sidebar placeholder when no video generator is registered"
            ),
            menu: .input
        ) { row, activation in
            model.eventBus.tap(
                "sidebarGenerator.row",
                domain: .composition,
                params: activation.tapParams(for: row)
            )
            Task { await model.stagePreview(showing: InputID(rawValue: row.id)) }
        }
    }

    /// The media section: one row per media file the project holds, staging
    /// that file full frame on preview when clicked and lit with its tally —
    /// the generator section over the project's files rather than the
    /// registry's generators, with each row's symbol saying what kind of
    /// file it is. **Adding lives in the Library alone** (one place adds,
    /// one place stages), so the empty state points there.
    private var mediaSection: some View {
        stagingSection(
            .media,
            header: Text("Media", comment: "Sidebar section heading over the project's media files"),
            rows: SidebarRow.rows(
                from: model.videoInputs,
                ofKind: .media,
                onProgram: model.programInputIDs,
                onPreview: model.previewInputIDs,
                onMixer: Set(model.mixerStrips.map(\.id))
            ),
            symbol: "photo",
            emptyLabel: Text(
                "No media added — add files in the Library",
                comment: "Sidebar placeholder when the project holds no media files"
            ),
            menu: .input,
            symbolForRow: { row in model.kindSymbol(forInput: InputID(rawValue: row.id)) }
        ) { row, activation in
            model.eventBus.tap(
                "sidebarMedia.row",
                domain: .composition,
                params: activation.tapParams(for: row)
            )
            Task { await model.stagePreview(showing: InputID(rawValue: row.id)) }
        }
    }

    /// One clickable section: its heading over a clickable, tally-lit row per
    /// subject, or the given caption when the section is empty.
    ///
    /// Shared by the shot, camera, display, generator, and preset sections
    /// because they differ only in what a click calls — the rows themselves
    /// must look and behave identically, which is what "shots are selectable
    /// like a camera input" means, and what keeps a preset row from becoming a
    /// second kind of thing.
    ///
    /// - Parameters:
    ///   - id: Which section this is, for its expansion and its `tap` name.
    ///   - header: The section's heading — a `Text`, or one carrying the
    ///     section's own context menu (the shots and the presets).
    ///   - rows: The section's rows, already in row order.
    ///   - symbol: The SF Symbol each row is labeled with.
    ///   - emptyLabel: What to show when `rows` is empty.
    ///   - help: The row's tooltip, naming what a click does (staging by
    ///     default, since every section but the presets stages).
    ///   - menu: The context menu the rows carry (``RowMenu``), or nil (the
    ///     default) for a section whose rows carry none.
    ///   - symbolForRow: A per-row symbol overriding `symbol`, for a section
    ///     whose rows are not all one kind of thing (the media files), or nil
    ///     (the default) to label every row with `symbol`.
    ///   - action: What activating a row performs, including its `tap`, given
    ///     how the row was activated.
    /// - Returns: The section.
    private func stagingSection(
        _ id: SidebarSection,
        header: some View,
        rows: [SidebarRow],
        symbol: String,
        emptyLabel: Text,
        help: Text = Text("Stage on preview", comment: "Tooltip on an input tile that stages it on preview"),
        menu: RowMenu? = nil,
        symbolForRow: ((SidebarRow) -> String)? = nil,
        action: @escaping (SidebarRow, RowActivation) -> Void
    ) -> some View {
        Section(isExpanded: expansion(of: id)) {
            if rows.isEmpty {
                emptyLabel
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(rows) { row in
                    stagingRow(row, symbol: symbolForRow?(row) ?? symbol, help: help, menu: menu, action: action)
                }
            }
        } header: {
            header
        }
    }

    /// The context menu a staging section's rows carry.
    enum RowMenu {
        /// The whole shot context menu (``ShotContextMenu``), with what
        /// Rename… does after its `tap` — the sidebar opens its rename dialog
        /// over the shot handed back — and what Delete does after its: the
        /// sidebar **requests** the deletion, raising its confirmation, and
        /// the alert's own button is what removes anything. The shot rows'.
        case shot(onRename: (Shot) -> Void, onRemove: (Shot) -> Void)

        /// The whole preset context menu (``PresetContextMenu``),
        /// with what Rename… does after its `tap` — the sidebar opens its
        /// rename dialog over the preset handed back. The preset rows'.
        case preset(onRename: (Preset) -> Void)

        /// An input row's menu — **Add Shot Showing …**, adding a full-frame
        /// authored shot of the input (``EngineModel/addShot(showing:at:)``)
        /// — and its drag: the row is draggable onto the shot bank and the
        /// layer list (``DraggedInput``), and the mixer's strips when the
        /// input produces sound. An input with sound also gets **Add to
        /// Mixer** or **Remove from Mixer** (``mixerMenuItem(for:row:)``).
        /// The camera, display, network, video generator, and media rows'.
        case input

        /// A window row's menu and drag: everything an input row has, then
        /// **Remove Window** (``EngineModel/removeWindow(_:)``) — a window
        /// is in the list because the operator added it, so the row is
        /// where they take it out again.
        case window
    }

    /// One clickable row: the tally-lit label, with the section's context menu
    /// when it supplies one.
    ///
    /// The menu is attached in a branch rather than always, with `nil` content
    /// for a section without one: an always-attached `.contextMenu` whose body
    /// is empty still claims the right-click, so such a row would answer with
    /// a blank menu instead of the nothing it means. A shot or preset row
    /// whose subject the model no longer holds (a stale row mid-update) gets
    /// no menu either, rather than a menu acting on nothing. An input row
    /// gets its drag here too, beside its menu, since both are "this row is
    /// an input you can make a shot of".
    ///
    /// - Parameters:
    ///   - row: The row to draw.
    ///   - symbol: The SF Symbol for the row's section.
    ///   - help: The row's tooltip, naming what a click does.
    ///   - menu: The section's context menu, or nil for none.
    ///   - action: What activating the row performs, given how it was
    ///     activated.
    /// - Returns: The row.
    @ViewBuilder private func stagingRow(
        _ row: SidebarRow,
        symbol: String,
        help: Text,
        menu: RowMenu?,
        action: @escaping (SidebarRow, RowActivation) -> Void
    ) -> some View {
        // Not a `Button`: a button tracks the mouse from its press to its
        // release, so a press that moves never becomes a drag, and an input
        // row's `.draggable` never started (found 2026-12-18; every staging
        // row had been a plain-style button since its drag was added). The
        // audio rows, which drag, were always a plain label. A tap gesture
        // leaves the press to the drag: a click without movement still
        // stages, a press that moves drags.
        let target = label(row, symbol: symbol)
            // The whole row is the target, not just the glyph and the text.
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .onTapGesture { action(row, .click) }
            // Still a button to the keyboard: with keyboard navigation on,
            // Tab reaches the row and Space performs the click.
            .focusable(interactions: .activate)
            .onKeyPress(.space) {
                action(row, .space)
                return .handled
            }
            // Still a button to VoiceOver, whose press performs the click.
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action(row, .accessibility) }
            .help(help)

        switch menu {
        case .shot(let onRename, let onRemove)?:
            if let shot = model.shots.first(where: { $0.id.rawValue == row.id }) {
                target.contextMenu {
                    ShotContextMenu(model: model, shot: shot, surface: .sidebar, onRename: onRename, onRemove: onRemove)
                }
            } else {
                target
            }
        case .preset(let onRename)?:
            if let preset = model.presets.first(where: { $0.id.rawValue == row.id }) {
                target.contextMenu {
                    PresetContextMenu(model: model, preset: preset, surface: .sidebar, onRename: onRename)
                }
            } else {
                target
            }
        case .input?:
            // Exact: `InputID` is a raw-string wrapper, so the row's id is the
            // input's own identifier and nothing is inferred.
            let input = InputID(rawValue: row.id)
            target
                .draggable(DraggedInput(id: input))
                .contextMenu {
                    addShotMenuItem(showing: input, row: row)
                    // An input with sound beside its picture, such as a
                    // network feed, reaches the mixer from its own row too:
                    // the operator adds its strip by hand (PLUGINS.md,
                    // Decision 59), and this is the row they are looking at.
                    if row.isOnMixer || model.audioInputs.contains(where: { $0.id == input }) {
                        mixerMenuItem(for: input, row: row)
                    }
                }
        case .window?:
            let input = InputID(rawValue: row.id)
            target
                .draggable(DraggedInput(id: input))
                .contextMenu {
                    addShotMenuItem(showing: input, row: row)
                    Divider()
                    Button(role: .destructive) {
                        model.eventBus.tap(
                            "sidebarWindowRemove.menuItem",
                            domain: .capture,
                            params: ["id": .string(row.id), "name": .string(row.name)]
                        )
                        Task { await model.removeWindow(input) }
                    } label: {
                        Text(
                            "Remove Window",
                            comment: "Sidebar window row context menu: removes the window input from the project"
                        )
                    }
                }
        case nil:
            target
        }
    }

    /// An input row's **Add Shot Showing …** item: adds a full-frame authored
    /// shot of the input. Shared by every row menu an input has
    /// (``RowMenu/input``, ``RowMenu/window``).
    ///
    /// - Parameters:
    ///   - input: The row's input.
    ///   - row: The row, for the item's title and its `tap`.
    /// - Returns: The menu item.
    private func addShotMenuItem(showing input: InputID, row: SidebarRow) -> some View {
        Button {
            model.eventBus.tap(
                "sidebarInputAddShot.menu",
                domain: .composition,
                params: ["input": .string(row.id), "name": .string(row.name)]
            )
            Task { await model.addShot(showing: input) }
        } label: {
            Text(
                "Add Shot Showing \(row.name)",
                comment:
                    "Sidebar input row context menu: add a full-frame shot of this input; the placeholder is the input's name"
            )
        }
    }

    /// One inert section: its heading over a row per subject, or the given
    /// caption when there is nothing to list.
    ///
    /// An empty section keeps its heading rather than disappearing, so the
    /// sidebar's shape does not change as hardware comes and goes — and so
    /// "nothing is plugged in" reads as an answer rather than as a section the
    /// operator has to notice is missing.
    ///
    /// - Parameters:
    ///   - id: Which section this is, for its expansion and its `tap` name.
    ///   - header: The section's heading.
    ///   - rows: The section's subjects, already in row order.
    ///   - symbol: The SF Symbol each row is labeled with.
    ///   - emptyLabel: What to show when `rows` is empty.
    ///   - onDelete: What the row's Delete context-menu item requests,
    ///     including its `tap`, or nil (the default) for rows that carry no
    ///     menu — which is every inert section but the destinations. A
    ///     **request**, not the deletion, exactly as in the staging sections.
    /// - Returns: The section.
    private func section(
        _ id: SidebarSection,
        header: Text,
        rows: [SidebarRow],
        symbol: String,
        emptyLabel: Text,
        onDelete: ((SidebarRow) -> Void)? = nil
    ) -> some View {
        Section(isExpanded: expansion(of: id)) {
            if rows.isEmpty {
                emptyLabel
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(rows) { row in
                    inertRow(row, symbol: symbol, onDelete: onDelete)
                }
            }
        } header: {
            header
        }
    }

    /// One inert row: the label, with a Delete context menu when the section
    /// supplies one.
    ///
    /// Branched rather than always-attached for the reason ``stagingRow(_:symbol:help:menu:action:)``
    /// records: an empty `.contextMenu` still claims the right-click, so a
    /// microphone row would answer with a blank menu instead of the nothing it
    /// means.
    ///
    /// - Parameters:
    ///   - row: The row to draw.
    ///   - symbol: The SF Symbol for the row's section.
    ///   - onDelete: The section's delete request, or nil for no menu.
    /// - Returns: The row.
    @ViewBuilder private func inertRow(
        _ row: SidebarRow,
        symbol: String,
        onDelete: ((SidebarRow) -> Void)?
    ) -> some View {
        if let onDelete {
            label(row, symbol: symbol)
                // The whole row answers the right-click, not just the glyph
                // and the text — the staging rows' rule.
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
                .contextMenu {
                    Button(role: .destructive) {
                        onDelete(row)
                    } label: {
                        Text(
                            "Delete",
                            comment: "Sidebar shot context menu item, and its confirmation's confirm button"
                        )
                    }
                }
        } else {
            label(row, symbol: symbol)
        }
    }

    /// One audio input section: its heading over a row per discovered input,
    /// or the given caption when there is nothing to list. The rows do not
    /// stage; they say whether their input is on the mixer and feeding the
    /// program, and they are how an input is added to or taken off the mixer
    /// (``audioRow(_:symbol:)``).
    ///
    /// - Parameters:
    ///   - id: Which section this is, for its expansion and its `tap` name.
    ///   - header: The section's heading.
    ///   - rows: The section's rows (``SidebarRow/audioRows(from:ofKind:strips:onProgram:)``).
    ///   - symbol: The SF Symbol each row is labeled with.
    ///   - emptyLabel: What to show when `rows` is empty.
    ///   - symbolForRow: A row's own symbol, when the section's rows differ
    ///     (the Audio Inputs section's applications), or nil for `symbol`.
    /// - Returns: The section.
    private func audioSection(
        _ id: SidebarSection,
        header: some View,
        rows: [SidebarRow],
        symbol: String,
        emptyLabel: Text,
        symbolForRow: ((SidebarRow) -> String)? = nil
    ) -> some View {
        Section(isExpanded: expansion(of: id)) {
            if rows.isEmpty {
                emptyLabel
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(rows) { row in
                    audioRow(row, symbol: symbolForRow?(row) ?? symbol)
                }
            }
        } header: {
            header
        }
    }

    /// One audio input row: the label, draggable onto the mixer, with a
    /// context menu that adds the input's strip or removes it — whichever
    /// the row's state calls for, so the menu never offers what has already
    /// happened.
    ///
    /// - Parameters:
    ///   - row: The row to draw.
    ///   - symbol: The SF Symbol for the row's section.
    /// - Returns: The row.
    private func audioRow(_ row: SidebarRow, symbol: String) -> some View {
        // Exact: `InputID` is a raw-string wrapper, so the row's id is the
        // input's own identifier and nothing is inferred.
        let input = InputID(rawValue: row.id)
        return label(row, symbol: symbol)
            // The whole row answers the drag and the right-click, not just
            // the glyph and the text.
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .draggable(DraggedInput(id: input))
            .contextMenu {
                mixerMenuItem(for: input, row: row)
                // An application is in the list because the operator added
                // it, so its row is where they take it out again.
                if model.isApplication(input) {
                    Divider()
                    Button(role: .destructive) {
                        model.eventBus.tap(
                            "sidebarApplicationRemove.menuItem",
                            domain: .capture,
                            params: ["id": .string(row.id), "name": .string(row.name)]
                        )
                        Task { await model.removeApplication(input) }
                    } label: {
                        Text(
                            "Remove Application",
                            comment:
                                "Sidebar application row context menu: removes the application input from the project"
                        )
                    }
                }
            }
    }

    /// A row's **Add to Mixer** or **Remove from Mixer** item, whichever the
    /// row's state calls for, so the menu never offers what has already
    /// happened. Shared by every row whose input produces sound: the audio
    /// rows (``audioRow(_:symbol:)``) and the input rows that carry sound
    /// beside their picture, such as a network feed (``RowMenu/input``).
    ///
    /// - Parameters:
    ///   - input: The row's input.
    ///   - row: The row, for its mixer state and its `tap`.
    /// - Returns: The menu item.
    @ViewBuilder private func mixerMenuItem(for input: InputID, row: SidebarRow) -> some View {
        if row.isOnMixer {
            Button(role: .destructive) {
                model.eventBus.tap(
                    "sidebarAudioRemoveFromMixer.menuItem",
                    domain: .audio,
                    params: ["id": .string(row.id), "name": .string(row.name)]
                )
                Task { await model.removeStrip(input) }
            } label: {
                Text("Remove from Mixer", comment: "Context menu item removing an audio input's channel strip")
            }
        } else {
            Button {
                model.eventBus.tap(
                    "sidebarAudioAddToMixer.menuItem",
                    domain: .audio,
                    params: ["id": .string(row.id), "name": .string(row.name)]
                )
                model.addStrip(for: input)
            } label: {
                Text(
                    "Add to Mixer",
                    comment: "Sidebar audio input row context menu: adds the input's channel strip, muted"
                )
            }
        }
    }

    /// A binding to whether one section is open, reporting the disclosure's
    /// own `tap` and persisting the new state as it changes.
    ///
    /// The `tap` rides the **binding setter** rather than an `onChange`, the
    /// rule `Binding.reportingTap` was extracted for: a setter runs only when
    /// the operator works the control, so restoring the persisted state at
    /// launch records no tap nobody made (EVENTS.md, "Where a picker's tap is
    /// reported").
    ///
    /// - Parameter section: The section to bind.
    /// - Returns: The binding.
    private func expansion(of section: SidebarSection) -> Binding<Bool> {
        Binding {
            expandedSections.contains(section)
        } set: { isExpanded in
            model.eventBus.tap(
                section.tapName,
                domain: .composition,
                params: ["expanded": .bool(isExpanded)]
            )
            if isExpanded {
                expandedSections.insert(section)
            } else {
                expandedSections.remove(section)
            }
            preferences.setExpanded(isExpanded, for: section)
        }
    }

    /// One row's label: the tally-lit symbol beside the name, with a trailing
    /// checkmark on the row that is its section's current one.
    ///
    /// The symbol takes ``MultiviewTile/Tally/borderTint`` rather than
    /// `badgeTint`, because a row's symbol reads as a **lamp** and the tally
    /// record is explicit that an unlit lamp is no colour at all, not a grey
    /// one — so an idle row draws in the sidebar's ordinary secondary glyph
    /// colour, and only a shot or input actually on a bus is tinted. Red and
    /// green themselves come straight from the shared tints.
    ///
    /// The checkmark is a **separate** mark rather than a third tally colour,
    /// for the reason ``SidebarRow/isCurrent`` records: the active preset is
    /// not on air, and a lamp is the app's word for on air.
    ///
    /// - Parameters:
    ///   - row: The row to label.
    ///   - symbol: The SF Symbol for the row's section.
    /// - Returns: The label.
    private func label(_ row: SidebarRow, symbol: String) -> some View {
        HStack(spacing: 4) {
            Label {
                // A shot's or preset's name is authored and a device's is
                // reported by discovery; both are runtime data, drawn
                // verbatim. A long one truncates in a column this narrow, so
                // the full text stays reachable as a help tag.
                Text(verbatim: row.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(row.destinationReadiness == .off ? .secondary : .primary)
                    .help(nameHelp(row))
            } icon: {
                rowIcon(row, symbol: symbol)
            }
            .accessibilityValue(accessibilityValue(row))

            if row.isCurrent {
                Spacer(minLength: 0)
                Image(systemName: "checkmark")
                    .foregroundStyle(.tint)
                    .accessibilityLabel(
                        Text("Active", comment: "Accessibility label of the checkmark marking the active preset")
                    )
            }

            if row.isOnMixer {
                Spacer(minLength: 0)
                // A mark, not a lamp: on the mixer is not on air — a muted
                // strip is on the mixer and feeds nothing — so it is drawn
                // in the secondary colour beside the tally rather than as one.
                Image(systemName: "slider.vertical.3")
                    .foregroundStyle(.secondary)
                    .help(
                        Text(
                            "On the mixer",
                            comment:
                                "Help tag and accessibility label of the mark on a sidebar audio row whose input has a channel strip"
                        )
                    )
                    .accessibilityLabel(
                        Text(
                            "On the mixer",
                            comment:
                                "Help tag and accessibility label of the mark on a sidebar audio row whose input has a channel strip"
                        )
                    )
            }
        }
    }

    /// A row's symbol: the section's own, lit by the row's tally — or, for a
    /// destination Start Streaming will skip, a symbol saying why.
    ///
    /// A destination that is **off** draws the slashed antenna, the same
    /// symbol the status bar uses for "not streaming", so the off state reads
    /// by shape and not only by the dimmed name beside it. One that is on but
    /// has **no usable URL** draws the yellow warning triangle the Library
    /// and the Plug-ins pane use for something that needs the operator's
    /// attention.
    ///
    /// - Parameters:
    ///   - row: The row to draw the symbol for.
    ///   - symbol: The SF Symbol for the row's section.
    /// - Returns: The symbol.
    @ViewBuilder private func rowIcon(_ row: SidebarRow, symbol: String) -> some View {
        switch row.destinationReadiness {
        case .off:
            Image(systemName: "antenna.radiowaves.left.and.right.slash")
                .foregroundStyle(.secondary)
        case .needsURL:
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(.yellow)
        case .ready, nil:
            Image(systemName: symbol)
                .foregroundStyle(row.tally?.borderTint ?? .secondary)
        }
    }

    /// A row's help tag: its name, which a narrow column may truncate — and,
    /// for a destination Start Streaming will skip, why and where to fix it,
    /// since the fix lives in another window (Settings ▸ Streaming).
    ///
    /// - Parameter row: The row to describe.
    /// - Returns: The help text.
    private func nameHelp(_ row: SidebarRow) -> Text {
        switch row.destinationReadiness {
        case .off:
            Text(
                "\(row.name) is off. Turn it on in Settings ▸ Streaming to stream to it.",
                comment:
                    "Sidebar destination row tooltip while the destination is turned off; the placeholder is its name"
            )
        case .needsURL:
            Text(
                "\(row.name) needs a streaming URL, such as rtmp://, rtmps://, or srt://, in Settings ▸ Streaming before it can be streamed to.",
                comment:
                    "Sidebar destination row tooltip while the destination is on but has no usable URL; the placeholder is its name"
            )
        case .ready, nil:
            Text(verbatim: row.name)
        }
    }

    /// The state VoiceOver reads after a row's name — today, only a
    /// destination Start Streaming will skip, which a sighted operator tells
    /// by its symbol; empty for every other row.
    ///
    /// - Parameter row: The row to describe.
    /// - Returns: The accessibility value.
    private func accessibilityValue(_ row: SidebarRow) -> Text {
        switch row.destinationReadiness {
        case .off:
            Text("Off", comment: "VoiceOver value of a sidebar destination row whose destination is turned off")
        case .needsURL:
            Text(
                "Needs a URL",
                comment: "VoiceOver value of a sidebar destination row whose destination is on but has no usable URL"
            )
        case .ready, nil:
            Text(verbatim: "")
        }
    }
}
