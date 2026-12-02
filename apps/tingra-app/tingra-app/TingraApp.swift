//
//  TingraApp.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-07-06.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraAppPlugInKit
import TingraEventBus
import TingraHost

/// The Tingra app entry point (phase 3, scaffolded at roadmap step 6).
///
/// It owns the ``EngineModel`` — the one `@Observable` that boots the host,
/// activates the capture and generator plug-ins, and drives the compositor —
/// and hands it to the main window. The engine starts once the window
/// appears; production controls (presets, shots, the mixer) hang off this
/// same model as they land.
///
/// Not the process entry point itself: ``TingraMain`` is, so `--version` can
/// answer before this value, and the state it owns, exists.
struct TingraApp: App {
    /// The engine model, owned for the app's lifetime.
    @State private var model = EngineModel()

    /// The app's appearance, owned for the app's lifetime and installed on
    /// the application the moment it is created — before the first window is
    /// drawn, so an operator on Dark never sees a light window correct itself
    /// (see ``AppearanceModel``).
    @State private var appearance = AppearanceModel()

    /// Whether the windows carry a status bar, owned for the app's lifetime
    /// so the General settings pane's checkbox reaches every window at once
    /// (see ``StatusBarModel``).
    @State private var statusBar = StatusBarModel()

    /// When the app launched, recorded as it is created — the About pane's
    /// uptime counts from here (see ``AppUptime`` for why the app records it
    /// rather than asking the system).
    @State private var uptime = AppUptime()

    /// The app-tier plug-in host, owned for the app's lifetime: discovers
    /// the ExtensionKit extensions embedded in the app, fills the pane and
    /// command registries, and hosts each plug-in's process on demand
    /// (PLUGINS.md, "The app side").
    @State private var plugInHost = AppPlugInHost()

    /// Whether the main window's sidebar is showing — the split view's own
    /// state, held here so the View menu's Show/Hide Sidebar item can read and
    /// write it (see ``SidebarVisibilityCommands``).
    ///
    /// It starts at `.all` rather than `.automatic` for one reason: the menu
    /// item's title has to say *show* or *hide*, and `.automatic` is neither —
    /// it is "let the system decide", which the item cannot print.
    @State private var sidebarVisibility: NavigationSplitViewVisibility = .all

    /// Whether the Program menu's Custom Size… sheet is shown
    /// (``ProgramCommands``, ``ProgramFormatSheet``) — window state, owned
    /// here like the inspector's visibility because a menu command cannot
    /// present a sheet itself.
    @State private var isCustomSizePresented = false

    /// Whether the main window's trailing inspector column is shown
    /// (``InspectorCommands``) — restored at launch from, and written back
    /// to, ``WindowLayoutPreferences``, so the column reopens as the operator
    /// left it. Shown on a fresh install.
    @State private var isInspectorPresented = WindowLayoutPreferences().isInspectorPresented

    /// How the main window's panels are arranged, and whether the window is
    /// in Arrange mode (``PanelCommands``). Restored at launch and written
    /// back on change, like the inspector. Standard on a fresh install.
    @State private var panels = PanelArrangement()

    /// The delegate that holds quitting open until a recording in flight is
    /// finalized (see ``TingraAppDelegate``).
    @NSApplicationDelegateAdaptor(TingraAppDelegate.self) private var appDelegate

    /// The identifier the View menu's Multiview command opens.
    static let multiviewWindowID = "multiview"

    /// The identifier the app menu's Settings… command opens.
    static let settingsWindowID = "settings"

    /// The identifier Window ▸ Log and the Logging pane's Show Log open.
    static let logWindowID = "log"

    /// The identifier a plug-in's window opens under, one window per
    /// `PaneID` value (``PlugInWindowView``).
    static let plugInWindowID = "plugInWindow"

    /// The identifier every Overlays submenu's Overlay Settings… opens.
    static let overlaySettingsWindowID = "overlaySettings"

