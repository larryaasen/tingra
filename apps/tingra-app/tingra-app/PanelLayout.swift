//
//  PanelLayout.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-30.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI

/// One of the main window's **panels** (``PanelChrome``), the unit a
/// ``PanelLayout`` arranges.
///
/// The raw values are the stored layout's names for the panels, so they stay
/// stable across releases; a name a later build no longer knows is dropped on
/// decoding rather than failing the whole layout (``PanelRow``).
enum MainWindowPanel: String, CaseIterable, Codable, Sendable {
    /// The preview and program monitors.
    case monitors

    /// The shot bank.
    case shots

    /// The transition panel: Cut, Take, and the transition picker.
    case transition

    /// The layer-tree editor.
    case layers

    /// The console mixer.
    case mixer

    /// The narrowest the panel may be drawn beside others. Set by what its
    /// header and controls need on one line: the Transition panel's row of
    /// controls and the Mixer's monitoring controls do not wrap, and two
    /// monitors below this are too small to read. A row whose minimums do
    /// not fit stacks instead (``PanelRow/fit(inColumnWidth:spacing:)``).
    var minimumWidth: CGFloat {
        switch self {
        case .monitors: 480
        case .shots: 300
        case .transition: 520
        case .layers: 340
        case .mixer: 500
        }
    }

    /// Whether the operator may hide this panel. The monitors are what the
    /// window exists to show, so they are always there.
    var isHideable: Bool {
        self != .monitors
    }
}

/// One row of the main window's column: one panel at full width, or two or
/// three side by side (ARCHITECTURE.md, "Main window panels").
///
/// Where the panels meet is kept as **dividers**: each one's position across
/// the row, as a share of the width left after the gaps, leading first. A
/// pair has one, a row of three has two. Every panel keeps at least half an
/// even share (``minimumShare(forPanelCount:)``), which for a pair is the
/// 25–75 % range a split view allows.
struct PanelRow: Codable, Equatable, Sendable {
    /// The most panels a row holds. Three fit side by side only in a wide
    /// window; a row whose panels' minimum widths do not fit stacks instead
    /// (``fit(inColumnWidth:spacing:)``).
    static let maximumPanels = 3

    /// The row's panels, leading first.
    private(set) var panels: [MainWindowPanel]

    /// Where the panels meet, as shares of the row's width, leading first:
    /// always one fewer than the panels, ascending, and leaving every panel
    /// its minimum share.
    private(set) var dividers: [Double]

    /// The keys a stored row is written under. `leadingFraction` is the
    /// first divider, the only one a row had when a row held two panels;
    /// `dividers`, all of them, is optional, so a row stored then still
    /// opens.
    private enum CodingKeys: String, CodingKey {
        case panels
        case leadingFraction
        case dividers
    }

    /// Creates a row.
    ///
    /// - Parameters:
    ///   - panels: The row's panels, leading first.
    ///   - dividers: Where they meet; `nil`, or a list of the wrong length,
    ///     gives an even split. Positions are kept within the minimum shares.
    init(_ panels: [MainWindowPanel], dividers: [Double]? = nil) {
        self.panels = panels
        self.dividers = Self.normalized(dividers, panelCount: panels.count)
    }

