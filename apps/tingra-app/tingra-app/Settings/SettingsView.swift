//
//  SettingsView.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-08-08.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraAppPlugInKit
import TingraEventBus
import TingraPlugInKit

/// One pane of the settings window.
///
/// A closed list rather than eight hand-written tabs, so the sidebar's label
/// and the title bar's heading are drawn from **one** name per pane and cannot
/// drift apart — the rule ``SidebarSection`` follows for the main window's
/// sidebar. A pane added without an entry here does not compile.
enum SettingsPane: String, CaseIterable, Hashable, Sendable {
    /// The app's appearance.
    case general

    /// The destinations the program streams to, and the stream's status.
    case streaming

    /// Where recordings are written, in what format, and the recording's
    /// status.
    case recording

    /// Where the system permissions stand.
    case permissions

    /// The production keyboard shortcuts.
    case shortcuts

    /// What the app has saved on this Mac, and the way to remove all of it.
    case data

    /// The log file: where it is, how big it is, and sharing or clearing it.
    case logging

    /// Every plug-in, both tiers: which installed ones load at the next
    /// launch, which were refused and why, and the system's switch for the
    /// app-tier ones (PLUGINS.md, Decision 36).
    case plugIns

    /// The app's version.
    case about

    /// The pane's user-facing name, shown in the sidebar and as the window's
    /// heading.
    var name: Text {
        switch self {
        case .general: Text("General", comment: "Settings window pane: general app settings")
        case .streaming:
            Text(
                "Streaming",
                comment: "Settings window pane: the destinations the program streams to and the stream's status")
        case .recording:
            Text("Recording", comment: "Settings window pane: where recordings are written and the recording's status")
        case .permissions: Text("Permissions", comment: "Settings window pane: the system permissions' status")
        case .shortcuts: Text("Shortcuts", comment: "Settings window pane: the keyboard shortcuts listing")
        case .data: Text("Data", comment: "Settings window pane: what the app has saved on this Mac")
        case .logging: Text("Logging", comment: "Settings window pane: the log file and what to do with it")
        case .plugIns: Text("Plug-ins", comment: "Settings window pane: every plug-in and which ones load")
        case .about: Text("About", comment: "Settings window pane: the app's version")
        }
    }

    /// The SF Symbol beside that name in the sidebar.
    var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .streaming: "antenna.radiowaves.left.and.right"
        case .recording: "record.circle"
        case .permissions: "lock.shield"
        case .shortcuts: "keyboard"
        case .data: "internaldrive"
        case .logging: "doc.text.magnifyingglass"
        case .plugIns: "puzzlepiece.extension"
        case .about: "info.circle"
        }
    }
}

/// What the settings window's source list selects: one of the app's own
/// panes, a settings pane an app-tier plug-in registered, or the pane the app
/// draws for a host-tier plug-in's own settings — the list is
/// identifier-backed for plug-ins while the built-in panes keep their
/// closed enum (PLUGINS.md, "The app side" and Decision 72).
nonisolated enum SettingsSelection: Hashable, Sendable {
    /// One of the app's own panes.
    case builtIn(SettingsPane)

    /// A plug-in's settings pane, by its id.
    case plugIn(PaneID)

    /// A host-tier plug-in's own settings, by the plug-in's id.
    case hostPlugIn(PlugInID)

    /// The value the `settingsPane.tab` tap reports: the built-in pane's
    /// raw value, the plug-in pane's id, or the host-tier plug-in's id.
    var tapValue: String {
        switch self {
        case .builtIn(let pane): pane.rawValue
        case .plugIn(let id): id.rawValue
        case .hostPlugIn(let id): id.rawValue
        }
    }
}

/// The settings window, reached from the app menu with ⌘, the way macOS
/// reserves — nine panes for now: General, Streaming, Recording,
/// Permissions, Shortcuts, Data, Logging, Plug-ins, and About.
///
/// It is a `Window` scene with its own Settings… command (``TingraApp``)
/// rather than SwiftUI's `Settings` scene, for a reason that is only visible
/// with the two side by side: a `Settings` scene starts its content **below**
/// the title bar, so the source list draws as a card floating in the content
/// area, where every other sidebar on the Mac — the main window's, Xcode 26's
/// settings window, the Finder's — runs the full height of the window with
/// the close/minimize/zoom buttons sitting on it.
///
/// A `NavigationSplitView` with a source list rather than the older toolbar
/// tabs, because that is the shape macOS itself settled on: System Settings
/// and Xcode 26 both list their panes in a source list beside the pane's
/// content, and a settings window that still wore a row of toolbar icons
/// would read as an older app. The style also stays honest as panes are
/// added — a fourth and fifth pane extend a list, where they crowd a toolbar.
///
/// A split view rather than a `.sidebarAdaptable` `TabView`, which is the
/// other way to draw this: the split view is what makes the pane's own
/// toolbar reachable, and the toolbar is where both the title and the removed
/// collapse button live.
///
/// It takes the ``EngineModel`` for one reason only: the event bus, so a
/// setting the operator changes is reported as a `tap` like every other
/// control in the app (EVENTS.md, "The `tap` convention") — and, since
/// 2026-09-08, for the destinations and the recording folder the Streaming
/// and Recording panes edit, which live on the model like every other show
/// setting, and the host-tier plug-ins' own settings.
struct SettingsView: View {
    /// The engine model — here for its event bus, not for the show.
    let model: EngineModel

