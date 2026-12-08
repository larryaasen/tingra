//
//  PanelDrop.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-30.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI

/// Where the window draws one row of panels: the stacks the row shows,
/// leading first, each one's panels top first, and each panel's frame in the
/// column's coordinate space.
struct PanelRowGeometry: Equatable, Sendable {
    /// The stacks the row shows, leading first, each one's panels top first.
    let stacks: [[MainWindowPanel]]

    /// Each panel's frame, in the order of ``panels``.
    let frames: [CGRect]

    /// Whether the row is drawn stacked whole, one panel above the next,
    /// because the column cannot hold its stacks side by side
    /// (``PanelRowFit/isStacked``).
    let isStacked: Bool

    /// Creates a row's geometry.
    ///
    /// - Parameters:
    ///   - stacks: The stacks the row shows, leading first.
    ///   - frames: Each panel's frame, leading stack first and each stack
    ///     top first.
    ///   - isStacked: Whether the row is drawn stacked whole.
    init(stacks: [[MainWindowPanel]], frames: [CGRect], isStacked: Bool = false) {
        self.stacks = stacks
        self.frames = frames
        self.isStacked = isStacked
    }

    /// Creates the geometry of a row whose panels are each a stack of their
    /// own.
    ///
    /// - Parameters:
    ///   - panels: The panels the row shows, leading first.
    ///   - frames: Each panel's frame, in the same order.
    ///   - isStacked: Whether the row is drawn stacked whole.
    init(panels: [MainWindowPanel], frames: [CGRect], isStacked: Bool = false) {
        self.init(stacks: panels.map { [$0] }, frames: frames, isStacked: isStacked)
    }

    /// The panels the row shows, leading stack first and each stack top
    /// first.
    var panels: [MainWindowPanel] {
        stacks.flatMap { $0 }
    }

    /// The row's frame: the union of its panels' frames.
    var frame: CGRect {
        frames.reduce(CGRect.null) { $0.union($1) }
    }

    /// Whether the row's stacks are drawn side by side, which is when a
    /// drop can stack a panel in one of them.
    var isSideBySide: Bool {
        stacks.count > 1 && !isStacked
    }

    /// The frame of the stack holding a panel: the union of its panels'
    /// frames.
    ///
    /// - Parameter panel: The panel.
    /// - Returns: The stack's frame, or `.null` when the row does not draw
    ///   the panel.
    func stackFrame(holding panel: MainWindowPanel) -> CGRect {
        guard let stack = stacks.first(where: { $0.contains(panel) }) else { return .null }
        return zip(panels, frames).filter { stack.contains($0.0) }.reduce(CGRect.null) { $0.union($1.1) }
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
/// the gap there. In a row whose stacks sit side by side, the edges belong
/// to the panel under the pointer instead: its top or bottom quarter stacks
/// the dragged panel above or below it, shown as a line across that panel,
/// except the outer half of that quarter at the row's own top or bottom
/// edge, which still drops into a row of its own; and beside means beside
/// that panel's whole stack. A drop the layout would refuse, or a row too
/// wide for the column (``PanelLayout/allows(_:to:fittingColumnWidth:spacing:)``),
/// is no drop, so the window never shows a line it cannot honor. In a row
/// that stacks whole in a narrow window, the panel under the pointer is the
/// nearest one, one above the other.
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
        let half = spacing / 2
        let thickness = indicatorThickness

        /// A row of its own above or below the pointer's row, with its line
        /// across the column in the gap.
        func newRow(isAbove: Bool) -> PanelDrop? {
            guard let index = layout.rowIndex(of: row.panels[0]) else { return nil }
            let y = isAbove ? frame.minY - half : frame.maxY + half
            return PanelDrop(
                target: .newRow(at: isAbove ? index : index + 1),
                indicator: CGRect(x: column.minX, y: y - thickness / 2, width: column.width, height: thickness))
        }

        /// Beside a panel, on the pointer's side of the area given, with its
        /// line down that area's side in the gap.
        func beside(_ neighbor: MainWindowPanel, area: CGRect) -> PanelDrop? {
            guard neighbor != panel else { return nil }
            let side: HorizontalEdge = point.x < area.midX ? .leading : .trailing
            let x = side == .leading ? area.minX - half : area.maxX + half
            return PanelDrop(
                target: .beside(neighbor, edge: side),
                indicator: CGRect(x: x - thickness / 2, y: area.minY, width: thickness, height: area.height))
        }

        let place = Self.nearest(row.frames, to: point)
        let neighbor = row.panels[place]
        let neighborFrame = row.frames[place]
        let drop: PanelDrop?
        if row.isSideBySide {
            let edge = neighborFrame.height * rowEdgeShare
            let stack = row.stacks.first { $0.contains(neighbor) } ?? [neighbor]
            let isTop = point.y < neighborFrame.minY + edge
            let isBottom = point.y > neighborFrame.maxY - edge
            if isTop, stack.first == neighbor, point.y < neighborFrame.minY + edge / 2 {
                drop = newRow(isAbove: true)
            } else if isBottom, stack.last == neighbor, point.y > neighborFrame.maxY - edge / 2 {
                drop = newRow(isAbove: false)
            } else if isTop || isBottom {
                guard neighbor != panel else { return nil }
                let y = isTop ? neighborFrame.minY - half : neighborFrame.maxY + half
                drop = PanelDrop(
                    target: .stacked(neighbor, edge: isTop ? .top : .bottom),
                    indicator: CGRect(
                        x: neighborFrame.minX, y: y - thickness / 2, width: neighborFrame.width, height: thickness))
            } else {
                drop = beside(neighbor, area: row.stackFrame(holding: neighbor))
            }
        } else {
            let edge = frame.height * rowEdgeShare
            if point.y < frame.minY + edge || point.y > frame.maxY - edge {
                drop = newRow(isAbove: point.y < frame.minY + edge)
            } else {
                drop = beside(neighbor, area: neighborFrame)
            }
        }
        guard let drop, layout.allows(panel, to: drop.target, fittingColumnWidth: column.width, spacing: spacing)
        else { return nil }
        return drop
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