    /// The scenes: the main production window, the multiview monitoring
    /// window it can open, and the settings window (``SettingsView``).
    ///
    /// The main window is a two-column `NavigationSplitView`: the shot and
    /// device sidebar on the leading edge (``LeadingSidebar``) beside the
    /// production surfaces (``ContentView``). A standard split view rather
    /// than a hand-built column, because the standard sidebar is what carries
    /// the system's own material — Liquid Glass on macOS 26 — its collapse and
    /// resize behavior, and its toolbar toggle, none of which an app should
    /// reimplement (see ``LeadingSidebar``). The detail column keeps the minimum
    /// size the production surfaces need, so the sidebar's own minimum widens
    /// the window rather than squeezing them.
    ///
    /// The **status bar** rides on the detail column rather than under the
    /// whole split view, which is where every macOS window that has both puts
    /// it: a sidebar's material runs the full height of the window, so a bar
    /// drawn across the bottom of it would cut the one surface the system draws
    /// for us (see ``LeadingSidebar``). A bottom safe-area inset rather than a
    /// row in the stack, so it stays put while the production surfaces scroll
    /// (``StatusBarView``).
    var body: some Scene {
        WindowGroup {
            NavigationSplitView(columnVisibility: $sidebarVisibility) {
                LeadingSidebar(model: model)
            } detail: {
                ContentView(
                    model: model,
                    isInspectorPresented: $isInspectorPresented,
                    isCustomSizePresented: $isCustomSizePresented,
                    panels: panels
                )
                .frame(minWidth: 640, minHeight: 480)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    StatusBarView(model: model, statusBar: statusBar)
                }
            }
            // The window is titled for the open project, with the document
            // proxy icon every Mac document window carries, so a switch is
            // visible where the eye expects it (ARCHITECTURE.md, "Projects
            // as documents").
            .navigationTitle(model.projectName)
            // Beneath it, the active preset, labeled as one: a bare preset
            // name under a project's name reads as a second name for the
            // project (Larry, 2026-09-27). Follows a switch or a rename, and
            // ends in "Safe Mode" for a launch that loaded no plug-in
            // bundles — the subtitle shows even with the status bar hidden
            // (PLUGINS.md, Decision 31).
            .navigationSubtitle(windowSubtitle)
            .navigationDocument(model.projectURL)
            // Written on every change, whichever control made it — the View
            // menu's item or the toolbar button — so the column reopens at
            // the next launch as it was left.
            .onChange(of: isInspectorPresented) { _, isPresented in
                WindowLayoutPreferences().setInspectorPresented(isPresented)
            }
            .task {
                // The unit tests' host launches the app only so the test
                // bundle can load; the engine stays down so a test run never
                // touches the developer's devices, project, or preferences
                // (``LaunchEnvironment``).
                guard !LaunchEnvironment.isTestHost else { return }
                appDelegate.model = model
                // A document double-clicked to launch the app arrived at the
                // delegate before the model existed; handed over before the
                // boot, it is the project the boot loads.
                for url in appDelegate.takePendingProjectURLs() {
                    await model.openProjectWhenReady(url)
                }
                await model.start(launch: appDelegate.safeModeLaunch)
                reportDamagedPanelLayout()
                plugInHost.start(model: model)
            }
            .environment(plugInHost)
            .environment(statusBar)
        }
        .commands {
            ProjectCommands(model: model)
            WindowCloseCommands(model: model)
            PlugInCommands(model: model, host: plugInHost)
            SidebarVisibilityCommands(model: model, visibility: $sidebarVisibility)
            InspectorCommands(model: model, isPresented: $isInspectorPresented)
            ProgramCommands(model: model, isCustomSizePresented: $isCustomSizePresented)
            PresetCommands(model: model)
            ShotCommands(model: model)
            LayerCommands(model: model)
            MultiviewCommands(model: model)
            TallyBorderCommands(model: model)
            PanelCommands(model: model, panels: panels)
            StatusBarCommands(model: model, statusBar: statusBar)
            SettingsCommands(model: model)
            QuitCommands(model: model)
            LogFileCommands(model: model)
            LogWindowCommands(model: model)
        }

        // Multiview is a **separate window**, not a panel: the main window
        // already carries both monitors, the shot bank, the layer
        // editor, the mixer, and the destination list, and a tile grid would
        // compete with the very surfaces it duplicates. A window also puts it
        // on a second display for free — and its closed state is what makes
        // multiview genuinely free, since nothing draws and nothing is read
        // while it is shut (ARCHITECTURE.md, "Multiview").
        Window(
            String(
                localized: "Multiview",
                comment: "Title of the multiview monitoring window, and its View-menu command"
            ),
            id: Self.multiviewWindowID
        ) {
            MultiviewView(model: model, statusBar: statusBar)
                .frame(minWidth: 640, minHeight: 400)
                .environment(plugInHost)
                .closesWithCloseCommand()
        }

