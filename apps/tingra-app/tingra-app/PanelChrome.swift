//
//  PanelChrome.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-29.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI

/// The shape every main-window **panel** is drawn in: a rounded rectangle
/// with a header row (the panel's title, then its own controls) over the
/// panel's content.
///
/// Drawing each section as a panel of its own is what lets the window read as
/// a set of rectangles rather than as controls floating in one column, and it
/// is the unit the operator will later arrange (ARCHITECTURE.md, "Main window
/// panels"). Every panel takes the full width and height it is offered, so
/// the edges of stacked and paired panels line up whatever their content's
/// size; content smaller than the panel sits at its top leading corner.
struct PanelChrome<Accessories: View, Content: View>: View {
    /// The panel's title, drawn as the header's headline.
    let title: Text

    /// The controls that ride the header after the title, such as an Add
    /// menu; empty for a panel that has none.
    @ViewBuilder let accessories: Accessories

    /// The panel's content, under the header.
    @ViewBuilder let content: Content

    /// The corner radius of a panel's rectangle.
    static var cornerRadius: CGFloat { 10 }

    /// The inset between a panel's edge and its header and content. Read by
    /// ``ContentView`` to size the monitors and the shot bank from the width
    /// left inside a panel, and by ``StatusBarView`` to line its readings up
    /// with the panel titles.
    static var contentInset: CGFloat { 12 }

    /// The gap between the header and the content.
    private static var headerSpacing: CGFloat { 8 }

    /// How faint inert content is drawn in Arrange mode: still recognizable,
    /// plainly not working.
    private static var arrangingContentOpacity: Double { 0.45 }

    /// Whether the window is in Arrange mode, where the panel is moved as a
    /// whole and its controls do nothing.
    @Environment(\.isArrangingPanels) private var isArranging

    /// Creates a panel.
    ///
    /// - Parameters:
    ///   - title: The panel's title.
    ///   - accessories: The controls after the title in the header.
    ///   - content: The panel's content.
    init(
        _ title: Text,
        @ViewBuilder accessories: () -> Accessories,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.accessories = accessories()
        self.content = content()
    }

    /// The header over the content, inset inside the rounded rectangle.
    var body: some View {
        VStack(alignment: .leading, spacing: Self.headerSpacing) {
            HStack(spacing: 6) {
                // The grip says the panel can be picked up.
                if isArranging {
                    Image(systemName: "line.3.horizontal")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                title
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                accessories
                    .disabled(isArranging)
                    .opacity(isArranging ? Self.arrangingContentOpacity : 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Inert while arranging, so a fader or a shot tile can never act
            // under a drag meant for the panel, and a drag that starts on it
            // moves the panel instead.
            content
                .disabled(isArranging)
                .allowsHitTesting(!isArranging)
                .opacity(isArranging ? Self.arrangingContentOpacity : 1)
        }
        .padding(Self.contentInset)
        // Full height too, so the shorter panel of a pair grows to its
        // neighbor's height and the row keeps level edges.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // A fill the eye reads as the panel's own ground, not the faintest
        // one: the window is mostly dark pictures and meters, and a ground
        // separates panels more than the outline alone does.
        .background(.fill.quaternary, in: .rect(cornerRadius: Self.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Self.cornerRadius)
                .strokeBorder(.separator)
        }
        .accessibilityElement(children: .contain)
    }
}

extension PanelChrome where Accessories == EmptyView {
    /// Creates a panel whose header holds only its title.
    ///
    /// - Parameters:
    ///   - title: The panel's title.
    ///   - content: The panel's content.
    init(_ title: Text, @ViewBuilder content: () -> Content) {
        self.init(title, accessories: { EmptyView() }, content: content)
    }
}

extension EnvironmentValues {
    /// Whether the main window is in Arrange mode, which every panel reads to
    /// draw its grip and make its content inert (``PanelChrome``).
    @Entry var isArrangingPanels = false
}