    /// Decodes a stored row, dropping any panel name this build does not
    /// know, so a layout written by a later build still opens here.
    ///
    /// - Parameter decoder: The decoder to read from.
    /// - Throws: `DecodingError` when a key is missing or has the wrong type.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let names = try container.decode([String].self, forKey: .panels)
        let leadingFraction = try container.decode(Double.self, forKey: .leadingFraction)
        let stored = try container.decodeIfPresent([Double].self, forKey: .dividers) ?? [leadingFraction]
        self.init(names.compactMap(MainWindowPanel.init(rawValue:)), dividers: stored)
    }

    /// Encodes the row with its first divider under `leadingFraction` as
    /// well, so a build that knows only that key still reads a pair.
    ///
    /// - Parameter encoder: The encoder to write to.
    /// - Throws: `EncodingError` when the encoder refuses a value.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(panels.map(\.rawValue), forKey: .panels)
        try container.encode(dividers.first ?? 0.5, forKey: .leadingFraction)
        try container.encode(dividers, forKey: .dividers)
    }

    /// The smallest share of the row a panel may have: half of an even
    /// share, so a pair splits within 25–75 % and no panel of three is under
    /// a sixth.
    ///
    /// - Parameter count: The number of panels in the row.
    /// - Returns: The minimum share.
    static func minimumShare(forPanelCount count: Int) -> Double {
        count > 0 ? 1 / Double(count * 2) : 1
    }

    /// The dividers of an even split.
    ///
    /// - Parameter count: The number of panels in the row.
    /// - Returns: One divider fewer than the panels, evenly spaced.
    static func evenDividers(forPanelCount count: Int) -> [Double] {
        guard count > 1 else { return [] }
        return (1..<count).map { Double($0) / Double(count) }
    }

    /// Dividers made valid for a row: even when missing or the wrong length,
    /// otherwise each moved as little as needed to leave every panel its
    /// minimum share.
    ///
    /// - Parameters:
    ///   - dividers: The dividers asked for.
    ///   - count: The number of panels in the row.
    /// - Returns: Valid dividers.
    private static func normalized(_ dividers: [Double]?, panelCount count: Int) -> [Double] {
        guard let dividers, dividers.count == count - 1, dividers.allSatisfy(\.isFinite) else {
            return evenDividers(forPanelCount: count)
        }
        let share = minimumShare(forPanelCount: count)
        var result: [Double] = []
        for (index, divider) in dividers.enumerated() {
            let lower = (result.last ?? 0) + share
            let upper = 1 - share * Double(count - 1 - index)
            result.append(divider.clamped(to: lower...max(lower, upper)))
        }
        return result
    }

    /// Moves one divider, keeping it where every panel keeps its minimum
    /// share. An index out of range is ignored.
    ///
    /// - Parameters:
    ///   - index: The divider, leading first.
    ///   - position: Its new position, as a share of the row.
    mutating func setDivider(_ index: Int, to position: Double) {
        guard dividers.indices.contains(index) else { return }
        dividers[index] = position.clamped(to: dividerRange(at: index))
    }

    /// Splits the row evenly.
    mutating func evenOut() {
        dividers = Self.evenDividers(forPanelCount: panels.count)
    }

    /// Puts a panel into the row, which splits it evenly again.
    ///
    /// - Parameters:
    ///   - panel: The panel.
    ///   - index: Its place, leading first.
    mutating func insert(_ panel: MainWindowPanel, at index: Int) {
        panels.insert(panel, at: index)
        evenOut()
    }

    /// Takes a panel out of the row, which splits the rest evenly again.
    ///
    /// - Parameter panel: The panel.
    mutating func remove(_ panel: MainWindowPanel) {
        panels.removeAll { $0 == panel }
        evenOut()
    }

    /// Where one divider may sit by the minimum shares alone: between its
    /// neighbors (or the row's edges), each side keeping a minimum share.
    ///
    /// - Parameter index: The divider, leading first.
    /// - Returns: Its allowed positions.
    func dividerRange(at index: Int) -> ClosedRange<Double> {
        let share = Self.minimumShare(forPanelCount: panels.count)
        let lower = (index > 0 ? dividers[index - 1] : 0) + share
        let upper = (index < dividers.count - 1 ? dividers[index + 1] : 1) - share
        return lower...max(lower, upper)
    }

    /// Where one divider may sit in a row of the given width: within the
    /// minimum shares (``dividerRange(at:)``), and where the panels on both
    /// sides keep their minimum widths. The split's handle is held to this,
    /// so it never moves past where the panels can follow it.
    ///
    /// - Parameters:
    ///   - index: The divider, leading first.
    ///   - available: The row's width less its gaps.
    /// - Returns: Its allowed positions, as shares of the row.
    func dividerRange(at index: Int, availableWidth available: CGFloat) -> ClosedRange<Double> {
        let byShare = dividerRange(at: index)
        guard available > 0, panels.indices.contains(index + 1) else { return byShare }
        let previous = index > 0 ? dividers[index - 1] : 0
        let next = index < dividers.count - 1 ? dividers[index + 1] : 1
        let lower = max(byShare.lowerBound, previous + Double(panels[index].minimumWidth / available))
        let upper = min(byShare.upperBound, next - Double(panels[index + 1].minimumWidth / available))
        return lower <= upper ? lower...upper : byShare
    }

    /// How the row is laid out in a column of the given width.
    ///
    /// A single panel takes the whole column. Two or three split the column
    /// less the gaps between them at their dividers, each divider moved as
    /// little as needed to give every panel its minimum width
    /// (``MainWindowPanel/minimumWidth``). When the column cannot hold all
    /// the minimums, the whole row **stacks**, each panel at full width, one
    /// above the next, until the window widens again. The stored dividers are
    /// untouched either way.
    ///
    /// - Parameters:
    ///   - columnWidth: The width of the window's column of panels.
    ///   - spacing: The gap between two panels in a row.
    /// - Returns: The row's fit.
    func fit(inColumnWidth columnWidth: CGFloat, spacing: CGFloat) -> PanelRowFit {
        guard panels.count > 1 else {
            return PanelRowFit(isStacked: false, widths: panels.map { _ in columnWidth })
        }
        let available = columnWidth - spacing * CGFloat(panels.count - 1)
        let minimums = panels.map(\.minimumWidth)
        guard minimums.reduce(0, +) <= available else {
            return PanelRowFit(isStacked: true, widths: panels.map { _ in columnWidth })
        }
        // Each divider in points, held so the panel before it and every
        // panel after it keep their minimums.
        var positions: [CGFloat] = []
        for (index, divider) in dividers.enumerated() {
            let lower = (positions.last ?? 0) + minimums[index]
            let upper = available - minimums[(index + 1)...].reduce(0, +)
            positions.append((available * CGFloat(divider)).clamped(to: lower...max(lower, upper)))
        }
        let edges = [0] + positions + [available]
        let widths = zip(edges.dropFirst(), edges).map { $0 - $1 }
        return PanelRowFit(isStacked: false, widths: widths)
    }
}