        // Settings is a `Window` rather than the `Settings` scene, for one
        // reason that is visible the moment you look at the two side by side:
        // **a `Settings` scene does not run its sidebar under the title bar.**
        // Its split view starts below the title bar, so the source list draws
        // as a card floating in the content area, where every other sidebar on
        // this Mac — the main window's above, Xcode 26's settings window, the
        // Finder's — runs the full height of the window with the
        // close/minimize/zoom buttons sitting on it. A `Window` scene gets the
        // main window's treatment, which is exactly the treatment wanted here.
        //
        // `SettingsCommands` puts Settings… back where macOS reserves it,
        // under ⌘, in the app menu, so nothing an operator can see moved.
        // A `Window` scene also lists itself in the Window menu, which for
        // this one is a second Settings item two menus over from the real
        // one; `commandsRemoved()` drops the scene's own commands so the app
        // menu's is the only Settings item, as in every other Mac app.
        Window(
            String(
                localized: "Settings",
                comment: "Title of the settings window, and the toolbar button that opens it"
            ),
            id: Self.settingsWindowID
        ) {
            SettingsView(model: model, appearance: appearance, uptime: uptime)
                .environment(plugInHost)
                .closesWithCloseCommand()
        }
        .windowResizability(.contentMinSize)
        .commandsRemoved()

        // The log is a **window**, not a panel: a log wants width and stays
        // open across projects, the way Xcode's and Console's do. It reads
        // the log file and follows the bus only while it is open, so closed
        // it holds nothing (ARCHITECTURE.md, "The log window").
        // `LogWindowCommands` puts Window ▸ Log in the menu with a `tap`;
        // `commandsRemoved()` drops the scene's own item, which has no
        // closure to report one from.
        Window(
            String(localized: "Log", comment: "Title of the log window, and its Window-menu command"),
            id: Self.logWindowID
        ) {
            LogWindowView(model: model)
                .frame(minWidth: 560, minHeight: 320)
                .closesWithCloseCommand()
        }
        .defaultSize(width: 1000, height: 640)
        .commandsRemoved()

        // Overlay Settings is a window, not a popover per monitor: a monitor
        // overlay's values are the same on every monitor it is drawn on, so
        // one surface edits them all, and it stays open beside the
        // monitors while the operator watches a change land. Opened by
        // Overlay Settings… in any Overlays submenu, which is where the
        // `tap` is; the scene's own commands are dropped for the reason the
        // log's are.
        Window(
            String(
                localized: "Overlay Settings",
                comment: "Title of the window editing the monitor overlays' settings"),
            id: Self.overlaySettingsWindowID
        ) {
            MonitorOverlaySettingsView(model: model)
                .frame(minWidth: 360, minHeight: 280)
                .closesWithCloseCommand()
        }
        .defaultSize(width: 420, height: 560)
        .commandsRemoved()

