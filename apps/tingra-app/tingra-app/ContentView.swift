//
//  ContentView.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-07-06.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraComposition
import TingraEventBus
import TingraPlugInKit

/// The main window, in two sections: a **monitoring section** across the top
/// — the preview and program monitors side by side across the full width,
/// the **shot bank** beneath them under a **Shots** heading — over a
/// **control section** carrying the transition panel, the layer-tree editor,
/// the input pickers, and the mixer.
///
/// That is the broadcast switcher's own arrangement (ARCHITECTURE.md, "The
/// main window's two sections"): everything the operator *watches* is above
/// everything the operator *works*, so an eye checking what is about to go to
/// air never has to cross the controls that put it there. The bank's tiles
/// are the same ``MonitorTile`` the monitors and the multiview window draw,
/// over the shared tally tints, so what a tile shows and what its tally
/// reads cannot differ between surfaces.
///
/// Presets are not here at all: the sidebar's Presets section switches among
/// — and manages — the project's presets (``LeadingSidebar``), and a second row
/// of them across the content only repeated what that list already says
/// (removed 2026-09-06; ARCHITECTURE.md, "Multiple presets in the UI").
/// Shots are the bank's (``ShotBankView``): one tile per shot of the active
/// preset, clicked to stage, with the shared context menu, a plus button in
/// the Shots heading that adds one from any camera, display, or video
/// generator, and a drop target for an input dragged from the sidebar; the
/// sidebar's shot rows and the
/// Shots menu (⌘1–⌘9) stage the same shots. The Program and Preview rows of
/// shot buttons this window carried until 2026-09-07 listed exactly what the
/// bank shows and went with it (ARCHITECTURE.md, "The shot bank"). The
/// **transition panel** (``TransitionPanel``) is where
/// what is staged goes to air: Cut, Take with the selected transition — each
/// shot's own default while the picker is on Default, or an explicit cut,
/// dissolve, wipe, or shader as the override (GLOSSARY.md, "Transition")
/// (ARCHITECTURE.md, "The preview bus"); Fade to Black is in the toolbar
/// with Start Streaming and Record (``FadeToBlackButton``). The pickers pick
/// one camera and one display; the
/// editor (``LayerTreeEditorView``) edits the staged shot's layer tree — the
/// program shot's when nothing is staged — live; the mixer panel (``MixerView``) mixes the audio inputs into the
/// program mix Start Streaming puts on air. The streaming and recording
/// panels that closed the column until 2026-09-08 are settings panes now
/// (``StreamingSettingsView``, ``RecordingSettingsView``): destinations and
/// the recording folder are set up before a show, and this column is for
/// working one. This is the step-7 shape — the remaining production surfaces
/// grow from here.
///
/// Every user action here reports its own `tap` event right where it's
/// executed — a picker's `onChange`, a button's action closure — rather than
/// the model doing it on the view's behalf (EVENTS.md, "The `tap`
/// convention"); `model.eventBus` is exposed for exactly this.
struct ContentView: View {
    /// The engine model, bindable so the pickers drive its selection.
    @Bindable var model: EngineModel

    /// Whether the trailing inspector column is shown — the window's state,
    /// owned by the app scene like the sidebar's visibility
    /// (``InspectorCommands``).
    @Binding var isInspectorPresented: Bool

    /// Whether the Program menu's Custom Size… sheet is shown — window
    /// state owned by the app scene (``ProgramCommands``), presented here
    /// because a menu command cannot present a sheet itself.
    @Binding var isCustomSizePresented: Bool

    /// How the panels are arranged and which are hidden, and whether the
    /// window is in Arrange mode, owned by the app scene (``PanelCommands``).
    let panels: PanelArrangement

    /// The window's undo manager, handed to the model on appearance
    /// (``EngineModel/undoManager``).
    @Environment(\.undoManager) private var undoManager

    /// Whether the window's status bar is shown, which the scrolling column
    /// ends short of; absent in a window that was handed none.
    @Environment(StatusBarModel.self) private var statusBar: StatusBarModel?

    /// The shot the bank's rename dialog is editing, or `nil` while it is
    /// closed. View-local, like the layer editor's selection: which shot is
    /// being renamed is transient session state.
    @State private var shotBeingRenamed: Shot?

    /// The rename dialog's working text, prefilled with the shot's current
    /// name when the dialog opens.
    @State private var renameText = ""

    /// The padding around the window's column of panels. Read by
    /// ``StatusBarView`` too, so the bar's readings line up with the panel
    /// titles above them.
    static let columnPadding: CGFloat = 20

