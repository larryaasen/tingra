//
//  TallyBorderCommands.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-29.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraEventBus
import TingraMonitorPlugIns

/// The View menu's **Tally Border Width** submenu: **Hairline** — one
/// device pixel on any display — then one checkmark item per width in
/// points, the way a radio group reads in a Mac menu. A point is two pixels
/// on a Retina display, so 1 pt is not the thinnest border there. The width is every
/// tally border's: the bus monitors' Tally Border overlay, the shot bank's
/// tiles, and the multiview's input tiles (``EngineModel/tallyBorderWidth``).
///
/// In the View menu because it changes only how the monitors look to the
/// operator, never the program; the Program menu keeps what turns a monitor
/// overlay on. A width the project holds that is not listed checks nothing.
/// Each item's shortcut is ⌥⌘ and its width in points, Hairline ⌥⌘0
/// (``ViewMenuShortcut``).
struct TallyBorderCommands: Commands {
    /// The engine model the items read and change the width through, and
    /// report their `tap` to.
    let model: EngineModel

    /// The widths offered, in points, within the overlay's accepted range.
    static let widths: [Double] = [1, 2, 3, 4, 6, 8]

    /// The submenu, in a section of its own after Multiview.
    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Divider()

            Menu {
                Toggle(isOn: hairlineBinding) {
                    Text(
                        "Hairline",
                        comment:
                            "View menu: the thinnest tally border, one pixel on any display, in the Tally Border Width submenu"
                    )
                }
                .keyboardShortcut(ViewMenuShortcut.tallyBorderHairline)

                Divider()

                ForEach(Self.widths, id: \.self) { width in
                    Toggle(isOn: binding(for: width)) {
                        Text(
                            "\(Int(width)) pt",
                            comment: "View menu: a tally border width in points, in the Tally Border Width submenu")
                    }
                    .keyboardShortcut(ViewMenuShortcut.tallyBorderWidth(width))
                }
            } label: {
                Text(
                    "Tally Border Width",
                    comment:
                        "View menu: the submenu of widths for every tally border, on the monitors, the shot bank, and the multiview"
                )
            }
        }
    }

    /// The Hairline item's checkmark: on while every tally border is one
    /// device pixel; setting it reports `tallyBorderWidth.menuItem` with
    /// `width` `hairline`, then turns the hairline on. Clicking it while
    /// checked does nothing, as in any radio group.
    private var hairlineBinding: Binding<Bool> {
        Binding {
            model.isTallyBorderHairline
        } set: { isOn in
            guard isOn else { return }
            model.eventBus.tap(
                "tallyBorderWidth.menuItem", domain: .composition, params: ["width": .string("hairline")])
            model.setTallyBorderHairline()
        }
    }

    /// One width's checkmark: on while every tally border is drawn at it;
    /// setting it reports `tallyBorderWidth.menuItem`, then changes the
    /// width. Clicking the checked item asks to turn it off, which a radio
    /// group ignores.
    ///
    /// - Parameter width: The item's width in points.
    /// - Returns: The binding.
    private func binding(for width: Double) -> Binding<Bool> {
        Binding {
            !model.isTallyBorderHairline && model.tallyBorderWidth == CGFloat(width)
        } set: { isOn in
            guard isOn else { return }
            model.eventBus.tap("tallyBorderWidth.menuItem", domain: .composition, params: ["width": .double(width)])
            model.setTallyBorderWidth(width)
        }
    }
}