        // A plug-in's windows: one scene for all of them, a window per
        // `PaneID` value, so opening a window that is already open brings
        // it forward instead of making a second — a plug-in's window is a
        // single surface, like Multiview and the log. Opened by the
        // plug-in's command that names it (``PlugInCommands``), which is
        // where the `tap` is; the scene's own commands are dropped for the
        // reason the log's are.
        WindowGroup(id: Self.plugInWindowID, for: PaneID.self) { $window in
            PlugInWindowView(window: window, host: plugInHost)
                .frame(minWidth: 320, minHeight: 240)
                .closesWithCloseCommand()
        }
        .defaultSize(width: 640, height: 480)
        .commandsRemoved()
    }

    /// Reports a stored panel layout too damaged to read, which the window
    /// replaced with Standard at launch (``WindowLayoutPreferences/panelLayout``).
    /// Called once the engine is up, so the event reaches the log.
    private func reportDamagedPanelLayout() {
        do {
            _ = try WindowLayoutPreferences().loadPanelLayout()
        } catch {
            model.eventBus.error(
                "panelLayout.load",
                domain: .platform,
                params: [
                    "error": .string(
                        "The stored main window panel layout could not be read, so the Standard layout is shown; "
                            + "the next change to the layout replaces it: \(error)")
                ]
            )
        }
    }

    /// The main window's subtitle: the active preset's name labeled as a
    /// preset — "Main preset" — or nothing before a preset is active, ending
    /// in "Safe Mode" when this launch is in safe mode.
    private var windowSubtitle: Text {
        let inSafeMode = model.safeModeTrigger != nil
        guard let name = model.activePresetName else {
            guard inSafeMode else { return Text(verbatim: "") }
            return Text(
                "Safe Mode",
                comment: "Main window subtitle for a launch that loaded no plug-in bundles, before a preset is active")
        }
        guard inSafeMode else {
            return Text(
                "\(name) preset",
                comment: "Main window subtitle naming the active preset; the placeholder is the preset's name")
        }
        return Text(
            "\(name) preset — Safe Mode",
            comment:
                "Main window subtitle naming the active preset in a launch that loaded no plug-in bundles; the placeholder is the preset's name"
        )
    }
}

/// Holds quitting open until a recording in flight has been finalized, and
/// turns off the window tabbing this app has no use for.
///
/// SwiftUI gives a scene no async hook that runs before the process exits, and
/// a recording that is not finalized is an **unplayable file** — the one piece
/// of the operator's work the app can actually destroy by quitting. AppKit's
/// `applicationShouldTerminate(_:)` is the sanctioned way to ask for that time:
/// answer `.terminateLater`, close the file, then let the quit proceed
/// (ARCHITECTURE.md, "Recording in the app").
///
/// A quit with nothing recording is unchanged — it terminates immediately.
final class TingraAppDelegate: NSObject, NSApplicationDelegate {
    /// The engine model, handed over once the main window's task runs.
    var model: EngineModel?

    /// How this launch treats plug-in bundles, decided before any window
    /// exists and before the engine boots (``SafeModeLaunch``).
    private(set) var safeModeLaunch = SafeModeLaunch.normal

    /// Project documents the Finder asked the app to open before the main
    /// window's task handed the model over — a document double-clicked to
    /// launch the app — in the order they arrived.
    private var pendingProjectURLs: [URL] = []

    /// Hands over the project documents that arrived before the model did,
    /// emptying the list.
    ///
    /// - Returns: The documents, in the order they arrived.
    func takePendingProjectURLs() -> [URL] {
        defer { pendingProjectURLs = [] }
        return pendingProjectURLs
    }

