//
//  MeterScale.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-29.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI

/// The decibel scale standing beside a meter: a figure every 12 dB from
/// full scale down to the meter's floor, each level with the point on the
/// meter it names.
///
/// It reads the meter's own scale (``MeterBallistics/fraction(forDecibels:)``),
/// so the figures can never drift from where the bar actually draws, and it
/// stands as tall as every meter and fader on the panel
/// (``MasterMeter/length``). Display only, hidden from accessibility: the
/// meter beside it already carries the label.
struct MeterScale: View {
    /// The marked levels, in dBFS, top to bottom.
    nonisolated static let marks: [Double] = stride(from: 0, through: MeterBallistics.floorDecibels, by: -12).map { $0 }

    /// The scale's height in points.
    nonisolated static let length = MasterMeter.length

    /// A mark's vertical position on the scale, `0` at the top: the meter's
    /// fill fraction for that level, measured down from full scale.
    ///
    /// - Parameter decibels: The marked level in dBFS.
    /// - Returns: The mark's distance from the top, in points.
    nonisolated static func offset(forDecibels decibels: Double) -> CGFloat {
        length * (1 - MeterBallistics.fraction(forDecibels: decibels))
    }

    /// The room the scale keeps above its top mark and below its bottom one:
    /// half a figure's line, the part of 0 and of the floor's figure that
    /// overhangs the meter's ends. Padding rather than overhang, so the row
    /// above and the level readout below never touch a figure.
    nonisolated static let overhang: CGFloat = 6

    /// The figures, each centered on its mark, inside the scale's overhang
    /// room. The scale stands centered beside its meter, so the room is
    /// shared equally above and below and the marks stay level with it.
    var body: some View {
        ZStack(alignment: .topTrailing) {
            ForEach(Self.marks, id: \.self) { decibels in
                Text(Int(decibels).formatted())
                    .font(.system(size: 9).monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .fixedSize()
                    // A zero-height frame centers the figure on a line
                    // without giving it height, so the stack keeps the
                    // scale's length exactly and the offset lands the
                    // figure's middle on its mark.
                    .frame(height: 0, alignment: .trailing)
                    .offset(y: Self.offset(forDecibels: decibels))
            }
        }
        .frame(height: Self.length, alignment: .top)
        .padding(.vertical, Self.overhang)
        .accessibilityHidden(true)
    }
}