/// How a row of panels is laid out at one column width
/// (``PanelRow/fit(inColumnWidth:spacing:)``).
struct PanelRowFit: Equatable, Sendable {
    /// Whether the row's panels are drawn one above the next, because the
    /// column cannot hold them side by side.
    let isStacked: Bool

    /// Each panel's width, leading (or upper) first.
    let widths: [CGFloat]
}

/// Where a moved panel lands.
enum PanelDropTarget: Equatable, Sendable {
    /// A row of its own, inserted before the row at this index (the row
    /// count appends).
    case newRow(at: Int)

    /// Beside another panel, on the given side of it, in that panel's row.
    case beside(MainWindowPanel, edge: HorizontalEdge)
}

/// The layouts the View menu's Panel Layout submenu offers.
enum BuiltInPanelLayout: String, CaseIterable, Sendable {
    /// One panel per row, in the order the window has always had.
    case standard

    /// The short panels paired: Shots beside Transition, Layers beside Mixer.
    case sideBySide

    /// The mixer on a full-width row of its own, Transition beside Layers.
    case mixerFocus

    /// The layout's rows, every pair split evenly.
    var rows: [PanelRow] {
        switch self {
        case .standard:
            [
                PanelRow([.monitors]), PanelRow([.shots]), PanelRow([.transition]), PanelRow([.layers]),
                PanelRow([.mixer]),
            ]
        case .sideBySide:
            [PanelRow([.monitors]), PanelRow([.shots, .transition]), PanelRow([.layers, .mixer])]
        case .mixerFocus:
            [PanelRow([.monitors]), PanelRow([.shots]), PanelRow([.transition, .layers]), PanelRow([.mixer])]
        }
    }
}

/// How the main window's panels are arranged: a column of rows, each holding
/// one panel or up to three side by side, and the set of panels the operator
/// hid.
///
/// Every rule lives here rather than in a view, so it is tested without one
/// (ARCHITECTURE.md, "Main window panels"): every panel appears exactly once,
/// a row holds at most ``PanelRow/maximumPanels``, a hidden panel keeps its
/// place so showing it brings it back where it was, and every panel of a
/// shared row keeps its minimum share (``PanelRow/minimumShare(forPanelCount:)``). Kept per Mac by
/// ``WindowLayoutPreferences``; window layout with no engine meaning, so it
/// lives in the app.
struct PanelLayout: Codable, Equatable, Sendable {
    /// The rows, top to bottom, hidden panels included.
    var rows: [PanelRow]

    /// The panels the operator hid. Never holds a panel that cannot be
    /// hidden.
    var hidden: Set<MainWindowPanel>

    /// The keys a stored layout is written under.
    private enum CodingKeys: String, CodingKey {
        case rows
        case hidden
    }

    /// The Standard layout with nothing hidden: what a fresh install shows.
    static let standard = PanelLayout(BuiltInPanelLayout.standard)