    /// Opens a project document the Finder handed the app — a double-click,
    /// a drop on the Dock icon, or `open` from a shell. The last one wins
    /// when several arrive at once, since the app keeps one project open;
    /// before the model exists they wait for the main window's task
    /// (``takePendingProjectURLs()``).
    ///
    /// - Parameters:
    ///   - application: The application (unused).
    ///   - urls: The documents to open.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let model else {
            pendingProjectURLs.append(contentsOf: urls)
            return
        }
        guard let url = urls.last else { return }
        Task { await model.openProjectWhenReady(url) }
    }

    /// Turns off automatic window tabbing, before any window exists.
    ///
    /// That single line is what removes **Show Tab Bar** and **Show All Tabs**
    /// from the View menu: AppKit contributes both to every app whose windows
    /// can be tabbed, and they are the only two items in Tingra's View menu
    /// that do nothing an operator wants. Tabbing production windows together
    /// is not a workflow this app has — the main window is one per show, and
    /// multiview's whole point is to sit on a *second display*, which is the
    /// opposite of being folded into a tab beside the window it monitors.
    ///
    /// It belongs in `applicationWillFinishLaunching` rather than
    /// `applicationDidFinishLaunching`: the setting is read as each window is
    /// created, and by "did" the first window already exists.
    ///
    /// Safe mode is decided here too, for the same reason: before the main
    /// window exists, so its task boots the engine with the answer, and
    /// early enough to read Shift while the operator is still holding it
    /// (PLUGINS.md, Decision 32). The unit tests' host skips it, so a test
    /// run never reads the developer's record or asks a question.
    ///
    /// - Parameter notification: The launch notification (unused).
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        guard !LaunchEnvironment.isTestHost else { return }
        let record = PlugInLaunchRecord()
        let lastRunBundles = record.read()
        // Read once: this run writes its own record when its bundles load.
        record.remove()
        safeModeLaunch = SafeModeLaunch.decide(
            shiftHeld: NSEvent.modifierFlags.contains(.shift), lastRunBundles: lastRunBundles,
            ask: UncleanExitAlert.ask(bundles:))
    }

    /// Removes the record of this run's plug-in bundles: a run that reaches
    /// here ended cleanly, so the next launch has nothing to offer.
    ///
    /// - Parameter notification: The termination notification (unused).
    func applicationWillTerminate(_ notification: Notification) {
        guard !LaunchEnvironment.isTestHost else { return }
        PlugInLaunchRecord().remove()
    }

    /// Edit > Cut, for the layer editor: cuts the selected layer.
    ///
    /// **Why the Edit menu's three pasteboard actions are handled here.**
    /// They travel the responder chain, and the application delegate is its
    /// last stop: a focused text field answers first, so copying in a pixel
    /// field or a name field is untouched, and only an action nothing in
    /// the window claimed reaches the layer editor. That makes ⌘C and ⌘V
    /// work wherever the focus happens to be — on the layer list, on the
    /// monitor, or on nothing, which is where it is after the operator
    /// clicks another shot's tile and the editor is showing that shot's
    /// empty layer list. A copy command attached to the list would work
    /// only while the list had the focus, and paste would have nowhere to
    /// land in exactly the case it is for (ARCHITECTURE.md, "Copying a
    /// layer between shots").
    ///
    /// - Parameter sender: The menu item (unused).
    @objc func cut(_ sender: Any?) {
        guard let model else { return }
        Task { await model.cutSelectedLayer() }
    }

    /// Edit > Copy, for the layer editor: copies the selected layer.
    ///
    /// - Parameter sender: The menu item (unused).
    @objc func copy(_ sender: Any?) {
        model?.copySelectedLayer()
    }

    /// Edit > Paste, for the layer editor: pastes the copied layer on top
    /// of the shot the editor follows.
    ///
    /// - Parameter sender: The menu item (unused).
    @objc func paste(_ sender: Any?) {
        guard let model else { return }
        Task { await model.pasteLayer() }
    }

    /// Whether the layer editor's window is the one the keys are going to.
    /// The pasteboard actions reach the delegate from any window, and a ⌘V
    /// in Settings must not change a shot behind it. The editor's window is
    /// the one whose undo manager the model registers on, which is also
    /// what makes the edit's Undo appear in the menu the operator is
    /// looking at.
    private var isLayerEditorWindowKey: Bool {
        guard let undoManager = model?.undoManager else { return false }
        return NSApp.keyWindow?.undoManager === undoManager
    }

    /// Holds every quit open just long enough to record it and to finalize a
    /// recording in flight.
    ///
    /// This is the one hook every AppKit-driven quit passes through — the Quit
    /// menu item and ⌘Q, the Dock, a script, and the login window on logout,
    /// restart, and shutdown — so it is where the app's shutdown goes on the
    /// bus no matter what caused it (``EngineModel/shutDown(reason:)``), with
    /// the cause read from the quit Apple event when there is one
    /// (``TerminationReason``). The reply is always `.terminateLater`, because
    /// bus delivery is asynchronous: replying now would let the process exit
    /// with the shutdown event still buffered in a log sink's stream, and
    /// an event that never reaches a sink was never recorded.
    ///
    /// What it cannot cover: a `SIGTERM`, a Force Quit, or a crash never
    /// reaches this method, and nothing is recorded for them.
    ///
    /// - Parameter sender: The application quitting.
    /// - Returns: `.terminateLater` while the shutdown is recorded and the
    ///   recording (if any) is closed; `.terminateNow` only if the engine
    ///   never started, when there is no bus to record on.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model else { return .terminateNow }
        let reason = TerminationReason.current
        Task {
            await model.shutDown(reason: reason)
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

extension TingraAppDelegate: NSMenuItemValidation {
    /// Enables the Edit menu's Cut, Copy, and Paste for the layer editor,
    /// asked as the menu opens and as a key equivalent is matched — so
    /// Paste reads the pasteboard at the moment it matters and nothing has
    /// to watch it. Cut and Copy need a selected layer; Paste needs a
    /// followed shot and a layer on the pasteboard; all three need the
    /// editor's window to be the key one.
    ///
    /// - Parameter menuItem: The item being validated.
    /// - Returns: Whether the item is enabled; true for any item that is
    ///   not one of the three.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(cut(_:)), #selector(copy(_:)):
            isLayerEditorWindowKey && model?.canCopyLayer == true
        case #selector(paste(_:)):
            isLayerEditorWindowKey && model?.canPasteLayer() == true
        default:
            true
        }
    }
}

