//
//  FlowLayout.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-06.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI

/// A layout that places its subviews left to right at their ideal sizes and
/// wraps onto a new row when the next one would pass the proposed width, the
/// way text wraps. The shot bank lays its tiles out with it, so a panel too
/// narrow for every tile grows rows rather than clipping the last tile
/// (ARCHITECTURE.md, "The shot bank").
///
/// The layout's height is its rows', so in the main window's scrolling column,
/// which proposes no height, the panel grows to hold every row.
struct FlowLayout: Layout {
    /// The gap between neighbors in a row.
    var spacing: CGFloat

    /// The gap between one row and the next.
    var lineSpacing: CGFloat

    /// How far past the width a subview may reach and still stay on its row.
    /// Tiles sized to fit a width exactly can overshoot it by a rounding
    /// error, which must not push the last of them onto a row of its own.
    static let widthTolerance: CGFloat = 0.5

    /// Where each subview goes and how much room they take together.
    struct Arrangement: Equatable {
        /// Each subview's frame, in order, relative to the layout's origin.
        var frames: [CGRect]

        /// The size the frames span: the widest row by the rows' total
        /// height.
        var size: CGSize
    }

    /// Arranges subviews of the given sizes into rows no wider than `width`.
    /// A subview wider than the width on its own still gets a row to itself
    /// rather than an empty row before it.
    ///
    /// - Parameters:
    ///   - sizes: The subviews' sizes, in order.
    ///   - width: The width to wrap at, or nil (or infinity) for one row.
    ///   - spacing: The gap between neighbors in a row.
    ///   - lineSpacing: The gap between rows.
    /// - Returns: Each subview's frame and the size they span.
    static func arrange(
        _ sizes: [CGSize], within width: CGFloat?, spacing: CGFloat, lineSpacing: CGFloat
    ) -> Arrangement {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for size in sizes {
            if let width, x > 0, x + size.width > width + widthTolerance {
                y += rowHeight + lineSpacing
                x = 0
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            widest = max(widest, x + size.width)
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        return Arrangement(frames: frames, size: CGSize(width: widest, height: sizes.isEmpty ? 0 : y + rowHeight))
    }

    /// The size the rows take at the proposed width.
    ///
    /// - Parameters:
    ///   - proposal: The proposed size; its width is where the rows wrap.
    ///   - subviews: The subviews to arrange.
    ///   - cache: Unused.
    /// - Returns: The widest row by the rows' total height.
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrangement(of: subviews, within: proposal.width).size
    }

    /// Places each subview at its frame in the rows that fit the bounds'
    /// width.
    ///
    /// - Parameters:
    ///   - bounds: The region to place the subviews in.
    ///   - proposal: The proposal the bounds answer.
    ///   - subviews: The subviews to place.
    ///   - cache: Unused.
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrangement(of: subviews, within: bounds.width).frames
        for (subview, frame) in zip(subviews, frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    /// The subviews arranged at their ideal sizes, wrapping at a width.
    ///
    /// - Parameters:
    ///   - subviews: The subviews to arrange.
    ///   - width: The width to wrap at, or nil for one row.
    /// - Returns: The arrangement.
    private func arrangement(of subviews: Subviews, within width: CGFloat?) -> Arrangement {
        Self.arrange(
            subviews.map { $0.sizeThatFits(.unspecified) }, within: width, spacing: spacing, lineSpacing: lineSpacing)
    }
}