    /// Creates a layout.
    ///
    /// - Parameters:
    ///   - rows: The rows, top to bottom.
    ///   - hidden: The panels the operator hid.
    init(rows: [PanelRow], hidden: Set<MainWindowPanel> = []) {
        self.rows = rows
        self.hidden = hidden
    }

    /// Creates a built-in layout with nothing hidden.
    ///
    /// - Parameter builtIn: The built-in layout.
    init(_ builtIn: BuiltInPanelLayout) {
        self.init(rows: builtIn.rows)
    }

    /// Decodes a stored layout, dropping any hidden panel name this build does
    /// not know. The rows drop theirs (``PanelRow/init(from:)``); call
    /// ``repaired()`` on the result before showing it.
    ///
    /// - Parameter decoder: The decoder to read from.
    /// - Throws: `DecodingError` when a key is missing or has the wrong type.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        rows = try container.decode([PanelRow].self, forKey: .rows)
        let names = try container.decode([String].self, forKey: .hidden)
        hidden = Set(names.compactMap(MainWindowPanel.init(rawValue:)))
    }

    /// Encodes the layout, writing the hidden set in the panels' declared
    /// order so the stored value is the same for the same layout.
    ///
    /// - Parameter encoder: The encoder to write to.
    /// - Throws: `EncodingError` when the encoder refuses a value.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rows, forKey: .rows)
        let ordered = MainWindowPanel.allCases.filter(hidden.contains)
        try container.encode(ordered.map(\.rawValue), forKey: .hidden)
    }

    /// The rows the window draws: hidden panels left out, and a row left
    /// empty by them skipped. A pair with one panel hidden draws the other at
    /// full width; a row missing a hidden panel splits the rest evenly, and
    /// its stored dividers wait for the panel to come back.
    var visibleRows: [PanelRow] {
        rows.compactMap { row in
            let shown = row.panels.filter { !hidden.contains($0) }
            guard !shown.isEmpty else { return nil }
            return shown == row.panels ? row : PanelRow(shown)
        }
    }

    /// Whether the panel is hidden.
    ///
    /// - Parameter panel: The panel.
    /// - Returns: Whether the operator hid it.
    func isHidden(_ panel: MainWindowPanel) -> Bool {
        hidden.contains(panel)
    }

    /// Hides or shows a panel, leaving it in its row so it comes back where
    /// it was. A panel that cannot be hidden is left shown.
    ///
    /// - Parameters:
    ///   - panel: The panel.
    ///   - isHidden: Whether to hide it.
    mutating func setHidden(_ panel: MainWindowPanel, _ isHidden: Bool) {
        if isHidden, panel.isHideable {
            hidden.insert(panel)
        } else {
            hidden.remove(panel)
        }
    }

    /// Whether the rows are the built-in layout's, which the Panel Layout
    /// submenu marks with a checkmark. Splits and hidden panels are ignored:
    /// they do not change which arrangement the operator chose.
    ///
    /// - Parameter builtIn: The built-in layout.
    /// - Returns: Whether the panels sit in that layout's rows.
    func isArranged(as builtIn: BuiltInPanelLayout) -> Bool {
        rows.map(\.panels) == builtIn.rows.map(\.panels)
    }

    /// Rearranges the panels as a built-in layout, keeping hidden panels
    /// hidden.
    ///
    /// - Parameter builtIn: The built-in layout.
    mutating func arrange(as builtIn: BuiltInPanelLayout) {
        rows = builtIn.rows
    }

    /// The layout made valid: unknown and repeated panels
    /// dropped (the first place a panel appears wins), rows over the maximum
    /// split into rows of their own, empty rows removed, any missing panel
    /// appended in a row of its own, and an unhideable panel shown. A layout
    /// stored by an older or newer build goes through this before the window
    /// draws it.
    ///
    /// - Returns: The repaired layout; the same layout when it was valid.
    func repaired() -> PanelLayout {
        var seen: Set<MainWindowPanel> = []
        var repairedRows: [PanelRow] = []
        for row in rows {
            let panels = row.panels.filter { seen.insert($0).inserted }
            guard panels != row.panels || panels.count > PanelRow.maximumPanels else {
                if !panels.isEmpty {
                    repairedRows.append(row)
                }
                continue
            }
            var start = 0
            while start < panels.count {
                let end = min(start + PanelRow.maximumPanels, panels.count)
                repairedRows.append(PanelRow(Array(panels[start..<end])))
                start = end
            }
        }
        for panel in MainWindowPanel.allCases where !seen.contains(panel) {
            repairedRows.append(PanelRow([panel]))
        }
        return PanelLayout(rows: repairedRows, hidden: hidden.filter(\.isHideable))
    }

    /// The index of the row holding the panel.
    ///
    /// - Parameter panel: The panel.
    /// - Returns: The row's index, or `nil` when no row holds it.
    func rowIndex(of panel: MainWindowPanel) -> Int? {
        rows.firstIndex { $0.panels.contains(panel) }
    }

    /// Moves a panel, when the move is allowed.
    ///
    /// Refused, leaving the layout unchanged: a target out of range, a panel
    /// moved beside itself or beside a panel no row holds, and a move beside
    /// a panel whose row is already full (panels trading places within their
    /// own row is allowed). A row the move empties is removed, and a row a
    /// panel joins or leaves goes back to an even split.
    ///
    /// - Parameters:
    ///   - panel: The panel to move.
    ///   - target: Where it lands.
    /// - Returns: Whether the layout changed.
    @discardableResult
    mutating func move(_ panel: MainWindowPanel, to target: PanelDropTarget) -> Bool {
        guard let source = rowIndex(of: panel) else { return false }
        var result = self
        switch target {
        case .newRow(let index):
            guard (0...rows.count).contains(index) else { return false }
            let removedRow = result.remove(panel, fromRow: source)
            let insertion = removedRow && source < index ? index - 1 : index
            result.rows.insert(PanelRow([panel]), at: insertion)
        case .beside(let neighbor, let edge):
            guard neighbor != panel, let destination = rowIndex(of: neighbor) else { return false }
            guard destination == source || rows[destination].panels.count < PanelRow.maximumPanels else {
                return false
            }
            result.remove(panel, fromRow: source)
            guard let row = result.rowIndex(of: neighbor),
                let position = result.rows[row].panels.firstIndex(of: neighbor)
            else { return false }
            result.rows[row].insert(panel, at: edge == .leading ? position : position + 1)
        }
        // An even split alone is not a move: the operator put the panel
        // back where it was.
        guard result.rows.map(\.panels) != rows.map(\.panels) else { return false }
        self = result
        return true
    }

    /// Moves one divider of a row, kept where every panel keeps its minimum
    /// share (``PanelRow/setDivider(_:to:)``). A row out of range is ignored.
    ///
    /// - Parameters:
    ///   - divider: The divider, leading first.
    ///   - position: Its new position, as a share of the row.
    ///   - index: The row's index.
    mutating func setDivider(_ divider: Int, to position: Double, inRow index: Int) {
        guard rows.indices.contains(index) else { return }
        rows[index].setDivider(divider, to: position)
    }

    /// Splits a row evenly. A row out of range is ignored.
    ///
    /// - Parameter index: The row's index.
    mutating func evenOut(row index: Int) {
        guard rows.indices.contains(index) else { return }
        rows[index].evenOut()
    }

    /// Takes a panel out of a row, removing the row when it empties and
    /// evening the split of a row it leaves.
    ///
    /// - Parameters:
    ///   - panel: The panel.
    ///   - index: The row that holds it.
    /// - Returns: Whether the row was removed.
    @discardableResult
    private mutating func remove(_ panel: MainWindowPanel, fromRow index: Int) -> Bool {
        rows[index].remove(panel)
        guard rows[index].panels.isEmpty else { return false }
        rows.remove(at: index)
        return true
    }
}