/// The View-menu command that opens the multiview window.
///
/// Its own `Commands` type rather than an inline group so it can take
/// `openWindow` from the environment, and so the `tap` fires where the user
/// action is executed (EVENTS.md, "The `tap` convention") rather than in the
/// app's scene body.
struct MultiviewCommands: Commands {
    /// The engine model, for the command's `tap` event.
    let model: EngineModel

    /// Opens the multiview window.
    @Environment(\.openWindow) private var openWindow

    /// A single View-menu item, with the conventional secondary-window
    /// shortcut.
    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Button {
                model.eventBus.tap("multiview.menuItem", domain: .composition)
                openWindow(id: TingraApp.multiviewWindowID)
            } label: {
                Text("Multiview", comment: "Title of the multiview monitoring window, and its View-menu command")
            }
            .keyboardShortcut("m", modifiers: [.command, .option])
        }
    }
}

/// The View-menu command that shows or hides the **main window's** sidebar,
/// ⌃⌘S — the standard macOS item, in the standard place, with the standard key.
///
/// **Written rather than taken, after taking it was measured and rejected.**
/// SwiftUI ships `SidebarCommands()`, which is the obvious answer and was the
/// first one tried. Against this app it did two wrong things (verified
/// 2026-08-08 on a clean build): its ⌃⌘S collapsed the **settings** window's
/// source list — the one sidebar in the app that must never collapse, since it
/// is that window's only navigation — and once the settings window existed it
/// stopped reaching the main window at all, while its title stayed on "Show
/// Sidebar" with the sidebar plainly showing. A command that aims at the wrong
/// window and mislabels itself is worse than one written here, because both
/// failures are silent.
///
/// Driving ``TingraApp/sidebarVisibility`` directly fixes all of it: the item
/// can only ever mean the main window, the title is read from the same state
/// the split view draws from, and the toolbar's own toggle writes that state
/// too — so the button and the menu item cannot disagree.
///
/// The title flips, Show to Hide, for the reason ``StatusBarCommands`` records:
/// a menu item says what choosing it will *do*.
struct SidebarVisibilityCommands: Commands {
    /// The engine model, for the command's `tap` event.
    let model: EngineModel

    /// The main window's split-view column visibility.
    @Binding var visibility: NavigationSplitViewVisibility

    /// Whether the sidebar is on screen. Anything but `detailOnly` shows it —
    /// a two-column split view has more than one way to say "both columns",
    /// and only one way to say "just the detail".
    private var isShowing: Bool {
        visibility != .detailOnly
    }

    /// The one View-menu item, in the slot macOS reserves for it.
    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button {
                model.eventBus.tap(
                    "sidebar.menuItem",
                    domain: .platform,
                    params: ["visible": .bool(!isShowing)]
                )
                visibility = isShowing ? .detailOnly : .all
            } label: {
                Label {
                    if isShowing {
                        Text("Hide Sidebar", comment: "View menu item that hides the main window's sidebar")
                    } else {
                        Text("Show Sidebar", comment: "View menu item that shows the main window's sidebar")
                    }
                } icon: {
                    Image(systemName: "sidebar.leading")
                }
            }
            .keyboardShortcut("s", modifiers: [.command, .control])
        }
    }
}

