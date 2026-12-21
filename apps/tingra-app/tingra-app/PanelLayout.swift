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
/// three **stacks** side by side (ARCHITECTURE.md, "Main window panels").
///
/// A stack is one panel, or several one above the next at the stack's width,
/// so short panels can sit together beside a tall one: Shots over Layers
/// beside the Mixer. Where the stacks meet is kept as **dividers**: each
/// one's position across the row, as a share of the width left after the
/// gaps, leading first. A pair has one, a row of three has two. Every stack
/// keeps at least half an even share (``minimumShare(forStackCount:)``),
/// which for a pair is the 25–75 % range a split view allows.
struct PanelRow: Codable, Equatable, Sendable {
    /// The most stacks a row holds. Three fit side by side only in a wide
    /// window; a row whose stacks' minimum widths do not fit stacks whole
    /// instead (``fit(inColumnWidth:spacing:)``).
    static let maximumStacks = 3

    /// The row's stacks, leading first, each one's panels top first. Never
    /// holds an empty stack.
    private(set) var stacks: [[MainWindowPanel]]

    /// Where the stacks meet, as shares of the row's width, leading first:
    /// always one fewer than the stacks, ascending, and leaving every stack
    /// its minimum share.
    private(set) var dividers: [Double]

    /// The row's panels, leading stack first and each stack top first.
    var panels: [MainWindowPanel] {
        stacks.flatMap { $0 }
    }

    /// The keys a stored row is written under. `panels` lists every panel
    /// and `stacks` groups them, written only when a stack holds more than
    /// one panel, so a row without one is stored as before and a build that
    /// knows no stacks reads a stacked row as panels side by side.
    /// `leadingFraction` is the first divider, the only one a row had when a
    /// row held two panels; `dividers`, all of them, is optional, so a row
    /// stored then still opens.
    private enum CodingKeys: String, CodingKey {
        case panels
        case stacks
        case leadingFraction
        case dividers
    }

    /// Creates a row of panels side by side, each a stack of its own.
    ///
    /// - Parameters:
    ///   - panels: The row's panels, leading first.
    ///   - dividers: Where they meet; `nil`, or a list of the wrong length,
    ///     gives an even split. Positions are kept within the minimum shares.
    init(_ panels: [MainWindowPanel], dividers: [Double]? = nil) {
        self.init(stacks: panels.map { [$0] }, dividers: dividers)
    }

    /// Creates a row of stacks.
    ///
    /// - Parameters:
    ///   - stacks: The row's stacks, leading first, each one's panels top
    ///     first. Empty stacks are left out.
    ///   - dividers: Where the stacks meet; `nil`, or a list of the wrong
    ///     length, gives an even split. Positions are kept within the
    ///     minimum shares.
    init(stacks: [[MainWindowPanel]], dividers: [Double]? = nil) {
        self.stacks = stacks.filter { !$0.isEmpty }
        self.dividers = Self.normalized(dividers, stackCount: self.stacks.count)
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
        guard let stackNames = try container.decodeIfPresent([[String]].self, forKey: .stacks) else {
            self.init(names.compactMap(MainWindowPanel.init(rawValue:)), dividers: stored)
            return
        }
        self.init(stacks: stackNames.map { $0.compactMap(MainWindowPanel.init(rawValue:)) }, dividers: stored)
    }

