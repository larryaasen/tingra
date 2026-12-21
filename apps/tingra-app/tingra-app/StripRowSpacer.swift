//
//  StripRowSpacer.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-29.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI

/// Hidden stand-ins for the mixer's rows, which keep every strip the same
/// height: the name, the Effects and Input Settings buttons, the pan slider,
/// and the level readout.
///
/// The master strip lays out the rows it does not have, hidden, so each takes
/// exactly the height the matching strip row takes at any control size, and
/// its meter and mute line up with every strip's across the mixer (the
/// ``MuteLabel`` technique of laying out what is not shown). A fixed frame
/// would drift the moment a control size or a system font changed.
///
/// The name and button rows vary from strip to strip, so every strip draws
/// them **over** their stand-in (``nameRow(_:)``, ``buttonRow(_:)``) and takes
/// the stand-in's height rather than its own content's.
enum StripRowSpacer {
    /// The Effects and Input Settings button row, held open at the height of
    /// the tallest label either button shows.
    static var buttons: some View {
        // A toggle drawn as a button has a button's metrics and, never
        // shown or clicked, no action to report.
        Toggle(isOn: .constant(false)) {
            // Every symbol and the count: their heights differ, and a
            // bordered button sizes to its label.
            ZStack {
                Image(systemName: effectsSymbol)
                Image(systemName: activeEffectsSymbol)
                Image(systemName: inputSettingsSymbol)
                Text(verbatim: "0")
                    .monospacedDigit()
            }
        }
        .toggleStyle(.button)
        .frame(maxWidth: .infinity)
        .hidden()
        .accessibilityHidden(true)
    }

    /// The Effects button's symbol while the strip's chain is empty.
    static let effectsSymbol = "slider.horizontal.3"

    /// The Effects button's symbol while the strip's chain has effects.
    static let activeEffectsSymbol = "slider.horizontal.below.square.filled.and.square"

    /// The Input Settings button's symbol.
    static let inputSettingsSymbol = "gearshape"

    /// A strip's button row at the height every strip's has, whichever
    /// buttons it shows.
    ///
    /// - Parameter content: The strip's buttons.
    /// - Returns: The row.
    static func buttonRow(@ViewBuilder _ content: () -> some View) -> some View {
        buttons.overlay { content().fixedSize() }
    }

    /// A strip's name at the height every strip's has, whether it fills one
    /// line or two. Two lines of text stand in rather than
    /// `lineLimit(_:reservesSpace:)`, which reserves slightly less than two
    /// lines take, so a name that wrapped made its strip taller.
    ///
    /// - Parameter content: The strip's name or heading, up to two lines.
    /// - Returns: The row, its content at the top.
    static func nameRow(@ViewBuilder _ content: () -> some View) -> some View {
        Text(verbatim: "0\n0")
            .fontWeight(.semibold)
            .frame(maxWidth: .infinity)
            .hidden()
            .accessibilityHidden(true)
            .overlay(alignment: .top) {
                content().fixedSize(horizontal: false, vertical: true)
            }
    }

    /// The pan row, held open.
    static var pan: some View {
        HStack(spacing: 4) {
            Text(verbatim: "L")
            MixerSlider(value: .constant(0), in: -1...1, axis: .horizontal, label: "") { _ in }
            Text(verbatim: "R")
        }
        .padding(.horizontal, MixerView.stripInset)
        .hidden()
        .accessibilityHidden(true)
    }

    /// The level readout row, held open.
    static var readout: some View {
        Text(verbatim: "0.0 dB")
            .monospacedDigit()
            .hidden()
            .accessibilityHidden(true)
    }
}