    /// The gap between stacked panels, between the two panels of a row, and
    /// between the two monitors inside the Monitors panel.
    private static let sectionSpacing: CGFloat = 12

    /// The shortest the monitors may be, so both stay readable in a window
    /// near the 640-point minimum width.
    private static let minimumMonitorsHeight: CGFloat = 150

    /// The width of the column of panels: the window's width less the
    /// column's padding on both sides.
    ///
    /// - Parameter width: The window's width.
    /// - Returns: The width a full-width row takes.
    private static func columnWidth(forWindowWidth width: CGFloat) -> CGFloat {
        width - columnPadding * 2
    }

    /// The width inside a panel: the panel's width less its own inset on both
    /// sides.
    ///
    /// - Parameter width: The panel's width.
    /// - Returns: The width the panel's content is laid out in.
    private static func contentWidth(forPanelWidth width: CGFloat) -> CGFloat {
        width - PanelChrome<EmptyView, EmptyView>.contentInset * 2
    }

    /// The monitors' height for a given content width: exactly what two
    /// side-by-side 16:9 monitors need when they split it evenly.
    ///
    /// Derived from the **width** rather than taken as a share of the height
    /// because 16:9 monitors have no use for surplus vertical room — a taller
    /// section only grows the letterbox bars above and below the picture. This
    /// way the monitors grow when the window widens, waste nothing when it
    /// heightens, and the panels below scroll into reach either way. The
    /// shot bank sizes its own tiles from the same width
    /// (``ShotBankView/tileHeight(forRowWidth:)``).
    ///
    /// - Parameter width: The width inside the Monitors panel.
    /// - Returns: The monitors' height, floored at ``minimumMonitorsHeight``.
    static func monitorsHeight(forContentWidth width: CGFloat) -> CGFloat {
        let eachMonitorWidth = (width - sectionSpacing) / 2
        return max(minimumMonitorsHeight, eachMonitorWidth * 9 / 16)
    }

    /// The most of the window's height program may take while the preview
    /// monitor is hidden, so the shot bank under it stays on screen.
    private static let programAloneHeightShare: CGFloat = 0.6

    /// The program monitor's size while the preview monitor is hidden: 16:9
    /// across the panel, held to ``programAloneHeightShare`` of the window's
    /// height, but never smaller than it is beside preview.
    ///
    /// - Parameters:
    ///   - width: The width inside the Monitors panel.
    ///   - windowHeight: The height the window shows the column in.
    /// - Returns: The monitor's size.
    static func programAloneSize(forContentWidth width: CGFloat, windowHeight: CGFloat) -> CGSize {
        let pairedHeight = monitorsHeight(forContentWidth: width)
        let height = max(pairedHeight, min(width * 9 / 16, windowHeight * programAloneHeightShare))
        return CGSize(width: min(width, height * 16 / 9), height: height)
    }