    /// Encodes the row with its first divider under `leadingFraction` as
    /// well, so a build that knows only that key still reads a pair, and its
    /// stacks only when one holds more than one panel.
    ///
    /// - Parameter encoder: The encoder to write to.
    /// - Throws: `EncodingError` when the encoder refuses a value.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(panels.map(\.rawValue), forKey: .panels)
        if stacks.contains(where: { $0.count > 1 }) {
            try container.encode(stacks.map { $0.map(\.rawValue) }, forKey: .stacks)
        }
        try container.encode(dividers.first ?? 0.5, forKey: .leadingFraction)
        try container.encode(dividers, forKey: .dividers)
    }

    /// The narrowest a stack may be drawn: its widest panel's minimum.
    ///
    /// - Parameter stack: The stack's panels.
    /// - Returns: The stack's minimum width.
    static func minimumWidth(of stack: [MainWindowPanel]) -> CGFloat {
        stack.map(\.minimumWidth).max() ?? 0
    }

    /// The smallest share of the row a stack may have: half of an even
    /// share, so a pair splits within 25–75 % and no stack of three is under
    /// a sixth.
    ///
    /// - Parameter count: The number of stacks in the row.
    /// - Returns: The minimum share.
    static func minimumShare(forStackCount count: Int) -> Double {
        count > 0 ? 1 / Double(count * 2) : 1
    }

    /// The dividers of an even split.
    ///
    /// - Parameter count: The number of stacks in the row.
    /// - Returns: One divider fewer than the stacks, evenly spaced.
    static func evenDividers(forStackCount count: Int) -> [Double] {
        guard count > 1 else { return [] }
        return (1..<count).map { Double($0) / Double(count) }
    }

    /// Dividers made valid for a row: even when missing or the wrong length,
    /// otherwise each moved as little as needed to leave every stack its
    /// minimum share.
    ///
    /// - Parameters:
    ///   - dividers: The dividers asked for.
    ///   - count: The number of stacks in the row.
    /// - Returns: Valid dividers.
    private static func normalized(_ dividers: [Double]?, stackCount count: Int) -> [Double] {
        guard let dividers, dividers.count == count - 1, dividers.allSatisfy(\.isFinite) else {
            return evenDividers(forStackCount: count)
        }
        let share = minimumShare(forStackCount: count)
        var result: [Double] = []
        for (index, divider) in dividers.enumerated() {
            let lower = (result.last ?? 0) + share
            let upper = 1 - share * Double(count - 1 - index)
            result.append(divider.clamped(to: lower...max(lower, upper)))
        }
        return result
    }

    /// Moves one divider, keeping it where every stack keeps its minimum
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
        dividers = Self.evenDividers(forStackCount: stacks.count)
    }

    /// The index of the stack holding the panel.
    ///
    /// - Parameter panel: The panel.
    /// - Returns: The stack's index, or `nil` when the row does not hold it.
    func stackIndex(of panel: MainWindowPanel) -> Int? {
        stacks.firstIndex { $0.contains(panel) }
    }

    /// Puts a panel into the row as a stack of its own, which splits the
    /// row evenly again.
    ///
    /// - Parameters:
    ///   - panel: The panel.
    ///   - index: The new stack's place, leading first.
    mutating func insertStack(_ panel: MainWindowPanel, at index: Int) {
        stacks.insert([panel], at: index)
        evenOut()
    }

    /// Puts a panel into one of the row's stacks. The stacks keep their
    /// widths, since the row has as many as before.
    ///
    /// - Parameters:
    ///   - panel: The panel.
    ///   - stack: The stack's index.
    ///   - place: The panel's place in the stack, top first.
    mutating func insert(_ panel: MainWindowPanel, intoStack stack: Int, at place: Int) {
        guard stacks.indices.contains(stack) else { return }
        stacks[stack].insert(panel, at: min(max(place, 0), stacks[stack].count))
    }

    /// Takes a panel out of the row. A stack it empties is removed, which
    /// splits the rest evenly again; a stack that keeps other panels keeps
    /// its width.
    ///
    /// - Parameter panel: The panel.
    mutating func remove(_ panel: MainWindowPanel) {
        guard let index = stackIndex(of: panel) else { return }
        stacks[index].removeAll { $0 == panel }
        guard stacks[index].isEmpty else { return }
        stacks.remove(at: index)
        evenOut()
    }

    /// The row in its one stored form: a row whose only stack holds several
    /// panels draws exactly as those panels in rows of their own, so it
    /// becomes those rows, and an empty row becomes none. Any other row is
    /// returned as it is.
    var canonicalRows: [PanelRow] {
        guard stacks.count == 1 else { return stacks.isEmpty ? [] : [self] }
        return stacks[0].map { PanelRow([$0]) }
    }

    /// Where one divider may sit by the minimum shares alone: between its
    /// neighbors (or the row's edges), each side keeping a minimum share.
    ///
    /// - Parameter index: The divider, leading first.
    /// - Returns: Its allowed positions.
    func dividerRange(at index: Int) -> ClosedRange<Double> {
        let share = Self.minimumShare(forStackCount: stacks.count)
        let lower = (index > 0 ? dividers[index - 1] : 0) + share
        let upper = (index < dividers.count - 1 ? dividers[index + 1] : 1) - share
        return lower...max(lower, upper)
    }

    /// Where one divider may sit in a row of the given width: within the
    /// minimum shares (``dividerRange(at:)``), and where the stacks on both
    /// sides keep their minimum widths. The split's handle is held to this,
    /// so it never moves past where the panels can follow it.
    ///
    /// - Parameters:
    ///   - index: The divider, leading first.
    ///   - available: The row's width less its gaps.
    /// - Returns: Its allowed positions, as shares of the row.
    func dividerRange(at index: Int, availableWidth available: CGFloat) -> ClosedRange<Double> {
        let byShare = dividerRange(at: index)
        guard available > 0, stacks.indices.contains(index + 1) else { return byShare }
        let previous = index > 0 ? dividers[index - 1] : 0
        let next = index < dividers.count - 1 ? dividers[index + 1] : 1
        let lower = max(byShare.lowerBound, previous + Double(Self.minimumWidth(of: stacks[index]) / available))
        let upper = min(byShare.upperBound, next - Double(Self.minimumWidth(of: stacks[index + 1]) / available))
        return lower <= upper ? lower...upper : byShare
    }

    /// How the row is laid out in a column of the given width.
    ///
    /// A single stack takes the whole column. Two or three split the column
    /// less the gaps between them at their dividers, each divider moved as
    /// little as needed to give every stack its minimum width
    /// (``minimumWidth(of:)``). When the column cannot hold all the
    /// minimums, the whole row **stacks**, each panel at full width, one
    /// above the next, until the window widens again. The stored dividers are
    /// untouched either way.
    ///
    /// - Parameters:
    ///   - columnWidth: The width of the window's column of panels.
    ///   - spacing: The gap between two stacks in a row.
    /// - Returns: The row's fit.
    func fit(inColumnWidth columnWidth: CGFloat, spacing: CGFloat) -> PanelRowFit {
        guard stacks.count > 1 else {
            return PanelRowFit(isStacked: false, widths: stacks.map { _ in columnWidth })
        }
        let available = columnWidth - spacing * CGFloat(stacks.count - 1)
        let minimums = stacks.map(Self.minimumWidth(of:))
        guard minimums.reduce(0, +) <= available else {
            return PanelRowFit(isStacked: true, widths: stacks.map { _ in columnWidth })
        }
        // Each divider in points, held so the stack before it and every
        // stack after it keep their minimums.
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
    /// column cannot hold its stacks side by side.
    let isStacked: Bool

    /// Each stack's width, leading (or upper) first.
    let widths: [CGFloat]
}

