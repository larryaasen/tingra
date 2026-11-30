//
//  StripRowSpacer.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-29.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI

/// Hidden stand-ins for the rows a channel strip has and the master strip
/// does not: the Effects buttons, the pan slider, and the level readout.
///
/// The master strip lays them out, hidden, so each of its rows takes exactly
/// the height the matching strip row takes at any control size, and its
/// meter and mute line up with every strip's across the mixer (the
/// ``MuteLabel`` technique of laying out what is not shown). A fixed frame
/// would drift the moment a control size or a system font changed.
enum StripRowSpacer {
    /// The Effects button row, held open.
    static var buttons: some View {
        // A toggle drawn as a button has a button's metrics and, never
        // shown or clicked, no action to report.
        Toggle(isOn: .constant(false)) {
            Image(systemName: "slider.horizontal.3")
        }
        .toggleStyle(.button)
        .hidden()
        .accessibilityHidden(true)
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
