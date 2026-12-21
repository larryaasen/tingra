//
//  ShortcutsSettingsView.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-08-08.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI

/// The Shortcuts settings pane: every keyboard shortcut the app binds, and
/// what each one does.
///
/// **Read-only, deliberately.** The pane lists the bindings rather than
/// letting the operator rebind them, because the assignments are the ones the
/// professional switchers already share (see ``ProductionShortcut``) and
/// there is nothing yet to reconcile a custom set against — a rebinding UI
/// that has to persist, validate for conflicts, and reset to defaults is its
/// own feature, and shipping the listing first is what makes the shortcuts
/// discoverable at all.
///
/// It reads its rows from ``ShortcutListingSection``, which reads them from
/// the same values the controls and menu items bind, so a shortcut printed
/// here and a shortcut that works cannot disagree.
struct ShortcutsSettingsView: View {
    /// The app-tier plug-in host, whose commands with a shortcut get a
    /// section of their own after the built-in ones.
    @Environment(AppPlugInHost.self) private var plugInHost: AppPlugInHost?

    /// **One section per menu**, headed by the menu's name, with the
    /// production controls first. The production keys are the ones an
    /// operator looks up mid-show, so they lead; the rest follow the menu
    /// bar left to right, so a key is found under the menu it is in.
    var body: some View {
        Form {
            ForEach(sections) { section in
                Section {
                    ForEach(section.rows) { row in
                        ShortcutRow(listing: row)
                    }
                } header: {
                    section.title
                }
            }
        }
        .formStyle(.grouped)
    }

    /// The built-in sections, then the plug-ins' when any command declares
    /// a shortcut.
    private var sections: [ShortcutListingSection] {
        var sections = ShortcutListingSection.builtIn
        if let plugIns = ShortcutListingSection.plugIns(plugInHost?.commands.commands ?? []) {
            sections.append(plugIns)
        }
        return sections
    }
}

/// One row of the Shortcuts pane: the action's name, and what it does when
/// there is more to say, with its key combination on the trailing edge.
struct ShortcutRow: View {
    /// The row to draw.
    let listing: ShortcutListing

    /// The row.
    var body: some View {
        LabeledContent {
            Text(verbatim: listing.symbol)
                .foregroundStyle(.secondary)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                listing.name
                if let detail = listing.detail {
                    detail
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