/// Where a moved panel lands.
enum PanelDropTarget: Equatable, Sendable {
    /// A row of its own, inserted before the row at this index (the row
    /// count appends).
    case newRow(at: Int)

    /// Beside another panel, on the given side of it, in that panel's row:
    /// a stack of its own next to the stack holding that panel.
    case beside(MainWindowPanel, edge: HorizontalEdge)

    /// Above or below another panel, in the stack holding it.
    case stacked(MainWindowPanel, edge: VerticalEdge)

    /// The panel the target is placed against, if any.
    var neighbor: MainWindowPanel? {
        switch self {
        case .newRow: nil
        case .beside(let panel, _), .stacked(let panel, _): panel
        }
    }
}

/// The layouts the View menu's Panel Layout submenu offers.
enum BuiltInPanelLayout: String, CaseIterable, Sendable {
    /// One panel per row, in the order the window has always had.
    case standard

    /// The short panels paired: Shots beside Transition, Layers beside Mixer.
    case sideBySide

    /// The mixer on a full-width row of its own, Transition beside Layers.
    case mixerFocus

    /// The mixer at full height beside Shots stacked over Layers, under
    /// Transition.
    case tallMixer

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
        case .tallMixer:
            [PanelRow([.monitors]), PanelRow([.transition]), PanelRow(stacks: [[.shots, .layers], [.mixer]])]
        }
    }
}

/// How the main window's panels are arranged: a column of rows, each holding
/// one panel or up to three stacks side by side, and the set of panels the
/// operator hid.
///
/// Every rule lives here rather than in a view, so it is tested without one
/// (ARCHITECTURE.md, "Main window panels"): every panel appears exactly once,
/// a row holds at most ``PanelRow/maximumStacks``, a row's only stack holds
/// one panel (``PanelRow/canonicalRows``), a hidden panel keeps its place so
/// showing it brings it back where it was, and every stack of a shared row
/// keeps its minimum share (``PanelRow/minimumShare(forStackCount:)``). Kept
/// per Mac by ``WindowLayoutPreferences``; window layout with no engine
/// meaning, so it lives in the app.
struct PanelLayout: Codable, Equatable, Sendable {
    /// The rows, top to bottom, hidden panels included.
    var rows: [PanelRow]

