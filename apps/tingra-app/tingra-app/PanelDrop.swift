//
//  PanelDrop.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-30.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI

/// Where the window draws one row of panels: the panels the row shows,
/// leading first, and each one's frame in the column's coordinate space.
struct PanelRowGeometry: Equatable, Sendable {
    /// The panels the row shows, leading first.
    let panels: [MainWindowPanel]

    /// Each panel's frame, in the order of ``panels``.
    let frames: [CGRect]

    /// The row's frame: the union of its panels' frames.
    var frame: CGRect {
        frames.reduce(CGRect.null) { $0.union($1) }
    }
}

/// What dropping a dragged panel at the pointer would do: the move, and the
/// line the window draws to show where it lands.
///
/// Decided by plain geometry over the rows' frames, so the rule is tested
/// without a view (ARCHITECTURE.md, "Main window panels"): over the top or
/// bottom quarter of a row, a row of its own above or below it, shown as a
/// horizontal line in the gap; over the middle, beside the panel under the
/// pointer, on the side of it the pointer is on, shown as a vertical line in
/// the gap there. A drop the layout would refuse, or a pair too wide for the
/// column (``PanelLayout/allows(_:to:fittingColumnWidth:spacing:)``), is no
/// drop, so the window never shows a line it cannot honor. In a pair that
/// stacks in a narrow window, the panel under the pointer is the nearer of
/// the two, one above the other.
struct PanelDrop: Equatable, Sendable {
    /// The thickness of the line showing where a panel lands.
    static let indicatorThickness: CGFloat = 3

    /// The share of a row's height, at its top and at its bottom, that drops
    /// into a row of its own rather than beside a panel.
    static let rowEdgeShare: CGFloat = 0.25

    /// The move a drop here makes.
    let target: PanelDropTarget

    /// The line showing where the panel lands, in the column's coordinate
    /// space.
    let indicator: CGRect

    /// The drop for a pointer location, if any.
    ///
    /// - Parameters:
    ///   - point: The pointer, in the column's coordinate space.
    ///   - panel: The panel being dragged.
    ///   - rows: The rows the window draws, top to bottom.
    ///   - layout: The layout the move applies to.
    ///   - spacing: The gap between rows and between a pair's panels.
    /// - Returns: The drop, or `nil` when there is nothing to do here.
    static func at(
        _ point: CGPoint,
        dragging panel: MainWindowPanel,
        rows: [PanelRowGeometry],
        layout: PanelLayout,
        spacing: CGFloat
    ) -> PanelDrop? {
        let drawn = rows.filter { !$0.panels.isEmpty && $0.panels.count == $0.frames.count }
        guard let last = drawn.last else { return nil }
        let column = drawn.reduce(CGRect.null) { $0.union($1.frame) }
        // The row the pointer is over, the gap below a row counting as its
        // own, and anything below the last row as the last row.
        let row = drawn.first { point.y < $0.frame.maxY + spacing / 2 } ?? last
        let frame = row.frame
        let edge = frame.height * rowEdgeShare
        let half = spacing / 2
        let thickness = indicatorThickness

        let target: PanelDropTarget
        let indicator: CGRect
        if point.y < frame.minY + edge || point.y > frame.maxY - edge {
            let isAbove = point.y < frame.minY + edge
            guard let index = layout.rowIndex(of: row.panels[0]) else { return nil }
            target = .newRow(at: isAbove ? index : index + 1)
            let y = isAbove ? frame.minY - half : frame.maxY + half
            indicator = CGRect(x: column.minX, y: y - thickness / 2, width: column.width, height: thickness)
        } else {
            let place = Self.nearest(row.frames, to: point)
            let neighbor = row.panels[place]
            let neighborFrame = row.frames[place]
            guard neighbor != panel else { return nil }
            let side: HorizontalEdge = point.x < neighborFrame.midX ? .leading : .trailing
            target = .beside(neighbor, edge: side)
            let x = side == .leading ? neighborFrame.minX - half : neighborFrame.maxX + half
            indicator = CGRect(
                x: x - thickness / 2, y: neighborFrame.minY, width: thickness, height: neighborFrame.height)
        }
        guard layout.allows(panel, to: target, fittingColumnWidth: column.width, spacing: spacing) else {
            return nil
        }
        return PanelDrop(target: target, indicator: indicator)
    }

    /// The frame nearest a point, a frame holding it counting as nearest:
    /// side by side the pointer's column picks, stacked its row does.
    ///
    /// - Parameters:
    ///   - frames: The frames, at least one.
    ///   - point: The pointer.
    /// - Returns: The nearest frame's index.
    private static func nearest(_ frames: [CGRect], to point: CGPoint) -> Int {
        func distance(_ frame: CGRect) -> CGFloat {
            let dx = max(frame.minX - point.x, 0, point.x - frame.maxX)
            let dy = max(frame.minY - point.y, 0, point.y - frame.maxY)
            return dx * dx + dy * dy
        }
        return frames.indices.min { distance(frames[$0]) < distance(frames[$1]) } ?? 0
    }
}