/// One keyboard or accessibility move of a panel in Arrange mode: arrow keys
/// move between rows and within a shared row, and Move to Own Row takes a
/// panel out of a shared row (``PanelLayout/target(for:moving:)``).
enum PanelStep: String, CaseIterable, Sendable {
    /// Above the panel's row, out of a shared row into a row of its own.
    case up

    /// Below the panel's row, out of a shared row into a row of its own.
    case down

    /// Toward the leading side: one place leading within its shared row, or
    /// beside the previous row's last panel.
    case left

    /// Toward the trailing side: one place trailing within its shared row,
    /// or beside the next row's first panel.
    case right

    /// Out of a shared row into a row of its own just below it.
    case ownRow
}

extension PanelDropTarget {
    /// The target as an event value, such as `newRow:2` or
    /// `beside:mixer:leading`, for a move's `tap` event.
    var eventValue: String {
        switch self {
        case .newRow(let index):
            "newRow:\(index)"
        case .beside(let panel, let edge):
            "beside:\(panel.rawValue):\(edge == .leading ? "leading" : "trailing")"
        }
    }
}

extension PanelLayout {
    /// Where a keyboard or accessibility step takes a panel, judged by what
    /// the window shows: rows whose panels are all hidden are stepped over,
    /// and a row counts only the panels it shows.
    ///
    /// - Parameters:
    ///   - step: The step.
    ///   - panel: The panel to move.
    ///   - columnWidth: The column's width, when a step that joins a row must
    ///     fit its panels side by side; `nil` skips that check.
    ///   - spacing: The gap between panels in a row.
    /// - Returns: The target, or `nil` when the step has nowhere to go or
    ///   the move it names is not allowed
    ///   (``allows(_:to:fittingColumnWidth:spacing:)``).
    func target(
        for step: PanelStep,
        moving panel: MainWindowPanel,
        fittingColumnWidth columnWidth: CGFloat? = nil,
        spacing: CGFloat = 0
    ) -> PanelDropTarget? {
        guard !isHidden(panel), let row = rowIndex(of: panel) else { return nil }
        let visibleRowIndices = rows.indices.filter { rows[$0].panels.contains { !isHidden($0) } }
        guard let position = visibleRowIndices.firstIndex(of: row) else { return nil }
        let shown = rows[row].panels.filter { !isHidden($0) }
        let isShared = shown.count > 1
        let place = shown.firstIndex(of: panel) ?? 0
        let previous = position > 0 ? visibleRowIndices[position - 1] : nil
        let next = position < visibleRowIndices.count - 1 ? visibleRowIndices[position + 1] : nil

        let target: PanelDropTarget?
        switch step {
        case .up:
            target = isShared ? .newRow(at: row) : previous.map { .newRow(at: $0) }
        case .down:
            target = isShared ? .newRow(at: row + 1) : next.map { .newRow(at: $0 + 1) }
        case .left:
            if isShared {
                target = place > 0 ? .beside(shown[place - 1], edge: .leading) : nil
            } else {
                target = previous.flatMap { visiblePanels(inRow: $0).last }.map { .beside($0, edge: .trailing) }
            }
        case .right:
            if isShared {
                target = place < shown.count - 1 ? .beside(shown[place + 1], edge: .trailing) : nil
            } else {
                target = next.flatMap { visiblePanels(inRow: $0).first }.map { .beside($0, edge: .leading) }
            }
        case .ownRow:
            target = isShared ? .newRow(at: row + 1) : nil
        }
        guard let target, allows(panel, to: target, fittingColumnWidth: columnWidth, spacing: spacing) else {
            return nil
        }
        return target
    }

