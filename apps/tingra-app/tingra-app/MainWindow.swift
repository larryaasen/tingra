//
//  MainWindow.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraAppPlugInKit
import TingraEventBus
import TingraHost

/// The main production window's content, with every modifier the window
/// takes.
///
/// One named view rather than the split view and its modifiers written in
/// the `WindowGroup`: SwiftUI saves the window's frame and its sidebar's
/// width under a key spelled from the scene content's full type, every
/// modifier included, so adding or removing one modifier there changed the
/// key and the next launch opened the window at its default size, with the
/// panel rows stacked for want of width. Wrapped, the key names
/// only this type and holds whatever changes inside it.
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
struct MainWindow: View {
    /// The engine model the window shows and boots.
    let model: EngineModel

    /// How the window's panels are arranged (``PanelCommands``).
    let panels: PanelArrangement

    /// Whether the window carries a status bar (``StatusBarModel``).
    let statusBar: StatusBarModel

    /// The app-tier plug-in host, started once the engine is up.
    let plugInHost: AppPlugInHost

    /// The app delegate, handed the model and asked for the documents the
    /// Finder opened before the window existed.
    let appDelegate: TingraAppDelegate

    /// Whether the sidebar is showing (``SidebarVisibilityCommands``).
    @Binding var sidebarVisibility: NavigationSplitViewVisibility

    /// Whether the trailing inspector column is shown (``InspectorCommands``).
    @Binding var isInspectorPresented: Bool

    /// Whether the Program menu's Custom Size… sheet is shown
    /// (``ProgramCommands``).
    @Binding var isCustomSizePresented: Bool

    /// The split view, its status bar, the launch cover, and the window's
    /// title, document, and boot task.
    var body: some View {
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
        // Until the show is up, the window says the project is opening
        // rather than showing empty lists that read as an empty show.
        .overlay {
            if model.isStarting {
                LaunchProgressView(projectName: model.projectName)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: model.isStarting)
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
