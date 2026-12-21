//
//  PanelArrangeTests.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-30.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Foundation
import Observation
import SwiftUI
import Synchronization
import Testing

@testable import TingraApp

/// Arrange mode's rules: where a keyboard step takes a panel, where a drag
/// drops it, and how its moves undo.
@Suite("Panel arranging")
@MainActor
struct PanelArrangeTests {
    /// The gap between rows in the geometry the drop tests use.
    private static let spacing: CGFloat = 12

    /// Rows of the given panels, each 100 points tall and 1,200 wide, stacked
    /// with the gap between them and a pair split evenly.
    private static func geometry(_ rows: [[MainWindowPanel]]) -> [PanelRowGeometry] {
        rows.enumerated().map { index, panels in
            let y = CGFloat(index) * (100 + spacing)
            let width = panels.count == 1 ? 1200 : (1200 - spacing) / 2
            let frames = panels.indices.map { place in
                CGRect(x: CGFloat(place) * (width + spacing), y: y, width: width, height: 100)
            }
            return PanelRowGeometry(panels: panels, frames: frames)
        }
    }

    /// An arrangement over a throwaway defaults suite.
    private static func makeArrangement(suiteName: String) throws -> PanelArrangement {
        PanelArrangement(
            preferences: WindowLayoutPreferences(defaults: try #require(UserDefaults(suiteName: suiteName))))
    }

    // MARK: - Keyboard steps

    @Test("up and down move a single panel past the neighboring row")
    func upAndDown() {
        let layout = PanelLayout.standard

        #expect(layout.target(for: .up, moving: .transition) == .newRow(at: 1))
        #expect(layout.target(for: .down, moving: .transition) == .newRow(at: 4))
        #expect(layout.target(for: .up, moving: .monitors) == nil)
        #expect(layout.target(for: .down, moving: .mixer) == nil)
    }

    @Test("up and down take a panel out of a pair, above or below it")
    func upAndDownLeavePair() {
        let layout = PanelLayout(.sideBySide)

        #expect(layout.target(for: .up, moving: .transition) == .newRow(at: 1))
        #expect(layout.target(for: .down, moving: .transition) == .newRow(at: 2))
        #expect(layout.target(for: .ownRow, moving: .mixer) == .newRow(at: 3))
        #expect(PanelLayout.standard.target(for: .ownRow, moving: .mixer) == nil)
    }

    @Test("left and right trade places within a pair")
    func leftAndRightInPair() {
        let layout = PanelLayout(.sideBySide)

        #expect(layout.target(for: .left, moving: .mixer) == .beside(.layers, edge: .leading))
        #expect(layout.target(for: .right, moving: .layers) == .beside(.mixer, edge: .trailing))
        #expect(layout.target(for: .left, moving: .layers) == nil)
        #expect(layout.target(for: .right, moving: .mixer) == nil)
    }

    @Test("left and right put a single panel in the row above or below, when it has room")
    func leftAndRightJoinRows() {
        let standard = PanelLayout.standard
        let mixerFocus = PanelLayout(.mixerFocus)

        #expect(standard.target(for: .left, moving: .shots) == .beside(.monitors, edge: .trailing))
        #expect(standard.target(for: .right, moving: .shots) == .beside(.transition, edge: .leading))
        #expect(mixerFocus.target(for: .left, moving: .mixer) == .beside(.layers, edge: .trailing))
        #expect(mixerFocus.target(for: .left, moving: .mixer, fittingColumnWidth: 1200, spacing: 12) == nil)
    }

    @Test("steps pass over hidden panels as the window does")
    func stepsSkipHidden() {
        var layout = PanelLayout.standard
        layout.setHidden(.transition, true)

        #expect(layout.target(for: .up, moving: .layers) == .newRow(at: 1))
        #expect(layout.target(for: .right, moving: .shots) == .beside(.layers, edge: .leading))
        #expect(layout.target(for: .up, moving: .transition) == nil)
    }

    @Test("a move's event value names the target")
    func eventValues() {
        #expect(PanelDropTarget.newRow(at: 2).eventValue == "newRow:2")
        #expect(PanelDropTarget.beside(.mixer, edge: .leading).eventValue == "beside:mixer:leading")
        #expect(PanelDropTarget.beside(.shots, edge: .trailing).eventValue == "beside:shots:trailing")
    }

    // MARK: - Drop targeting

    @Test("over the top or bottom of a row, a panel drops into a row of its own with a line in the gap")
    func dropBetweenRows() throws {
        let layout = PanelLayout.standard
        let rows = Self.geometry(layout.visibleRows.map(\.panels))

        let above = try #require(
            PanelDrop.at(CGPoint(x: 200, y: 340), dragging: .mixer, rows: rows, layout: layout, spacing: Self.spacing))
        let below = try #require(
            PanelDrop.at(CGPoint(x: 200, y: 200), dragging: .mixer, rows: rows, layout: layout, spacing: Self.spacing))

        #expect(above.target == .newRow(at: 3))
        #expect(above.indicator == CGRect(x: 0, y: 328.5, width: 1200, height: 3))
        #expect(below.target == .newRow(at: 2))
        #expect(below.indicator.midY == 218)
    }

