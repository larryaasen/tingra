//
//  PanelArrangeBar.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-30.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraEventBus

/// The bar across the top of the main window's column in **Arrange mode**:
/// what to do, Reset to Standard, and Done, which Escape presses too.
///
/// Arrange mode makes every panel's controls inert, so the way out has to be
/// on screen rather than only in the View menu.
struct PanelArrangeBar: View {
    /// The engine model, for the buttons' `tap` events.
    let model: EngineModel

    /// The layout and Arrange mode.
    let panels: PanelArrangement

    /// The instructions, then the two buttons at the trailing edge.
    var body: some View {
        HStack(spacing: 12) {
            Text(
                "Drag a panel to move it, or select one and use the arrow keys.",
                comment: "Instructions in the bar shown while arranging the main window's panels"
            )
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.tail)

            Spacer(minLength: 0)

            Button {
                model.eventBus.tap("panelLayoutReset.button", domain: .platform)
                withAnimation(.snappy) {
                    panels.apply(.standard)
                }
            } label: {
                Text(
                    "Reset to Standard",
                    comment: "Panel Layout submenu item that restores the Standard layout and shows every panel")
            }

            Button {
                model.eventBus.tap("arrangeDone.button", domain: .platform)
                panels.endArranging()
            } label: {
                Text("Done", comment: "Button ending Arrange mode for the main window's panels")
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, ContentView.columnPadding)
        .padding(.vertical, 8)
        .background(.bar)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }
}
