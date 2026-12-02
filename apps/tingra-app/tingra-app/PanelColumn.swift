//
//  PanelColumn.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-30.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraEventBus

/// The main window's column of panels, in the rows the layout gives
/// (``PanelLayout/visibleRows``), and **Arrange mode** over it.
///
/// In Arrange mode every panel's content is inert (``PanelChrome``) and the
/// panel itself moves: dragged anywhere on it, with a line showing where it
/// will land (``PanelDrop``); with the arrow keys once it is selected; or with
/// its accessibility actions (``PanelStep``). Each completed move reports one
/// `tap` naming the panel and the target, not one per pointer movement
/// (ARCHITECTURE.md, "Main window panels").
struct PanelColumn<Panel: View>: View {
    /// The engine model, for the moves' `tap` events.
    let model: EngineModel

    /// The layout and Arrange mode.
    let panels: PanelArrangement

    /// The width of the column.
    let columnWidth: CGFloat

    /// The gap between rows and between a pair's panels.
    let spacing: CGFloat

    /// Draws one panel for the width its row gives it.
    @ViewBuilder let panel: (MainWindowPanel, CGFloat) -> Panel

    /// Each drawn panel's frame in the column's coordinate space, which the
    /// drop targeting reads.
    @State private var frames: [MainWindowPanel: CGRect] = [:]

    /// The panel being dragged, if any.
    @State private var draggedPanel: MainWindowPanel?

    /// How far the dragged panel has been pulled from its place.
    @State private var dragTranslation: CGSize = .zero

    /// What releasing the drag here would do, drawn as a line.
    @State private var drop: PanelDrop?

    /// The panel the arrow keys move.
    @FocusState private var focusedPanel: MainWindowPanel?

    /// The divider being dragged, if any.
    @State private var draggedDivider: PanelDividerID?

    /// Where the dragged divider sat when the drag began, in points from the
    /// row's leading edge, which the drag's translation is added to.
    @State private var dividerDragStart: CGFloat = 0

    /// The name of the column's coordinate space, which the panel frames and
    /// the drag share.
    private let coordinateSpace = "panelColumn"

    /// The rows, then the drop line over them.
    var body: some View {
        VStack(spacing: spacing) {
            ForEach(panels.layout.visibleRows, id: \.panels) { row in
                panelRow(row)
                    .zIndex(draggedPanel.map(row.panels.contains) == true ? 1 : 0)
            }
        }
        .coordinateSpace(.named(coordinateSpace))
        .overlay(alignment: .topLeading) {
            dropIndicator
        }
        .environment(\.isArrangingPanels, panels.isArranging)
        .onChange(of: panels.isArranging) { _, isArranging in
            draggedPanel = nil
            dragTranslation = .zero
            drop = nil
            focusedPanel = isArranging ? panels.layout.visibleRows.first?.panels.first : nil
        }
    }

    /// The rows as the drop targeting sees them.
    private var rowGeometry: [PanelRowGeometry] {
        panels.layout.visibleRows.map { row in
            PanelRowGeometry(panels: row.panels, frames: row.panels.compactMap { frames[$0] })
        }
    }