    @Test("over the middle of a panel, a panel drops beside it on the pointer's side")
    func dropBeside() throws {
        let layout = PanelLayout.standard
        let rows = Self.geometry(layout.visibleRows.map(\.panels))

        let leading = try #require(
            PanelDrop.at(CGPoint(x: 100, y: 386), dragging: .mixer, rows: rows, layout: layout, spacing: Self.spacing))
        let trailing = try #require(
            PanelDrop.at(CGPoint(x: 900, y: 386), dragging: .mixer, rows: rows, layout: layout, spacing: Self.spacing))

        #expect(leading.target == .beside(.layers, edge: .leading))
        #expect(leading.indicator == CGRect(x: -7.5, y: 336, width: 3, height: 100))
        #expect(trailing.target == .beside(.layers, edge: .trailing))
        #expect(trailing.indicator.midX == 1206)
    }

    @Test("a drop on the panel itself, beside a full row, or into its own place is no drop")
    func refusedDrops() {
        let layout = PanelLayout(.sideBySide)
        let rows = Self.geometry(layout.visibleRows.map(\.panels))

        #expect(PanelDrop.at(CGPoint(x: 900, y: 274), dragging: .mixer, rows: rows, layout: layout, spacing: 12) == nil)
        #expect(
            PanelDrop.at(CGPoint(x: 100, y: 162), dragging: .monitors, rows: rows, layout: layout, spacing: 12) == nil)
        #expect(
            PanelDrop.at(CGPoint(x: 200, y: 10), dragging: .monitors, rows: rows, layout: layout, spacing: 12) == nil)
        #expect(PanelDrop.at(.zero, dragging: .mixer, rows: [], layout: layout, spacing: 12) == nil)
    }

    @Test("below the last row, a panel drops into a row at the end")
    func dropPastEnd() throws {
        let layout = PanelLayout.standard
        let rows = Self.geometry(layout.visibleRows.map(\.panels))

        let drop = try #require(
            PanelDrop.at(CGPoint(x: 200, y: 900), dragging: .shots, rows: rows, layout: layout, spacing: Self.spacing))

        #expect(drop.target == .newRow(at: 5))
    }

    @Test("a drop or a step that pairs two panels too wide for the column is refused")
    func pairingMustFit() {
        let layout = PanelLayout.standard
        let narrow = Self.geometry(layout.visibleRows.map(\.panels)).map { row in
            PanelRowGeometry(
                panels: row.panels, frames: row.frames.map { CGRect(x: 0, y: $0.minY, width: 800, height: 100) })
        }

        #expect(
            PanelDrop.at(CGPoint(x: 100, y: 386), dragging: .mixer, rows: narrow, layout: layout, spacing: 12) == nil)
        #expect(layout.target(for: .left, moving: .mixer, fittingColumnWidth: 800, spacing: 12) == nil)
        #expect(
            layout.target(for: .left, moving: .mixer, fittingColumnWidth: 1200, spacing: 12)
                == .beside(.layers, edge: .trailing))
    }

    @Test("in a stacked pair, a drop beside picks the panel nearer the pointer")
    func dropInStackedPair() throws {
        let layout = PanelLayout(.sideBySide)
        let rows = [
            PanelRowGeometry(panels: [.monitors], frames: [CGRect(x: 0, y: 0, width: 800, height: 100)]),
            PanelRowGeometry(
                panels: [.shots, .transition],
                frames: [CGRect(x: 0, y: 112, width: 800, height: 100), CGRect(x: 0, y: 224, width: 800, height: 100)],
                isStacked: true),
        ]

        let drop = PanelDrop.at(CGPoint(x: 700, y: 250), dragging: .monitors, rows: rows, layout: layout, spacing: 12)
        let swap = try #require(
            PanelDrop.at(CGPoint(x: 100, y: 168), dragging: .transition, rows: rows, layout: layout, spacing: 12))

        #expect(drop == nil)
        #expect(swap.target == .beside(.shots, edge: .leading))
    }

    // MARK: - Stacks

    /// The Tall Mixer layout as drawn in a 1,200-point column: Monitors and
    /// Transition 100 points tall, then Shots over Layers, each 150 tall,
    /// beside the Mixer at the stack's full 312.
    private static var tallMixerGeometry: [PanelRowGeometry] {
        [
            PanelRowGeometry(panels: [.monitors], frames: [CGRect(x: 0, y: 0, width: 1200, height: 100)]),
            PanelRowGeometry(panels: [.transition], frames: [CGRect(x: 0, y: 112, width: 1200, height: 100)]),
            PanelRowGeometry(
                stacks: [[.shots, .layers], [.mixer]],
                frames: [
                    CGRect(x: 0, y: 224, width: 594, height: 150), CGRect(x: 0, y: 386, width: 594, height: 150),
                    CGRect(x: 606, y: 224, width: 594, height: 312),
                ]),
        ]
    }

    @Test("up and down move a panel within its stack, then out of the row")
    func upAndDownInStack() {
        let layout = PanelLayout(.tallMixer)

        #expect(layout.target(for: .down, moving: .shots) == .stacked(.layers, edge: .bottom))
        #expect(layout.target(for: .up, moving: .layers) == .stacked(.shots, edge: .top))
        #expect(layout.target(for: .up, moving: .shots) == .newRow(at: 2))
        #expect(layout.target(for: .down, moving: .layers) == .newRow(at: 3))
        #expect(layout.target(for: .ownRow, moving: .layers) == .newRow(at: 3))
    }

    @Test("left and right take a panel out of its stack, and trade stacks when it is alone")
    func leftAndRightWithStacks() {
        let layout = PanelLayout(.tallMixer)

        #expect(layout.target(for: .left, moving: .layers) == .beside(.shots, edge: .leading))
        #expect(layout.target(for: .right, moving: .shots) == .beside(.layers, edge: .trailing))
        #expect(layout.target(for: .left, moving: .mixer) == .beside(.shots, edge: .leading))
        #expect(layout.target(for: .right, moving: .mixer) == nil)
    }

    @Test("Stack Left and Stack Right put a panel at the bottom of the neighboring stack, when another stack stays")
    func stackSteps() {
        let three = PanelLayout(rows: [
            PanelRow([.monitors]), PanelRow([.transition]), PanelRow([.shots, .layers, .mixer]),
        ])

        #expect(three.target(for: .stackRight, moving: .layers) == .stacked(.mixer, edge: .bottom))
        #expect(three.target(for: .stackLeft, moving: .mixer) == .stacked(.layers, edge: .bottom))
        #expect(three.target(for: .stackLeft, moving: .shots) == nil)
        #expect(PanelLayout(.tallMixer).target(for: .stackRight, moving: .layers) == .stacked(.mixer, edge: .bottom))
        #expect(PanelLayout(.tallMixer).target(for: .stackLeft, moving: .mixer) == nil)
        #expect(PanelLayout(.sideBySide).target(for: .stackRight, moving: .layers) == nil)
        #expect(PanelLayout.standard.target(for: .stackRight, moving: .shots) == nil)
    }

    @Test("a step that makes a row one stack wider must still fit the column")
    func widerRowMustFit() {
        let layout = PanelLayout(.tallMixer)

        #expect(layout.target(for: .left, moving: .layers, fittingColumnWidth: 1200, spacing: 12) != nil)
        #expect(layout.target(for: .left, moving: .layers, fittingColumnWidth: 900, spacing: 12) == nil)
        #expect(
            layout.target(for: .down, moving: .shots, fittingColumnWidth: 600, spacing: 12)
                == .stacked(.layers, edge: .bottom))
    }

    @Test("over a stacked panel's top or bottom quarter, a panel stacks there with a line across it")
    func dropIntoStack() throws {
        let layout = PanelLayout(.tallMixer)
        let rows = Self.tallMixerGeometry

        let belowShots = try #require(
            PanelDrop.at(CGPoint(x: 100, y: 364), dragging: .transition, rows: rows, layout: layout, spacing: 12))
        let aboveShots = try #require(
            PanelDrop.at(CGPoint(x: 100, y: 254), dragging: .transition, rows: rows, layout: layout, spacing: 12))
        let belowMixer = try #require(
            PanelDrop.at(CGPoint(x: 900, y: 480), dragging: .shots, rows: rows, layout: layout, spacing: 12))

        #expect(belowShots.target == .stacked(.shots, edge: .bottom))
        #expect(belowShots.indicator == CGRect(x: 0, y: 378.5, width: 594, height: 3))
        #expect(aboveShots.target == .stacked(.shots, edge: .top))
        #expect(belowMixer.target == .stacked(.mixer, edge: .bottom))
        #expect(belowMixer.indicator == CGRect(x: 606, y: 540.5, width: 594, height: 3))
    }

    @Test("at the outer edge of a side-by-side row, a panel still drops into a row of its own")
    func dropAtRowEdgeOfStacks() throws {
        let layout = PanelLayout(.tallMixer)
        let rows = Self.tallMixerGeometry

        let above = try #require(
            PanelDrop.at(CGPoint(x: 100, y: 234), dragging: .mixer, rows: rows, layout: layout, spacing: 12))
        let below = try #require(
            PanelDrop.at(CGPoint(x: 900, y: 531), dragging: .shots, rows: rows, layout: layout, spacing: 12))

        #expect(above.target == .newRow(at: 2))
        #expect(above.indicator == CGRect(x: 0, y: 216.5, width: 1200, height: 3))
        #expect(below.target == .newRow(at: 3))
    }

    @Test("over the middle of a stacked panel, a panel drops beside its whole stack")
    func dropBesideStack() throws {
        let layout = PanelLayout(.tallMixer)

        let drop = try #require(
            PanelDrop.at(
                CGPoint(x: 100, y: 461), dragging: .mixer, rows: Self.tallMixerGeometry, layout: layout, spacing: 12))

        #expect(drop.target == .beside(.layers, edge: .leading))
        #expect(drop.indicator == CGRect(x: -7.5, y: 224, width: 3, height: 312))
    }

    @Test("a stacked row's geometry knows each stack's frame and whether it sits side by side")
    func stackGeometry() {
        let row = Self.tallMixerGeometry[2]

        #expect(row.panels == [.shots, .layers, .mixer])
        #expect(row.isSideBySide)
        #expect(row.stackFrame(holding: .layers) == CGRect(x: 0, y: 224, width: 594, height: 312))
        #expect(row.stackFrame(holding: .monitors) == .null)
        #expect(!Self.tallMixerGeometry[0].isSideBySide)
    }

    @Test("a stacked move while arranging undoes to the layout before it")
    func stackedMoveUndoes() throws {
        let suiteName = "PanelArrangeTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let arrangement = try Self.makeArrangement(suiteName: suiteName)
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        arrangement.undoManager = undoManager
        arrangement.apply(PanelLayout(.sideBySide))
        arrangement.beginArranging()

        undoManager.beginUndoGrouping()
        let moved = arrangement.move(.shots, to: .stacked(.layers, edge: .top))
        undoManager.endUndoGrouping()

        #expect(moved)
        #expect(arrangement.layout.isArranged(as: .tallMixer))
        #expect(try Self.makeArrangement(suiteName: suiteName).layout == arrangement.layout)

        undoManager.undo()
        #expect(arrangement.layout == PanelLayout(.sideBySide))
    }

    // MARK: - Arrangement and undo

    @Test("a move while arranging undoes and redoes, and stays stored")
    func moveUndoes() throws {
        let suiteName = "PanelArrangeTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let arrangement = try Self.makeArrangement(suiteName: suiteName)
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        arrangement.undoManager = undoManager
        arrangement.beginArranging()

        undoManager.beginUndoGrouping()
        let moved = arrangement.move(.mixer, to: .beside(.layers, edge: .trailing))
        undoManager.endUndoGrouping()

        #expect(moved)
        #expect(arrangement.layout.rows.count == 4)
        #expect(try Self.makeArrangement(suiteName: suiteName).layout == arrangement.layout)

        undoManager.undo()
        #expect(arrangement.layout == .standard)

        undoManager.redo()
        #expect(arrangement.layout.rows.count == 4)
    }

    @Test("ending Arrange mode clears its undo steps, and changes outside it are not undoable")
    func endingClearsUndo() throws {
        let suiteName = "PanelArrangeTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let arrangement = try Self.makeArrangement(suiteName: suiteName)
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        arrangement.undoManager = undoManager

        arrangement.beginArranging()
        undoManager.beginUndoGrouping()
        arrangement.move(.mixer, to: .newRow(at: 0))
        undoManager.endUndoGrouping()
        #expect(undoManager.canUndo)

        arrangement.endArranging()
        #expect(!arrangement.isArranging)
        #expect(!undoManager.canUndo)

        arrangement.apply(PanelLayout(.sideBySide))
        #expect(arrangement.layout == PanelLayout(.sideBySide))
        #expect(!undoManager.canUndo)
    }

    @Test("a refused move changes nothing and registers no undo")
    func refusedMoveNoUndo() throws {
        let suiteName = "PanelArrangeTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let arrangement = try Self.makeArrangement(suiteName: suiteName)
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        arrangement.undoManager = undoManager
        arrangement.beginArranging()

        let moved = arrangement.move(.shots, to: .beside(.shots, edge: .leading))

        #expect(!moved)
        #expect(arrangement.layout == .standard)
        #expect(!undoManager.canUndo)
    }

    @Test("a split drag undoes as one step, and a double-click's even split undoes too")
    func splitUndoes() throws {
        let suiteName = "PanelArrangeTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let arrangement = try Self.makeArrangement(suiteName: suiteName)
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        arrangement.undoManager = undoManager
        arrangement.apply(PanelLayout(.sideBySide))
        arrangement.beginArranging()

        undoManager.beginUndoGrouping()
        arrangement.dragDivider(0, to: 0.4, inRow: 2)
        arrangement.dragDivider(0, to: 0.3, inRow: 2)
        arrangement.dragDivider(0, to: 0.1, inRow: 2)
        arrangement.endSplitDrag()
        undoManager.endUndoGrouping()
        #expect(arrangement.layout.rows[2].dividers == [0.25])

        undoManager.beginUndoGrouping()
        arrangement.evenOut(row: 2)
        undoManager.endUndoGrouping()
        #expect(arrangement.layout.rows[2].dividers == [0.5])

        undoManager.undo()
        #expect(arrangement.layout.rows[2].dividers == [0.25])
        undoManager.undo()
        #expect(arrangement.layout == PanelLayout(.sideBySide))
        #expect(!undoManager.canUndo)
    }

    @Test("a split drag that ends where it began registers no undo")
    func unchangedSplitNoUndo() throws {
        let suiteName = "PanelArrangeTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let arrangement = try Self.makeArrangement(suiteName: suiteName)
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        arrangement.undoManager = undoManager
        arrangement.apply(PanelLayout(.sideBySide))
        arrangement.beginArranging()

        arrangement.dragDivider(0, to: 0.3, inRow: 1)
        arrangement.dragDivider(0, to: 0.5, inRow: 1)
        arrangement.endSplitDrag()

        #expect(!undoManager.canUndo)
    }

    @Test("a shot size picked on the slider is observed by the panels and kept for the next launch")
    func shotTileHeightIsObservedAndKept() async throws {
        let suiteName = "PanelArrangeTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let arrangement = try Self.makeArrangement(suiteName: suiteName)
        #expect(arrangement.shotTileHeight == nil)

        // The panels redraw from PanelColumn's closure, so the height must
        // reach them through observation, not the window's own state.
        let changed = Mutex(false)
        withObservationTracking {
            _ = arrangement.shotTileHeight
        } onChange: {
            changed.withLock { $0 = true }
        }
        arrangement.shotTileHeight = 140

        #expect(changed.withLock { $0 })
        #expect(try Self.makeArrangement(suiteName: suiteName).shotTileHeight == 140)
    }
}