/// The View-menu command that shows or hides the status bar.
///
/// **The title flips rather than carrying a checkmark** — Show Status Bar when
/// it is off, Hide Status Bar when it is on. That is the macOS convention for
/// this exact item (the Finder's and Safari's View menus both do it), and it
/// reads as an instruction the way a menu item should: the item says what
/// choosing it will do, not what is currently true. It is the one control for
/// the bar: showing or hiding part of a window is the View menu's, so Settings
/// carries no checkbox for it.
///
/// It sits in the View menu at `CommandGroupPlacement.sidebar`, directly after
/// the Show/Hide Sidebar item (``SidebarVisibilityCommands``) — the Finder's
/// arrangement — and takes **⌘/**, the Finder's and Safari's
/// assignment for the status bar and free in Tingra. The key comes from
/// ``ProductionShortcut/toggleStatusBar`` rather than being spelled here, so
/// the Shortcuts settings pane cannot print a shortcut this item does not bind.
///
/// **The dividers are not decoration.** They put the item in a section with
/// no icons, which is both the Finder's layout and the only way it lines up:
/// an AppKit menu section indents every item past an icon column as soon as
/// *one* item in it has an icon, and the neighbours on both sides have one
/// (Hide Sidebar above, Enter Full Screen below). Merging it into Multiview's
/// section instead was tried and is worse — that indents both. The section
/// opens with the Panel Layout submenu and the panels' Show/Hide items (``PanelCommands``,
/// registered just before this and carrying the section's leading divider),
/// the other parts of the main window shown or hidden here; this item
/// closes it with the trailing divider.
///
/// It drives ``StatusBarModel``, which persists the choice and redraws every
/// window that carries the bar.
struct StatusBarCommands: Commands {
    /// The engine model, for the command's `tap` event.
    let model: EngineModel

    /// Whether the status bar is shown.
    let statusBar: StatusBarModel

    /// The one View-menu item, closing the section the shot bank and mixer
    /// items open (see the type's note on placement).
    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button {
                model.eventBus.tap(
                    "statusBar.menuItem",
                    domain: .platform,
                    params: ["visible": .bool(!statusBar.isVisible)]
                )
                statusBar.isVisible.toggle()
            } label: {
                if statusBar.isVisible {
                    Text("Hide Status Bar", comment: "View menu item that hides the window status bar")
                } else {
                    Text("Show Status Bar", comment: "View menu item that shows the window status bar")
                }
            }
            .keyboardShortcut(ProductionShortcut.toggleStatusBar.shortcut)

            Divider()
        }
    }
}

/// The app-menu Quit item, replacing the one AppKit contributes so the click
/// is recorded.
///
/// `CommandGroup(replacing: .appTermination)` takes over the slot macOS
/// reserves for Quit, under ⌘Q, so nothing an operator can see moved. What it
/// adds is the `tap` (`quit.menuItem`, domain `platform`) every other control
/// in the app reports before acting (EVENTS.md, "The `tap` convention"): the
/// click is the input, and the `app.terminating` event the delegate then
/// records is the effect — the same split the shot switcher makes between its
/// button and the compositor's take. The delegate records the effect for every
/// quit, including those with no click behind them (the Dock, logout), which
/// is why the tap lives here and the event lives there.
struct QuitCommands: Commands {
    /// The engine model, for the command's `tap` event.
    let model: EngineModel

    /// The one app-menu item, keeping the system's own shortcut.
    var body: some Commands {
        CommandGroup(replacing: .appTermination) {
            Button {
                model.eventBus.tap("quit.menuItem", domain: .platform)
                NSApplication.shared.terminate(nil)
            } label: {
                Text("Quit Tingra", comment: "App menu item that quits the app")
            }
            .keyboardShortcut("q", modifiers: .command)
        }
    }
}

/// The app-menu command that opens the settings window.
///
/// `CommandGroup(replacing: .appSettings)` puts it in the slot macOS reserves
/// for Settings…, under ⌘, — the item the `Settings` scene would have
/// contributed on its own. Replacing it rather than adding one is what keeps
/// the app menu from carrying two, now that settings live in a `Window` scene
/// (see ``TingraApp/body``).
struct SettingsCommands: Commands {
    /// The engine model, for the command's `tap` event.
    let model: EngineModel

    /// Opens the settings window.
    @Environment(\.openWindow) private var openWindow

    /// The one app-menu item, keeping the system's own shortcut.
    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button {
                model.eventBus.tap("settings.menuItem", domain: .platform)
                openWindow(id: TingraApp.settingsWindowID)
            } label: {
                Text("Settings…", comment: "App menu item that opens the settings window")
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }
}