    /// Whether a move is allowed: the layout accepts it (``move(_:to:)``),
    /// and a panel joining another panel's row fits beside it in the column,
    /// so a drop never makes a row that would only stack. Panels trading
    /// places within their own row are always allowed.
    ///
    /// - Parameters:
    ///   - panel: The panel to move.
    ///   - target: Where it would land.
    ///   - columnWidth: The column's width; `nil` skips the fit check.
    ///   - spacing: The gap between panels in a row.
    /// - Returns: Whether the move may be made.
    func allows(
        _ panel: MainWindowPanel,
        to target: PanelDropTarget,
        fittingColumnWidth columnWidth: CGFloat?,
        spacing: CGFloat
    ) -> Bool {
        var trial = self
        guard trial.move(panel, to: target) else { return false }
        guard let columnWidth, case .beside(let neighbor, _) = target, rowIndex(of: panel) != rowIndex(of: neighbor),
            let row = trial.rowIndex(of: panel)
        else { return true }
        let shown = trial.rows[row].panels.filter { !trial.isHidden($0) }
        return !PanelRow(shown).fit(inColumnWidth: columnWidth, spacing: spacing).isStacked
    }

    /// The row's panels the window shows.
    ///
    /// - Parameter index: The row's index.
    /// - Returns: Its panels that are not hidden, leading first.
    private func visiblePanels(inRow index: Int) -> [MainWindowPanel] {
        rows[index].panels.filter { !isHidden($0) }
    }
}

extension Comparable {
    /// The value limited to a range.
    ///
    /// - Parameter range: The range to keep the value in.
    /// - Returns: The value, or the nearer bound when it lies outside.
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
