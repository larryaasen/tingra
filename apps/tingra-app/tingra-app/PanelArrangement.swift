//
//  PanelArrangement.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-30.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Foundation
import Observation

/// The main window's panel layout, the shot bank's tile size, and **Arrange
/// mode**, shared by the window and the View menu (``PanelCommands``).
///
/// The layout is written through to ``WindowLayoutPreferences`` on every
/// change, so it is kept per Mac whichever control made it. While arranging,
/// each change registers with the window's undo manager, so ⌘Z steps back
/// through the session; ending Arrange mode clears those steps, so an undo
/// later in the show never moves a panel (ARCHITECTURE.md, "Main window
/// panels").
@MainActor
@Observable
final class PanelArrangement {
    /// Where the layout is kept.
    @ObservationIgnored private let preferences: WindowLayoutPreferences

    /// The window's undo manager, handed over when the window appears.
    @ObservationIgnored weak var undoManager: UndoManager?

    /// How the panels are arranged and which are hidden.
    private(set) var layout: PanelLayout {
        didSet {
            guard layout != oldValue else { return }
            preferences.setPanelLayout(layout)
        }
    }

    /// The shot bank's tile height in points, set by the Shots panel's size
    /// slider (``ShotSizeSlider``) and written through to the preferences
    /// like the layout; nil until the operator picks one.
    ///
    /// Here rather than in the window's own state because the panels are
    /// drawn inside ``PanelColumn``'s closure: the column redraws for what
    /// it observes, and a value read from the window's `@State` inside that
    /// closure would leave the tiles at their old size.
    var shotTileHeight: CGFloat? {
        didSet {
            guard shotTileHeight != oldValue else { return }
            preferences.setShotTileHeight(shotTileHeight)
        }
    }

    /// Whether the window is in Arrange mode, where panels move and their
    /// content is inert.
    private(set) var isArranging = false

    /// The layout as it was when a split drag began, so the whole drag
    /// undoes as one step; `nil` while no split is being dragged.
    @ObservationIgnored private var splitDragStart: PanelLayout?

    /// Creates the arrangement from the stored layout.
    ///
    /// - Parameter preferences: Where the layout is kept.
    init(preferences: WindowLayoutPreferences = WindowLayoutPreferences()) {
        self.preferences = preferences
        self.layout = preferences.panelLayout
        self.shotTileHeight = preferences.shotTileHeight
    }

    /// Replaces the layout: a built-in layout or Reset from the menu, or a
    /// panel shown or hidden. Undoable while arranging.
    ///
    /// - Parameter layout: The new layout.
    func apply(_ layout: PanelLayout) {
        guard layout != self.layout else { return }
        let previous = self.layout
        self.layout = layout
        registerUndo(restoring: previous)
    }

    /// Moves a panel, when the layout allows it. Undoable while arranging.
    ///
    /// - Parameters:
    ///   - panel: The panel to move.
    ///   - target: Where it lands.
    /// - Returns: Whether the layout changed.
    @discardableResult
    func move(_ panel: MainWindowPanel, to target: PanelDropTarget) -> Bool {
        var moved = layout
        guard moved.move(panel, to: target) else { return false }
        apply(moved)
        return true
    }

    /// Moves one divider of a row as one undoable change: an accessibility
    /// adjustment.
    ///
    /// - Parameters:
    ///   - divider: The divider, leading first.
    ///   - position: Its new position, as a share of the row.
    ///   - index: The row's index in the layout.
    func setDivider(_ divider: Int, to position: Double, inRow index: Int) {
        var changed = layout
        changed.setDivider(divider, to: position, inRow: index)
        apply(changed)
    }

    /// Splits a row evenly as one undoable change: a double-click on one of
    /// its splits.
    ///
    /// - Parameter index: The row's index in the layout.
    func evenOut(row index: Int) {
        var changed = layout
        changed.evenOut(row: index)
        apply(changed)
    }

    /// Moves a divider as the pointer drags it, without an undo step per
    /// movement; ``endSplitDrag()`` registers one for the whole drag.
    ///
    /// - Parameters:
    ///   - divider: The divider, leading first.
    ///   - position: Its new position, as a share of the row.
    ///   - index: The row's index in the layout.
    func dragDivider(_ divider: Int, to position: Double, inRow index: Int) {
        if splitDragStart == nil {
            splitDragStart = layout
        }
        layout.setDivider(divider, to: position, inRow: index)
    }

    /// Ends a split drag, registering its one undo step when it changed
    /// the split.
    func endSplitDrag() {
        guard let start = splitDragStart else { return }
        splitDragStart = nil
        guard start != layout else { return }
        registerUndo(restoring: start)
    }

    /// Enters Arrange mode.
    func beginArranging() {
        isArranging = true
    }

    /// Leaves Arrange mode, clearing its undo steps.
    func endArranging() {
        endSplitDrag()
        isArranging = false
        undoManager?.removeAllActions(withTarget: self)
    }

    /// Registers the undo of a change made in Arrange mode; outside it, a
    /// change is not undoable, so ⌘Z keeps meaning the show's own edits.
    ///
    /// - Parameter previous: The layout before the change.
    private func registerUndo(restoring previous: PanelLayout) {
        guard isArranging, let undoManager else { return }
        undoManager.registerUndo(withTarget: self) { arrangement in
            MainActor.assumeIsolated { arrangement.apply(previous) }
        }
        undoManager.setActionName(
            String(localized: "Arrange Panels", comment: "Undo action name for a change to the main window's panels"))
    }
}