    /// The window body: a scrollable column of panels (``PanelColumn``), in
    /// the rows the panel layout gives, one panel or two side by side in
    /// each, with Arrange mode's bar over it while the panels are moved.
    ///
    /// **Why it scrolls, and why the top section is measured rather than
    /// flexible.** The column stacks five surfaces — the monitors and the
    /// bank, the transition panel, the layer editor, the device pickers, and
    /// the mixer (the streaming and recording panels closed it until
    /// 2026-09-08) — and a plain `VStack` resolves a shortfall by
    /// compressing whatever yields first. That is always the monitors, because
    /// they are the only surface with no intrinsic height to defend. At
    /// ordinary window sizes they collapsed to a sliver *and* pushed the camera
    /// and display pickers below the bottom edge, so the operator could neither
    /// read the program nor choose what fed it — the two things this window
    /// exists to do.
    ///
    /// A `ScrollView` gives the column its natural height and lets the window
    /// show a portion of it. That in turn makes the top section's height a
    /// decision rather than a leftover, which it has to be: a scroll view
    /// proposes an **unbounded** height, and under that proposal
    /// ``ShotBankView``'s tiles and the monitors'
    /// `maxHeight: .infinity` have nothing to resolve against. So the section
    /// takes a definite height, derived from the window's width, which is also
    /// what makes the monitors grow when the window does rather than merely
    /// stop shrinking.
    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                PanelColumn(
                    model: model,
                    panels: panels,
                    columnWidth: Self.columnWidth(forWindowWidth: proxy.size.width),
                    spacing: Self.sectionSpacing
                ) { panel, width in
                    self.panel(panel, width: width, windowHeight: proxy.size.height)
                }
                .padding(Self.columnPadding)
            }
            // Arrange mode's bar stays put over the column while it scrolls,
            // since the panels' own controls are inert until Done.
            .safeAreaInset(edge: .top, spacing: 0) {
                if panels.isArranging {
                    PanelArrangeBar(model: model, panels: panels)
                }
            }
            // The column scrolls under the status bar's material but ends
            // above it. Attaching `.inspector` moves this content into a
            // split column that never receives the bar's safe-area inset,
            // so the column leaves the bar's room itself, as the trailing
            // sidebar does (``StatusBarView/occupiedHeight``).
            .safeAreaPadding(.bottom, statusBar?.isVisible == true ? StatusBarView.occupiedHeight : 0)
        }
        // The selected layer's controls, in the trailing sidebar beside the
        // monitors whose handles they describe — outside the scroll, and
        // inside the status bar's inset so the bar runs under both — with
        // the Library beneath them behind a draggable splitter.
        .inspector(isPresented: $isInspectorPresented) {
            TrailingSidebar(model: model)
        }
        .shotRenameDialog(model: model, surface: .switcher, shot: $shotBeingRenamed, text: $renameText)
        .sheet(isPresented: $isCustomSizePresented) {
            ProgramFormatSheet(model: model)
        }
        // Presented here for every surface that opens it (the sidebar's
        // Windows heading and the three Add Shot menus), so it is up
        // whether or not the sidebar is.
        .sheet(isPresented: $model.isWindowPickerPresented) {
            WindowPickerSheet(model: model)
        }
        // The Add Application sheet, opened from the sidebar's Audio Inputs
        // heading, presented here for the same reason.
        .sheet(isPresented: $model.isApplicationPickerPresented) {
            ApplicationPickerSheet(model: model)
        }
        // The window's undo manager is what the Edit menu's Undo drives,
        // and the model is what registers layer edits against it.
        .onAppear {
            model.undoManager = undoManager
            panels.undoManager = undoManager
        }
        // The layer editor follows the buses: a different shot has a
        // different layer tree, so the old selection is meaningless. Here
        // rather than in the editor so the rule runs while it is hidden.
        .onChange(of: model.editedShot?.shot.id) { _, _ in
            model.selectedLayerIndex = nil
        }
        // The actions that change what goes out to viewers are the window's
        // primary actions, and the toolbar is where those live: always on
        // screen, never scrolled away with the panels that configure them.
        // Fade to Black leads — the production control, a master stage over
        // the program — then the two outputs, whose destinations and folder
        // are set up in the settings window. That window's gear comes last,
        // in an item of its own, since it changes nothing on air
        // (``SettingsButton``). Attached here, on the window's content, so
        // they ride the main window alone.
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                // Nothing to take off air, stream, or record until the show
                // is up.
                Group {
                    FadeToBlackButton(model: model)
                    StreamButton(model: model)
                    RecordButton(model: model)
                }
                .disabled(model.isStarting)
            }
            ToolbarItem(placement: .primaryAction) {
                SettingsButton(model: model)
            }
            // The inspector toggle is the trailing-most item, where Xcode
            // and Keynote put theirs (``InspectorButton``).
            ToolbarItem(placement: .primaryAction) {
                InspectorButton(model: model, isPresented: $isInspectorPresented)
            }
        }
    }

    /// One panel, laid out for the width its row gives it.
    ///
    /// - Parameters:
    ///   - panel: The panel.
    ///   - width: The panel's width.
    ///   - windowHeight: The height the window shows the column in.
    /// - Returns: The panel.
    @ViewBuilder
    private func panel(_ panel: MainWindowPanel, width: CGFloat, windowHeight: CGFloat) -> some View {
        let contentWidth = Self.contentWidth(forPanelWidth: width)
        switch panel {
        case .monitors:
            monitorsPanel(contentWidth: contentWidth, windowHeight: windowHeight)
        case .shots:
            shotsPanel(contentWidth: contentWidth)
        case .transition:
            TransitionPanel(model: model)
        case .layers:
            LayerTreeEditorView(model: model)
        case .mixer:
            MixerView(model: model)
        }
    }

    /// The **Monitors** panel: the preview and program monitors side by side
    /// across the panel's width, each captioned beneath with the shot it is
    /// showing.
    ///
    /// The monitors split the width evenly, which makes them the largest
    /// surface in the window at every size — the two pictures an operator
    /// reads most. Under each sits its **shot caption** — the name of the shot
    /// staged on preview, the name of the shot on program — because a picture
    /// alone does not say which shot made it: two shots can look alike on a
    /// monitor and differ in what they reference, and the shot bank's
    /// highlight is scrolled away while the operator watches. The captions
    /// ride outside the monitors' measured height, in their own row, so they
    /// cost the pictures nothing.
    ///
    /// The monitors take a definite height from the panel's width
    /// (``monitorsHeight(forContentWidth:)``), so the panel is laid out by
    /// arithmetic rather than by negotiation; see the body's note on why a
    /// scroll view leaves no other choice, and ``monitorsHeight`` on why the
    /// height comes from the width.
    ///
    /// The View menu's Hide Preview Monitor leaves program alone, larger, in
    /// the middle of the panel (``programAloneSize(forContentWidth:windowHeight:)``).
    /// Preview keeps running behind it, so the header then names a staged
    /// shot that no monitor shows (``StagedShotCue``).
    ///
    /// - Parameters:
    ///   - contentWidth: The width inside the panel.
    ///   - windowHeight: The height the window shows the column in.
    /// - Returns: The Monitors panel.
    private func monitorsPanel(contentWidth: CGFloat, windowHeight: CGFloat) -> some View {
        let showsPreview = !panels.layout.isPreviewMonitorHidden
        let programAlone = Self.programAloneSize(forContentWidth: contentWidth, windowHeight: windowHeight)
        let handlesMonitor = model.editedShot?.handlesMonitor(
            previewShotID: model.previewShotID, isPreviewMonitorShown: showsPreview)
        return PanelChrome(
            Text("Monitors", comment: "Title of the main window panel holding the preview and program monitors")
        ) {
            if !showsPreview,
                let staged = StagedShotCue.unseenShot(staged: model.previewShot, onProgram: model.activeShotID)
            {
                StagedShotCue(name: staged.name)
            }
        } content: {
            HStack(spacing: Self.sectionSpacing) {
                // Preview left of program, the switcher convention: the
                // operator reads left to right, staging then taking.
                // The layer handles ride the monitor showing the edited
                // shot (``EditedShot/handlesMonitor(previewShotID:isPreviewMonitorShown:)``).
                // Square corners on both (Larry, 2026-09-13): a monitor
                // shows the exact pixels going to air, corners included,
                // the way Final Cut's Viewer and every switcher's program
                // pane do; rounding is for tiles that are buttons.
                if showsPreview {
                    MonitorTile(
                        source: model.previewRelay, label: previewLabel, badgeTint: .green,
                        aspectRatio: model.programAspectRatio, cornerRadius: 0,
                        monitorOverlays: model.monitorOverlayLineup(for: .preview)
                    ) {
                        if let edited = model.editedShot, handlesMonitor == .preview {
                            LayerHandlesOverlay(
                                model: model, edited: edited, isMirrored: model.isMonitorMirrored(.preview))
                        }
                    }
                    .snapshotMenu(model: model, subject: .preview, tapName: "previewMonitorSnapshot.menuItem")
                }
                MonitorTile(
                    source: model.programRelay,
                    label: programLabel,
                    badgeTint: .red,
                    aspectRatio: model.programAspectRatio,
                    statusBadge: model.isFadedToBlack ? fadedToBlackLabel : nil,
                    cornerRadius: 0,
                    monitorOverlays: model.monitorOverlayLineup(for: .program)
                ) {
                    if let edited = model.editedShot, handlesMonitor == .program {
                        LayerHandlesOverlay(model: model, edited: edited, isMirrored: model.isMonitorMirrored(.program))
                    }
                }
                .snapshotMenu(model: model, subject: .program, tapName: "programMonitorSnapshot.menuItem")
            }
            .frame(
                maxWidth: showsPreview ? .infinity : programAlone.width,
                minHeight: showsPreview ? Self.monitorsHeight(forContentWidth: contentWidth) : programAlone.height,
                maxHeight: showsPreview ? Self.monitorsHeight(forContentWidth: contentWidth) : programAlone.height
            )
            .frame(maxWidth: .infinity)

            HStack(spacing: Self.sectionSpacing) {
                if showsPreview {
                    shotCaption(
                        model.previewShot,
                        placeholder: Text(
                            "No shot staged", comment: "Caption under the preview monitor when nothing is staged")
                    )
                }
                shotCaption(
                    model.programShot,
                    placeholder: Text(
                        "No shot on program",
                        comment: "Caption under the program monitor when the program is background-only"
                    )
                )
            }
        }
    }

    /// The **Shots** panel: the shot bank (``ShotBankView``), one tile per
    /// shot of the active preset, so the row reads as what the operator can
    /// take rather than as every input the Mac can see (ARCHITECTURE.md, "The
    /// shot bank"). The Add Shot menu rides beside the title, as does the red
    /// cue (``TakeToProgramCue``) while the switching mode is Take to Program.
    /// The View menu's Hide Shots Panel removes the whole panel.
    ///
    /// The bank's tile size comes from the panel's width
    /// (``ShotBankView/tileHeight(forRowWidth:)``), for the reason the
    /// monitors' height does, until the size slider at the header's trailing
    /// end (``ShotSizeSlider``) picks a height for every tile together; a
    /// panel too narrow for every tile wraps them onto more rows and grows to
    /// hold them.
    ///
    /// - Parameter contentWidth: The width inside the panel.
    /// - Returns: The Shots panel.
    private func shotsPanel(contentWidth: CGFloat) -> some View {
        let tileHeight = ShotBankView.tileHeight(
            forRowWidth: contentWidth, chosen: panels.shotTileHeight, aspectRatio: model.programAspectRatio)
        return PanelChrome(Text("Shots", comment: "Heading over the shot bank beneath the monitors")) {
            addShotMenu
            // The bank's red cue: a click on a tile below goes to air.
            if model.switchingMode == .takeToProgram {
                TakeToProgramCue()
            }
            // The size slider sits at the header's far end, where a grid's
            // zoom control sits in the Mac's own photo and file browsers.
            Spacer(minLength: 12)
            ShotSizeSlider(
                model: model,
                chosenHeight: Bindable(panels).shotTileHeight,
                height: tileHeight,
                largestHeight: ShotBankView.largestChosenHeight(
                    forRowWidth: contentWidth, aspectRatio: model.programAspectRatio)
            )
        } content: {
            ShotBankView(model: model, tileHeight: tileHeight) { shot in
                renameText = shot.name
                shotBeingRenamed = shot
            }
        }
    }

    /// The Add Shot menu right after the word Shots in the panel's title: a
    /// plus-in-a-circle glyph opening ``AddShotMenu`` on the bank surface,
    /// the same items as the Shots menu's and the sidebar's Shots section's
    /// Add Shot submenus. It sits beside the heading rather than
    /// as a tile at the end of the bank — or at the far right of the heading,
    /// where a wide window strands it — so the row holds nothing but shots and
    /// the control is next to the word that names what it adds. Not focusable: it is a menu opened by
    /// click, and a focus ring around a bare glyph reads as a stray border.
    private var addShotMenu: some View {
        AddShotMenu(model: model, surface: .bank) {
            Image(systemName: "plus.circle")
                .font(.title3)
                .foregroundStyle(.secondary)
                .contentShape(.rect)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .focusable(false)
        .focusEffectDisabled()
        .help(Text("Add a shot to the active preset", comment: "Tooltip on the Add Shot menu"))
        .accessibilityLabel(Text("Add Shot", comment: "Button adding a new empty shot to the preset"))
    }

    /// One monitor's shot caption: the shot's name, centered under the
    /// monitor it describes, or the given placeholder in secondary color when
    /// that bus carries no shot. The two captions share the monitors' column
    /// split, so each sits under its own picture.
    ///
    /// - Parameters:
    ///   - shot: The shot on that bus, or nil for none.
    ///   - placeholder: What to say when there is none.
    /// - Returns: The caption.
    private func shotCaption(_ shot: Shot?, placeholder: Text) -> some View {
        Group {
            if let shot {
                Text(shot.name)
            } else {
                placeholder
                    .foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .lineLimit(1)
        .truncationMode(.tail)
        .frame(maxWidth: .infinity)
    }

    /// The localized name of the program bus, its monitor's badge. Kept as a
    /// property so the string carries one comment wherever it is used.
    private var programLabel: Text {
        Text("Program", comment: "Name of the program bus — labels its monitor and its switcher row")
    }

    /// The localized name of the preview bus (see ``programLabel``).
    private var previewLabel: Text {
        Text("Preview", comment: "Name of the preview bus — labels its monitor and its switcher row")
    }

    /// The localized badge shown on the program monitor while the program is
    /// faded to black (see ``MonitorTile/statusBadge``).
    private var fadedToBlackLabel: Text {
        Text("Faded to Black", comment: "Badge on the program monitor while the program is faded to black")
    }

}