    /// The app's appearance, edited by the General pane.
    @Bindable var appearance: AppearanceModel

    /// How long the app has been running, shown by the About pane.
    let uptime: AppUptime

    /// Closes the settings window — what Escape does (see ``body``).
    @Environment(\.dismiss) private var dismiss

    /// The pane on screen. View-local session state: which pane an operator
    /// last had open is not worth persisting, and a settings window that
    /// opens on General every time is what every Mac app does.
    @State private var selection: SettingsSelection = .builtIn(.general)

    /// The app-tier plug-in host, whose registered settings panes follow
    /// the built-in ones in the source list (PLUGINS.md, "The app side").
    @Environment(AppPlugInHost.self) private var plugInHost: AppPlugInHost?

    /// The smallest the **detail column** may be: wide enough for a grouped
    /// form, tall enough for the Shortcuts pane's six rows without a scroll on
    /// a fresh install.
    ///
    /// It sits on the detail rather than on the split view, matching the main
    /// window — and that placement is load-bearing rather than stylistic. A
    /// frame around the whole split view stops the sidebar reaching the title
    /// bar, so the source list draws as a card floating below the
    /// close/minimize/zoom buttons instead of running the full height of the
    /// window with those buttons sitting on it.
    private static let minimumSize = CGSize(width: 700, height: 460)

    /// The Plug-in Settings section's expansion, persisted through the plug-in
    /// host. The `tap` rides the binding setter, the rule the main window's
    /// sections follow: a setter runs only when the operator works the
    /// disclosure, so restoring the persisted state records no tap nobody
    /// made (EVENTS.md, "Where a picker's tap is reported").
    ///
    /// - Parameter host: The plug-in host holding the state; without one the
    ///   section stays expanded.
    /// - Returns: The binding.
    private func plugInsExpansion(of host: AppPlugInHost?) -> Binding<Bool> {
        Binding {
            host?.isSettingsSectionExpanded ?? true
        } set: { isExpanded in
            model.eventBus.tap("settingsPlugIns.section", domain: .platform, params: ["expanded": .bool(isExpanded)])
            host?.setSettingsSectionExpanded(isExpanded)
        }
    }