    /// The panels the operator hid. Never holds a panel that cannot be
    /// hidden.
    var hidden: Set<MainWindowPanel>

    /// Whether the operator hid the preview monitor, leaving the Monitors
    /// panel's width to program. Preview itself keeps running: shots are
    /// staged and edited on it as before.
    var isPreviewMonitorHidden: Bool

    /// The keys a stored layout is written under.
    private enum CodingKeys: String, CodingKey {
        case rows
        case hidden
        case isPreviewMonitorHidden = "previewMonitorHidden"
    }

    /// The Standard layout with nothing hidden: what a fresh install shows.
    static let standard = PanelLayout(BuiltInPanelLayout.standard)

    /// Creates a layout.
    ///
    /// - Parameters:
    ///   - rows: The rows, top to bottom.
    ///   - hidden: The panels the operator hid.
    ///   - isPreviewMonitorHidden: Whether the operator hid the preview
    ///     monitor.
    init(rows: [PanelRow], hidden: Set<MainWindowPanel> = [], isPreviewMonitorHidden: Bool = false) {
        self.rows = rows
        self.hidden = hidden
        self.isPreviewMonitorHidden = isPreviewMonitorHidden
    }

    /// Creates a built-in layout with nothing hidden.
    ///
    /// - Parameter builtIn: The built-in layout.
    init(_ builtIn: BuiltInPanelLayout) {
        self.init(rows: builtIn.rows)
    }