    /// One row: a single panel across the column, two or three side by side
    /// at the row's dividers with a split handle between each pair of
    /// neighbors, or the row stacked one panel above the next when the column
    /// cannot hold them (``PanelRow/fit(inColumnWidth:spacing:)``). Panels
    /// side by side take the tallest one's height, so the row reads as one
    /// band with level edges.
    ///
    /// - Parameter row: The row, hidden panels already left out.
    /// - Returns: The row.
    @ViewBuilder
    private func panelRow(_ row: PanelRow) -> some View {
        let fit = row.fit(inColumnWidth: columnWidth, spacing: spacing)
        if fit.isStacked || row.panels.count < 2 {
            VStack(spacing: spacing) {
                ForEach(Array(zip(row.panels, fit.widths)), id: \.0) { panel, width in
                    arrangeable(self.panel(panel, width), panel: panel)
                        .frame(width: width)
                }
            }
        } else {
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(row.panels.enumerated()), id: \.element) { place, panel in
                    if place > 0 {
                        splitHandle(row, divider: place - 1, widths: fit.widths)
                    }
                    arrangeable(self.panel(panel, fit.widths[place]), panel: panel)
                        .frame(width: fit.widths[place])
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The handle in the gap before a panel of a shared row, shown in
    /// Arrange mode: drag it to move that divider, double-click it to split
    /// the row evenly. The divider is held to ``PanelRow/dividerRange(at:availableWidth:)``,
    /// so the handle never moves past where the panels can follow it. A row
    /// missing a hidden panel draws its panels evenly and offers no handle,
    /// since its stored dividers are the full row's.
    ///
    /// - Parameters:
    ///   - row: The row as drawn.
    ///   - divider: Which divider, leading first.
    ///   - widths: The panels' drawn widths.
    /// - Returns: The handle, an empty gap outside Arrange mode.
    private func splitHandle(_ row: PanelRow, divider: Int, widths: [CGFloat]) -> some View {
        let available = columnWidth - spacing * CGFloat(row.panels.count - 1)
        let position = widths[0...divider].reduce(0, +)
        let rowIndex = panels.layout.rowIndex(of: row.panels[0])
        let isAdjustable = panels.isArranging && rowIndex.map { panels.layout.rows[$0].panels == row.panels } == true
        let handle = PanelDividerID(panels: row.panels, divider: divider)
        let mask: GestureMask = isAdjustable ? .all : .subviews
        let panelNames = row.panels.map(\.rawValue).joined(separator: ",")
        return ZStack {
            if isAdjustable {
                Capsule()
                    .fill(draggedDivider == handle ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 3, height: 44)
            }
        }
        .frame(width: spacing)
        .frame(maxHeight: .infinity)
        .contentShape(.rect)
        .pointerStyle(isAdjustable ? .columnResize : .default)
        .help(
            isAdjustable
                ? Text(
                    "Drag to resize; double-click for an even split",
                    comment: "Tooltip on the split between two main window panels in Arrange mode")
                : Text(verbatim: "")
        )
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .named(coordinateSpace))
                .onChanged { value in
                    guard let rowIndex else { return }
                    if draggedDivider == nil {
                        draggedDivider = handle
                        dividerDragStart = position
                    }
                    let range = row.dividerRange(at: divider, availableWidth: available)
                    let share = Double((dividerDragStart + value.translation.width) / available)
                    panels.dragDivider(divider, to: share.clamped(to: range), inRow: rowIndex)
                }
                .onEnded { _ in
                    draggedDivider = nil
                    let stored = panels.layout.rows.first { $0.panels == row.panels }?.dividers
                    model.eventBus.tap(
                        "panelSplit.drag",
                        domain: .platform,
                        params: [
                            "panels": .string(panelNames), "divider": .int(divider),
                            "position": .double(stored?[divider] ?? 0),
                        ]
                    )
                    panels.endSplitDrag()
                },
            including: mask
        )
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                guard let rowIndex else { return }
                model.eventBus.tap("panelSplit.doubleClick", domain: .platform, params: ["panels": .string(panelNames)])
                withAnimation(.snappy) {
                    panels.evenOut(row: rowIndex)
                }
            },
            including: mask
        )
        .accessibilityElement()
        .accessibilityHidden(!isAdjustable)
        .accessibilityLabel(
            Text("Panel Split", comment: "Accessibility label of the split between two main window panels")
        )
        .accessibilityValue(Text(Double(position / available).formatted(.percent.precision(.fractionLength(0)))))
        .accessibilityAdjustableAction { direction in
            guard let rowIndex else { return }
            let step = direction == .increment ? Self.accessibilityStep : -Self.accessibilityStep
            let range = row.dividerRange(at: divider, availableWidth: available)
            let share = (Double(position / available) + step).clamped(to: range)
            model.eventBus.tap(
                "panelSplit.accessibilityAdjust",
                domain: .platform,
                params: ["panels": .string(panelNames), "divider": .int(divider), "position": .double(share)]
            )
            withAnimation(.snappy) {
                panels.setDivider(divider, to: share, inRow: rowIndex)
            }
        }
    }

    /// How far one accessibility adjustment moves a split.
    private static var accessibilityStep: Double { 0.05 }

    /// A panel with Arrange mode's handling: the drag, the selection outline,
    /// the arrow keys, and the accessibility actions, all idle outside the
    /// mode.
    ///
    /// - Parameters:
    ///   - content: The panel.
    ///   - panel: Which panel it is.
    /// - Returns: The panel, arrangeable.
    private func arrangeable(_ content: Panel, panel: MainWindowPanel) -> some View {
        let isDragged = draggedPanel == panel
        let mask: GestureMask = panels.isArranging ? .all : .subviews
        return
            content
            .overlay {
                if panels.isArranging, focusedPanel == panel {
                    RoundedRectangle(cornerRadius: PanelChrome<EmptyView, EmptyView>.cornerRadius)
                        .strokeBorder(.tint, lineWidth: 2)
                }
            }
            .shadow(color: .black.opacity(isDragged ? 0.3 : 0), radius: 12, y: 4)
            .offset(isDragged ? dragTranslation : .zero)
            .zIndex(isDragged ? 1 : 0)
            // Measured outside the offset, so a dragged panel's frame stays
            // the place it left.
            .onGeometryChange(for: CGRect.self) { [coordinateSpace] proxy in
                proxy.frame(in: .named(coordinateSpace))
            } action: { frame in
                frames[panel] = frame
            }
            .gesture(dragGesture(for: panel), including: mask)
            .simultaneousGesture(TapGesture().onEnded { focusedPanel = panel }, including: mask)
            .focusable(panels.isArranging)
            .focused($focusedPanel, equals: panel)
            .focusEffectDisabled()
            .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow]) { press in
                guard panels.isArranging, let step = Self.step(for: press.key) else { return .ignored }
                move(panel, step, reporting: "panelMove.key")
                return .handled
            }
            .accessibilityActions {
                if panels.isArranging {
                    ForEach(
                        PanelStep.allCases.filter {
                            panels.layout.target(
                                for: $0, moving: panel, fittingColumnWidth: columnWidth, spacing: spacing) != nil
                        }, id: \.self
                    ) {
                        step in
                        Button {
                            move(panel, step, reporting: "panelMove.accessibilityAction")
                        } label: {
                            Self.title(for: step)
                        }
                    }
                }
            }
    }

    /// The line showing where a dragged panel lands.
    @ViewBuilder private var dropIndicator: some View {
        if let drop {
            RoundedRectangle(cornerRadius: PanelDrop.indicatorThickness / 2)
                .fill(.tint)
                .frame(width: drop.indicator.width, height: drop.indicator.height)
                .offset(x: drop.indicator.minX, y: drop.indicator.minY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// The drag that moves a panel: it follows the pointer, the drop line
    /// tracks the target, and releasing makes the move.
    ///
    /// - Parameter panel: The panel dragged.
    /// - Returns: The gesture.
    private func dragGesture(for panel: MainWindowPanel) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(coordinateSpace))
            .onChanged { value in
                draggedPanel = panel
                focusedPanel = panel
                dragTranslation = value.translation
                drop = PanelDrop.at(
                    value.location, dragging: panel, rows: rowGeometry, layout: panels.layout, spacing: spacing)
            }
            .onEnded { _ in
                let landed = drop
                withAnimation(.snappy) {
                    draggedPanel = nil
                    dragTranslation = .zero
                    drop = nil
                    if let landed {
                        model.eventBus.tap(
                            "panelMove.drag",
                            domain: .platform,
                            params: ["panel": .string(panel.rawValue), "target": .string(landed.target.eventValue)]
                        )
                        panels.move(panel, to: landed.target)
                    }
                }
                focusedPanel = panel
            }
    }

    /// Moves a panel one step, when the step has somewhere to go.
    ///
    /// - Parameters:
    ///   - panel: The panel.
    ///   - step: The step.
    ///   - name: The `tap` event's name, saying which control made it.
    private func move(_ panel: MainWindowPanel, _ step: PanelStep, reporting name: String) {
        guard
            let target = panels.layout.target(
                for: step, moving: panel, fittingColumnWidth: columnWidth, spacing: spacing)
        else { return }
        model.eventBus.tap(
            name,
            domain: .platform,
            params: [
                "panel": .string(panel.rawValue), "step": .string(step.rawValue),
                "target": .string(target.eventValue),
            ]
        )
        withAnimation(.snappy) {
            _ = panels.move(panel, to: target)
        }
        focusedPanel = panel
    }

    /// The step an arrow key makes.
    ///
    /// - Parameter key: The key pressed.
    /// - Returns: The step, or `nil` for a key that is not an arrow.
    private static func step(for key: KeyEquivalent) -> PanelStep? {
        switch key {
        case .upArrow: .up
        case .downArrow: .down
        case .leftArrow: .left
        case .rightArrow: .right
        default: nil
        }
    }

    /// The localized name of a step's accessibility action.
    ///
    /// - Parameter step: The step.
    /// - Returns: The action's name.
    private static func title(for step: PanelStep) -> Text {
        switch step {
        case .up:
            Text("Move Up", comment: "Accessibility action moving a main window panel up a row in Arrange mode")
        case .down:
            Text("Move Down", comment: "Accessibility action moving a main window panel down a row in Arrange mode")
        case .left:
            Text("Move Left", comment: "Accessibility action moving a main window panel left in Arrange mode")
        case .right:
            Text("Move Right", comment: "Accessibility action moving a main window panel right in Arrange mode")
        case .ownRow:
            Text(
                "Move to Own Row",
                comment: "Accessibility action taking a main window panel out of a pair in Arrange mode")
        }
    }
}

/// One split handle's identity: the row's panels and which divider, so a
/// drag keeps its handle highlighted while the row redraws.
private struct PanelDividerID: Equatable {
    /// The row's panels, leading first.
    let panels: [MainWindowPanel]

    /// The divider, leading first.
    let divider: Int
}
