//
//  ShotSizeSlider.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraEventBus

/// The Shots panel's **size slider**, at the header's trailing end: a small
/// picture, a slider, and a large picture, the icon-size control the Mac's
/// own file and photo browsers put over a grid of thumbnails. Dragging right
/// makes every shot tile larger together; dragging left, smaller.
///
/// It sets the tiles' **picture height in points**, from
/// ``ShotBankView/chosenHeightRange``'s smallest up to the largest tile that
/// fits the panel's width, so every position of the slider changes the tiles
/// whatever the panel's width. Until it is first moved, the tiles take their
/// size from the panel's width and the slider shows that size. The height is
/// kept per Mac (``PanelArrangement``, ``WindowLayoutPreferences``), not in
/// the project: how large the thumbnails are is one operator's habit on one
/// screen, not part of the show.
struct ShotSizeSlider: View {
    /// The engine model the slider reports its `tap` to.
    let model: EngineModel

    /// The height picked on the slider, or nil while none is.
    @Binding var chosenHeight: CGFloat?

    /// The tiles' height as drawn now, which the slider shows.
    let height: CGFloat

    /// The tallest tile the panel's width allows, the slider's right end.
    let largestHeight: CGFloat

    /// The slider's width: room for fine steps under the pointer, short
    /// enough for a panel header.
    private static let sliderWidth: CGFloat = 96

    /// The slider's range for a panel: the smallest height offered up to
    /// the largest that fits, never empty.
    ///
    /// - Parameter largestHeight: The tallest tile the panel allows.
    /// - Returns: The range.
    static func heights(upTo largestHeight: CGFloat) -> ClosedRange<Double> {
        let smallest = Double(ShotBankView.chosenHeightRange.lowerBound)
        return smallest...max(smallest, Double(largestHeight))
    }

    /// The small picture, the slider, and the large picture.
    var body: some View {
        let heights = Self.heights(upTo: largestHeight)
        HStack(spacing: 6) {
            Image(systemName: "photo")
                .imageScale(.small)
                .accessibilityHidden(true)

            Slider(value: heightBinding(within: heights), in: heights) { editing in
                guard !editing else { return }
                model.eventBus.tap(
                    "shotTileSize.slider",
                    domain: .platform,
                    params: ["height": .double(Double(chosenHeight ?? height))]
                )
            }
            .controlSize(.mini)
            .frame(width: Self.sliderWidth)
            .disabled(heights.lowerBound == heights.upperBound)
            .accessibilityLabel(Text("Shot size", comment: "Accessibility label of the Shots panel's size slider"))

            Image(systemName: "photo")
                .imageScale(.large)
                .accessibilityHidden(true)
        }
        .foregroundStyle(.secondary)
        .help(
            Text(
                "Make every shot larger or smaller",
                comment: "Tooltip on the Shots panel's size slider")
        )
    }

    /// The slider's value: the tiles' height as drawn, written back as the
    /// chosen height in whole points.
    ///
    /// - Parameter heights: The slider's range, which the shown value is
    ///   held within.
    /// - Returns: The binding.
    private func heightBinding(within heights: ClosedRange<Double>) -> Binding<Double> {
        Binding {
            min(max(Double(height), heights.lowerBound), heights.upperBound)
        } set: { value in
            chosenHeight = CGFloat(value.rounded())
        }
    }
}