    /// Decodes a stored layout, dropping any hidden panel name this build does
    /// not know. The rows drop theirs (``PanelRow/init(from:)``); call
    /// ``repaired()`` on the result before showing it. A layout stored
    /// without the preview monitor's key shows it.
    ///
    /// - Parameter decoder: The decoder to read from.
    /// - Throws: `DecodingError` when a key is missing or has the wrong type.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        rows = try container.decode([PanelRow].self, forKey: .rows)
        let names = try container.decode([String].self, forKey: .hidden)
        hidden = Set(names.compactMap(MainWindowPanel.init(rawValue:)))
        isPreviewMonitorHidden = try container.decodeIfPresent(Bool.self, forKey: .isPreviewMonitorHidden) ?? false
    }

    /// Encodes the layout, writing the hidden set in the panels' declared
    /// order so the stored value is the same for the same layout, and the
    /// preview monitor's key only while it is hidden.
    ///
    /// - Parameter encoder: The encoder to write to.
    /// - Throws: `EncodingError` when the encoder refuses a value.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rows, forKey: .rows)
        let ordered = MainWindowPanel.allCases.filter(hidden.contains)
        try container.encode(ordered.map(\.rawValue), forKey: .hidden)
        if isPreviewMonitorHidden {
            try container.encode(true, forKey: .isPreviewMonitorHidden)
        }
    }

    /// The rows the window draws: hidden panels left out, and a stack or a
    /// row left empty by them skipped. A pair with one panel hidden draws the
    /// other at full width; a row missing a whole stack splits the rest
    /// evenly, and its stored dividers wait for the panel to come back. A
    /// stack that only loses a panel keeps its width, the rest of it taking
    /// the room.
    var visibleRows: [PanelRow] {
        rows.compactMap { row in
            let shown = visibleStacks(of: row)
            guard !shown.isEmpty else { return nil }
            guard shown != row.stacks else { return row }
            return PanelRow(stacks: shown, dividers: shown.count == row.stacks.count ? row.dividers : nil)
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
        rows.map(\.stacks) == builtIn.rows.map(\.stacks)
    }

    /// Rearranges the panels as a built-in layout, keeping hidden panels and
    /// a hidden preview monitor hidden.
    ///
    /// - Parameter builtIn: The built-in layout.
    mutating func arrange(as builtIn: BuiltInPanelLayout) {
        rows = builtIn.rows
    }

    /// The layout made valid: unknown and repeated panels
    /// dropped (the first place a panel appears wins), rows over the maximum
    /// stacks split into rows of their own, a row's only stack of several
    /// panels made into rows (``PanelRow/canonicalRows``), empty stacks and
    /// rows removed, any missing panel appended in a row of its own, and an
    /// unhideable panel shown. A layout stored by an older or newer build
    /// goes through this before the window draws it.
    ///
    /// - Returns: The repaired layout; the same layout when it was valid.
    func repaired() -> PanelLayout {
        var seen: Set<MainWindowPanel> = []
        var repairedRows: [PanelRow] = []
        for row in rows {
            let stacks = row.stacks.map { $0.filter { seen.insert($0).inserted } }.filter { !$0.isEmpty }
            guard stacks != row.stacks || stacks.count > PanelRow.maximumStacks else {
                repairedRows += row.canonicalRows
                continue
            }
            // A row that keeps as many stacks keeps its split.
            let dividers = stacks.count == row.stacks.count ? row.dividers : nil
            var start = 0
            while start < stacks.count {
                let end = min(start + PanelRow.maximumStacks, stacks.count)
                repairedRows += PanelRow(stacks: Array(stacks[start..<end]), dividers: dividers).canonicalRows
                start = end
            }
        }
        for panel in MainWindowPanel.allCases where !seen.contains(panel) {
            repairedRows.append(PanelRow([panel]))
        }
        return PanelLayout(
            rows: repairedRows, hidden: hidden.filter(\.isHideable), isPreviewMonitorHidden: isPreviewMonitorHidden)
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
    /// moved beside or onto itself or a panel no row holds, a move that
    /// leaves a row with more than ``PanelRow/maximumStacks`` (panels trading
    /// places within their own row is allowed), and a move into a stack
    /// whose row would hold no other stack, which is only rows of their own
    /// (``PanelRow/canonicalRows``). A stack or row the move empties is
    /// removed, a row that gains or loses a stack goes back to an even
    /// split, and a row whose stacks stay as many keeps its split.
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
            guard neighbor != panel, rowIndex(of: neighbor) != nil else { return false }
            result.remove(panel, fromRow: source)
            guard let row = result.rowIndex(of: neighbor), let stack = result.rows[row].stackIndex(of: neighbor)
            else { return false }
            result.rows[row].insertStack(panel, at: edge == .leading ? stack : stack + 1)
        case .stacked(let neighbor, let edge):
            guard neighbor != panel, rowIndex(of: neighbor) != nil else { return false }
            result.remove(panel, fromRow: source)
            guard let row = result.rowIndex(of: neighbor), let stack = result.rows[row].stackIndex(of: neighbor),
                let place = result.rows[row].stacks[stack].firstIndex(of: neighbor),
                result.rows[row].stacks.count > 1
            else { return false }
            result.rows[row].insert(panel, intoStack: stack, at: edge == .top ? place : place + 1)
        }
        guard result.rows.allSatisfy({ $0.stacks.count <= PanelRow.maximumStacks }) else { return false }
        result.rows = result.rows.flatMap(\.canonicalRows)
        // An even split alone is not a move: the operator put the panel
        // back where it was.
        guard result.rows.map(\.stacks) != rows.map(\.stacks) else { return false }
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
    /// evening the split of a row that loses a stack.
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
/// move within a stack, between rows, and within a shared row; Option-arrow
/// keys stack a panel with its neighbor; and Move to Own Row takes a panel
/// out of a shared row (``PanelLayout/target(for:moving:)``).
enum PanelStep: String, CaseIterable, Sendable {
    /// One place up its stack, or above the panel's row, out of a shared row
    /// into a row of its own.
    case up

    /// One place down its stack, or below the panel's row, out of a shared
    /// row into a row of its own.
    case down

    /// Toward the leading side: out of its stack into a stack of its own
    /// just leading it, one place leading within its shared row, or beside
    /// the previous row's last panel.
    case left

    /// Toward the trailing side: out of its stack into a stack of its own
    /// just trailing it, one place trailing within its shared row, or beside
    /// the next row's first panel.
    case right

    /// Into the stack leading its own in a shared row, at the bottom.
    case stackLeft

    /// Into the stack trailing its own in a shared row, at the bottom.
    case stackRight

    /// Out of a shared row into a row of its own just below it.
    case ownRow
}

extension PanelDropTarget {
    /// The target as an event value, such as `newRow:2`,
    /// `beside:mixer:leading`, or `stacked:shots:bottom`, for a move's `tap`
    /// event.
    var eventValue: String {
        switch self {
        case .newRow(let index):
            "newRow:\(index)"
        case .beside(let panel, let edge):
            "beside:\(panel.rawValue):\(edge == .leading ? "leading" : "trailing")"
        case .stacked(let panel, let edge):
            "stacked:\(panel.rawValue):\(edge == .top ? "top" : "bottom")"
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
        let shownStacks = visibleStacks(of: rows[row])
        guard let stackIndex = shownStacks.firstIndex(where: { $0.contains(panel) }) else { return nil }
        let stack = shownStacks[stackIndex]
        let place = stack.firstIndex(of: panel) ?? 0
        let isShared = shownStacks.count > 1 || stack.count > 1
        let stackmate = stack.first { $0 != panel }
        let previous = position > 0 ? visibleRowIndices[position - 1] : nil
        let next = position < visibleRowIndices.count - 1 ? visibleRowIndices[position + 1] : nil

        let target: PanelDropTarget?
        switch step {
        case .up:
            if place > 0 {
                target = .stacked(stack[place - 1], edge: .top)
            } else {
                target = isShared ? .newRow(at: row) : previous.map { .newRow(at: $0) }
            }
        case .down:
            if place < stack.count - 1 {
                target = .stacked(stack[place + 1], edge: .bottom)
            } else {
                target = isShared ? .newRow(at: row + 1) : next.map { .newRow(at: $0 + 1) }
            }
        case .left:
            if let stackmate {
                target = .beside(stackmate, edge: .leading)
            } else if isShared {
                target = stackIndex > 0 ? .beside(shownStacks[stackIndex - 1][0], edge: .leading) : nil
            } else {
                target = previous.flatMap { visibleStacks(of: rows[$0]).last?.first }.map {
                    .beside($0, edge: .trailing)
                }
            }
        case .right:
            if let stackmate {
                target = .beside(stackmate, edge: .trailing)
            } else if isShared {
                target =
                    stackIndex < shownStacks.count - 1 ? .beside(shownStacks[stackIndex + 1][0], edge: .trailing) : nil
            } else {
                target = next.flatMap { visibleStacks(of: rows[$0]).first?.first }.map {
                    .beside($0, edge: .leading)
                }
            }
        case .stackLeft:
            target = stackIndex > 0 ? shownStacks[stackIndex - 1].last.map { .stacked($0, edge: .bottom) } : nil
        case .stackRight:
            target =
                stackIndex < shownStacks.count - 1
                ? shownStacks[stackIndex + 1].last.map { .stacked($0, edge: .bottom) } : nil
        case .ownRow:
            target = isShared ? .newRow(at: row + 1) : nil
        }
        guard let target, allows(panel, to: target, fittingColumnWidth: columnWidth, spacing: spacing) else {
            return nil
        }
        return target
    }

    /// Whether a move is allowed: the layout accepts it (``move(_:to:)``),
    /// and a panel joining another row, or making its own row one stack
    /// wider, still lets that row's stacks fit side by side in the column,
    /// so a drop never makes a row that would only stack. Panels trading
    /// places within their own row, or joining a stack there, are always
    /// allowed, since the row needs no more width than before.
    ///
    /// - Parameters:
    ///   - panel: The panel to move.
    ///   - target: Where it would land.
    ///   - columnWidth: The column's width; `nil` skips the fit check.
    ///   - spacing: The gap between stacks in a row.
    /// - Returns: Whether the move may be made.
    func allows(
        _ panel: MainWindowPanel,
        to target: PanelDropTarget,
        fittingColumnWidth columnWidth: CGFloat?,
        spacing: CGFloat
    ) -> Bool {
        var trial = self
        guard trial.move(panel, to: target) else { return false }
        guard let columnWidth, let neighbor = target.neighbor, let destination = rowIndex(of: neighbor),
            let row = trial.rowIndex(of: panel)
        else { return true }
        let isWithinRow = rowIndex(of: panel) == destination
        guard !isWithinRow || trial.rows[row].stacks.count > rows[destination].stacks.count else { return true }
        let shown = trial.visibleStacks(of: trial.rows[row])
        return !PanelRow(stacks: shown).fit(inColumnWidth: columnWidth, spacing: spacing).isStacked
    }

    /// The row's stacks as the window shows them: hidden panels left out,
    /// and a stack they empty skipped.
    ///
    /// - Parameter row: The row.
    /// - Returns: Its stacks of panels that are not hidden, leading first.
    private func visibleStacks(of row: PanelRow) -> [[MainWindowPanel]] {
        row.stacks.map { $0.filter { !isHidden($0) } }.filter { !$0.isEmpty }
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