    /// The panes, with the open one's name as the window's title.
    ///
    /// **The title lands on the leading edge, not centered**, which is Xcode
    /// 26's settings window and what the pane name wants — a heading sits over
    /// the content it heads. That placement comes from the window's own
    /// unified title bar beside a split view rather than from anything
    /// arranged here; all this does is give the window a title worth reading,
    /// the open pane rather than the app's name repeated.
    ///
    /// **The sidebar's collapse button is deliberately removed.** A settings
    /// window's sidebar *is* its navigation — collapsing it leaves a pane the
    /// operator cannot get out of — so the control it offers is a trap rather
    /// than a convenience. That is why System Settings and Xcode do not show
    /// one either.
    ///
    /// **Escape closes the window**, beside the ⌘W every window already has.
    /// That is the settings-window convention on macOS — System Settings and
    /// Xcode both dismiss on Escape — and it reads correctly here for the
    /// reason it does there: nothing in this window is *committed*, so there
    /// is no edit for Escape to ambiguously cancel. Every pane writes as the
    /// operator acts, which makes Escape mean "I'm done looking" rather than
    /// "undo what I just did".
    ///
    /// `onExitCommand` is the whole of it — no hidden `.cancelAction` button
    /// standing in for the key, which is the other way this is often done and
    /// would have left a phantom control in the hierarchy to carry a key
    /// equivalent. The exit command reaches the split view from wherever
    /// focus sits, including the sidebar (verified 2026-08-08 against a clean
    /// build: Escape closes the window with the handler alone).
    ///
    /// **The column visibility is a constant, and that is what makes the
    /// sidebar genuinely non-collapsible.** Removing the toolbar's toggle
    /// (below) only removes the *button*, which is not the same thing: SwiftUI's
    /// stock `SidebarCommands()` was tried when the View menu gained a Show/Hide
    /// Sidebar item, and its ⌃⌘S reached *this* window and collapsed the very
    /// source list that is this window's only navigation — stranding the
    /// operator in whichever pane was open, the exact outcome removing the
    /// button was meant to prevent. The app's own item
    /// (``SidebarVisibilityCommands``) now drives the main window's binding
    /// instead and cannot reach here at all, but the constant stays: a window
    /// whose navigation must not collapse should say so where the column is
    /// declared, not rely on no one ever aiming a command at it.
    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            List(selection: paneSelection) {
                ForEach(SettingsPane.allCases, id: \.self) { pane in
                    Label {
                        pane.name
                    } icon: {
                        Image(systemName: pane.systemImage)
                    }
                    .tag(SettingsSelection.builtIn(pane))
                }
                // Plug-in settings panes follow the built-in ones under a
                // collapsible Plug-in Settings heading (absent while no
                // plug-in has one, like the menu): an app-tier plug-in's is a
                // remote view hosted like a sidebar pane, and a host-tier
                // plug-in's is drawn by the app from the settings it
                // declares, so its symbol is the Plug-ins pane's. The heading
                // is not "Plug-ins", so the list never reads "Plug-ins" twice
                // beside the built-in Plug-ins pane (PLUGINS.md, Decision 36).
                let panes = plugInHost?.panes.settingsPanes ?? []
                let hostPlugIns = model.plugInSettings.entries
                if !panes.isEmpty || !hostPlugIns.isEmpty {
                    Section(isExpanded: plugInsExpansion(of: plugInHost)) {
                        ForEach(panes) { pane in
                            Label {
                                Text(verbatim: pane.descriptor.title)
                            } icon: {
                                Image(systemName: pane.descriptor.systemImage)
                            }
                            .tag(SettingsSelection.plugIn(pane.id))
                        }
                        ForEach(hostPlugIns) { plugIn in
                            Label {
                                Text(verbatim: plugIn.name)
                            } icon: {
                                Image(systemName: SettingsPane.plugIns.systemImage)
                            }
                            .tag(SettingsSelection.hostPlugIn(plugIn.id))
                        }
                    } header: {
                        Text(
                            "Plug-in Settings",
                            comment: "Settings source list: heading over the settings panes plug-ins registered")
                    }
                }
            }
            // The source-list style, the same one ``LeadingSidebar`` uses. It is
            // what makes the column run the **full height of the window** —
            // up behind the close/minimize/zoom buttons, the way Xcode's
            // settings sidebar does — rather than sitting in the content area
            // as an inset card below the title bar, which is what a plain
            // `List` draws here.
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
            .toolbar(removing: .sidebarToggle)
            .toolbar {
                // The window still needs a toolbar even though it shows no
                // toolbar control, and this empty item is what keeps one: a
                // window with no toolbar at all gets a plain short title bar,
                // and the split view starts *below* it, which is what leaves
                // the source list floating as a card under the
                // close/minimize/zoom buttons. With a toolbar the title bar is
                // the taller unified kind that the sidebar runs up through, so
                // the column reaches the top of the window with the buttons
                // sitting on it — the main window's look, and Xcode's.
                ToolbarItem(placement: .navigation) {
                    Color.clear.frame(width: 0, height: 0)
                }
            }
        } detail: {
            content(for: selection)
                .frame(minWidth: Self.minimumSize.width, minHeight: Self.minimumSize.height)
        }
        .onExitCommand {
            model.eventBus.tap("settingsClose.escape", domain: .platform)
            dismiss()
        }
    }

    /// The pane binding, reporting its own `tap` before the switch lands —
    /// the `Binding.reportingTap` rule, so restoring General at launch
    /// records no tap nobody made.
    private var paneSelection: Binding<SettingsSelection> {
        $selection.reportingTap(
            to: model.eventBus,
            "settingsPane.tab",
            domain: .platform,
            params: { ["pane": .string($0.tapValue)] }
        )
    }

    /// One pane's content, carrying the window chrome the pane names.
    ///
    /// The chrome modifiers live **here, on the detail column**, rather than
    /// on the split view: `navigationTitle` names the window from whichever
    /// pane is open, which is only a decision the detail can make.
    ///
    /// - Parameter pane: The pane to draw.
    /// - Returns: Its view.
    @ViewBuilder private func content(for selection: SettingsSelection) -> some View {
        switch selection {
        case .builtIn(let pane):
            paneBody(for: pane)
                .navigationTitle(pane.name)
        case .plugIn(let id):
            if let plugInHost, let pane = plugInHost.panes.settingsPanes.first(where: { $0.id == id }),
                let plugIn = plugInHost.plugIns.first(where: { $0.id == pane.plugIn })
            {
                PlugInSceneView(identity: plugIn.identity, pane: id, sceneID: pane.descriptor.sceneID, host: plugInHost)
                    .navigationTitle(Text(verbatim: pane.descriptor.title))
            }
        case .hostPlugIn(let id):
            if let entry = model.plugInSettings.entries.first(where: { $0.id == id }) {
                PlugInParametersView(entry: entry, settings: model.plugInSettings, eventBus: model.eventBus)
                    .navigationTitle(Text(verbatim: entry.name))
            }
        }
    }

    /// One pane's own view, without chrome.
    ///
    /// - Parameter pane: The pane to draw.
    /// - Returns: Its view.
    @ViewBuilder private func paneBody(for pane: SettingsPane) -> some View {
        switch pane {
        case .general:
            GeneralSettingsView(model: model, appearance: appearance)
        case .streaming: StreamingSettingsView(model: model)
        case .recording: RecordingSettingsView(model: model)
        case .permissions: PermissionsSettingsView(model: model)
        case .shortcuts: ShortcutsSettingsView()
        case .data: DataSettingsView(model: model)
        case .logging: LoggingSettingsView(model: model)
        case .plugIns: PlugInsSettingsView(model: model)
        case .about: AboutSettingsView(uptime: uptime)
        }
    }
}
