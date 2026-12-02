//
//  PanelLayoutTests.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-30.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Foundation
import SwiftUI
import Testing

@testable import TingraApp

/// The main window's panel layout: its stored form, its repair, the built-in
/// layouts, hiding, and the move rules.
@Suite("PanelLayout")
struct PanelLayoutTests {
    /// A layout's rows as panel lists, the shape most expectations compare.
    private static func arrangement(_ layout: PanelLayout) -> [[MainWindowPanel]] {
        layout.rows.map(\.panels)
    }

    /// Decodes a layout from JSON text.
    private static func decode(_ json: String) throws -> PanelLayout {
        try JSONDecoder().decode(PanelLayout.self, from: Data(json.utf8))
    }

    // MARK: - Stored form

    @Test("a layout survives an encode and decode round trip")
    func roundTrip() throws {
        var layout = PanelLayout(.sideBySide)
        layout.setHidden(.mixer, true)
        layout.setDivider(0, to: 0.3, inRow: 1)

        let decoded = try JSONDecoder().decode(PanelLayout.self, from: try JSONEncoder().encode(layout))

        #expect(decoded == layout)
    }

    @Test("the hidden set is written in the panels' declared order")
    func hiddenEncodedInOrder() throws {
        let layout = PanelLayout(rows: BuiltInPanelLayout.standard.rows, hidden: [.mixer, .shots, .layers])

        let object = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(layout)) as? [String: Any]

        #expect(object?["hidden"] as? [String] == ["shots", "layers", "mixer"])
    }

    @Test(
        "decoding throws when a required key is missing",
        arguments: [
            #"{"hidden":[]}"#,
            #"{"rows":[]}"#,
            #"{"rows":[{"leadingFraction":0.5}],"hidden":[]}"#,
            #"{"rows":[{"panels":["mixer"]}],"hidden":[]}"#,
        ]
    )
    func missingKeyThrows(json: String) {
        #expect {
            try Self.decode(json)
        } throws: { error in
            guard case DecodingError.keyNotFound = error else { return false }
            return true
        }
    }

    @Test("a panel name this build does not know is dropped on decoding")
    func unknownPanelDropped() throws {
        let layout = try Self.decode(
            #"{"rows":[{"panels":["clock","mixer"],"leadingFraction":0.5}],"hidden":["clock","shots"]}"#)

        #expect(Self.arrangement(layout) == [[.mixer]])
        #expect(layout.hidden == [.shots])
    }

    @Test("layouts with the same rows and hidden set are equal, and differ otherwise")
    func equality() {
        var hidden = PanelLayout.standard
        hidden.setHidden(.layers, true)

        #expect(PanelLayout(.standard) == PanelLayout.standard)
        #expect(PanelLayout(.sideBySide) != PanelLayout.standard)
        #expect(hidden != PanelLayout.standard)
    }

    // MARK: - Repair

    @Test("a valid layout is unchanged by repair")
    func validLayoutUnchanged() {
        for builtIn in BuiltInPanelLayout.allCases {
            #expect(PanelLayout(builtIn).repaired() == PanelLayout(builtIn))
        }
    }

    @Test("repair keeps the first place a repeated panel appears")
    func duplicateRemoved() {
        let layout = PanelLayout(rows: [
            PanelRow([.monitors, .mixer]), PanelRow([.shots]), PanelRow([.mixer]), PanelRow([.transition]),
            PanelRow([.layers]),
        ])

        #expect(
            Self.arrangement(layout.repaired()) == [[.monitors, .mixer], [.shots], [.transition], [.layers]])
    }

    @Test("repair appends a missing panel in a row of its own")
    func missingPanelAppended() {
        let layout = PanelLayout(rows: [PanelRow([.shots, .monitors])])

        #expect(
            Self.arrangement(layout.repaired()) == [[.shots, .monitors], [.transition], [.layers], [.mixer]])
    }

    @Test("repair splits a row holding more than three panels and drops empty rows")
    func oversizedRowSplit() {
        let layout = PanelLayout(rows: [
            PanelRow([]), PanelRow([.monitors, .shots, .transition, .layers]), PanelRow([.mixer]),
        ])

        #expect(
            Self.arrangement(layout.repaired()) == [[.monitors, .shots, .transition], [.layers], [.mixer]])
    }

    @Test("repair keeps a valid row of three and its dividers")
    func repairKeepsTriple() {
        let layout = PanelLayout(rows: [
            PanelRow([.monitors]), PanelRow([.shots, .transition, .layers], dividers: [0.2, 0.6]), PanelRow([.mixer]),
        ])

        #expect(layout.repaired() == layout)
    }

    @Test("a row clamps its dividers, and repair shows a panel that cannot be hidden")
    func repairClampsAndShows() {
        let layout = PanelLayout(
            rows: [PanelRow([.monitors, .shots], dividers: [0.9]), PanelRow([.transition], dividers: [0])]
                + [PanelRow([.layers]), PanelRow([.mixer])],
            hidden: [.monitors, .mixer]
        )

        let repaired = layout.repaired()

        #expect(repaired.rows.map(\.dividers) == [[0.75], [], [], []])
        #expect(repaired.hidden == [.mixer])
    }

    // MARK: - Built-in layouts

    @Test("every built-in layout holds every panel exactly once, within the most a row holds")
    func builtInsValid() {
        for builtIn in BuiltInPanelLayout.allCases {
            let panels = builtIn.rows.flatMap(\.panels)
            #expect(
                panels.sorted { $0.rawValue < $1.rawValue }
                    == MainWindowPanel.allCases.sorted {
                        $0.rawValue < $1.rawValue
                    })
            #expect(builtIn.rows.allSatisfy { (1...PanelRow.maximumPanels).contains($0.panels.count) })
        }
    }

    @Test("choosing a built-in layout keeps hidden panels hidden and is the one marked")
    func arrangeKeepsHidden() {
        var layout = PanelLayout.standard
        layout.setHidden(.shots, true)

        layout.arrange(as: .mixerFocus)

        #expect(layout.isArranged(as: .mixerFocus))
        #expect(!layout.isArranged(as: .standard))
        #expect(layout.hidden == [.shots])
    }

    @Test("a changed split still counts as the built-in layout")
    func splitIgnoredByMark() {
        var layout = PanelLayout(.sideBySide)

        layout.setDivider(0, to: 0.6, inRow: 1)

        #expect(layout.isArranged(as: .sideBySide))
    }

    // MARK: - Hiding

    @Test("a hidden panel keeps its place and comes back where it was")
    func hiddenKeepsPlace() {
        var layout = PanelLayout(.sideBySide)

        layout.setHidden(.transition, true)
        #expect(layout.visibleRows.map(\.panels) == [[.monitors], [.shots], [.layers, .mixer]])

        layout.setHidden(.transition, false)
        #expect(layout.visibleRows.map(\.panels) == [[.monitors], [.shots, .transition], [.layers, .mixer]])
    }

    @Test("a row whose panels are all hidden is not drawn")
    func emptyVisibleRowSkipped() {
        var layout = PanelLayout.standard

        layout.setHidden(.layers, true)

        #expect(layout.visibleRows.map(\.panels) == [[.monitors], [.shots], [.transition], [.mixer]])
        #expect(Self.arrangement(layout) == Self.arrangement(.standard))
    }

    @Test("the monitors cannot be hidden")
    func monitorsStayShown() {
        var layout = PanelLayout.standard

        layout.setHidden(.monitors, true)

        #expect(!layout.isHidden(.monitors))
        #expect(MainWindowPanel.allCases.filter { !$0.isHideable } == [.monitors])
    }

    // MARK: - Moves

    @Test("a panel moves into a row of its own between two rows")
    func moveIntoGap() {
        var layout = PanelLayout.standard

        let moved = layout.move(.mixer, to: .newRow(at: 1))
        #expect(moved)

        #expect(Self.arrangement(layout) == [[.monitors], [.mixer], [.shots], [.transition], [.layers]])
    }

    @Test("a panel moved down accounts for the row it leaves")
    func moveDownPastOwnRow() {
        var layout = PanelLayout.standard

        let moved = layout.move(.shots, to: .newRow(at: 4))
        #expect(moved)

        #expect(Self.arrangement(layout) == [[.monitors], [.transition], [.layers], [.shots], [.mixer]])
    }

    @Test("a panel moves beside a single panel on either side")
    func moveBeside() {
        var leading = PanelLayout.standard
        var trailing = PanelLayout.standard

        let leadingMoved = leading.move(.mixer, to: .beside(.layers, edge: .leading))
        #expect(leadingMoved)
        let trailingMoved = trailing.move(.mixer, to: .beside(.layers, edge: .trailing))
        #expect(trailingMoved)

        #expect(Self.arrangement(leading) == [[.monitors], [.shots], [.transition], [.mixer, .layers]])
        #expect(Self.arrangement(trailing) == [[.monitors], [.shots], [.transition], [.layers, .mixer]])
    }

    @Test("a move beside a panel in a full row of three is refused")
    func moveBesideFullRowRefused() {
        let full = PanelLayout(rows: [
            PanelRow([.monitors]), PanelRow([.shots, .transition, .layers]), PanelRow([.mixer]),
        ])
        var layout = full

        let moved = layout.move(.mixer, to: .beside(.layers, edge: .trailing))
        #expect(!moved)

        #expect(layout == full)
    }

    @Test("a third panel joins a pair, and the row splits evenly in thirds")
    func thirdPanelJoins() {
        var layout = PanelLayout(.sideBySide)
        layout.setDivider(0, to: 0.7, inRow: 2)

        let moved = layout.move(.monitors, to: .beside(.layers, edge: .trailing))
        #expect(moved)

        #expect(Self.arrangement(layout) == [[.shots, .transition], [.layers, .monitors, .mixer]])
        #expect(layout.rows[1].dividers == PanelRow.evenDividers(forPanelCount: 3))
    }

    @Test("the panels of a row of three trade places")
    func tripleReorders() {
        var layout = PanelLayout(rows: [
            PanelRow([.monitors]), PanelRow([.shots, .transition, .layers]), PanelRow([.mixer]),
        ])

        let moved = layout.move(.shots, to: .beside(.layers, edge: .trailing))
        #expect(moved)

        #expect(layout.rows[1].panels == [.transition, .layers, .shots])
    }

    @Test("the two panels of a pair can trade sides")
    func pairSwaps() {
        var layout = PanelLayout(.sideBySide)

        let moved = layout.move(.mixer, to: .beside(.layers, edge: .leading))
        #expect(moved)

        #expect(Self.arrangement(layout) == [[.monitors], [.shots, .transition], [.mixer, .layers]])
    }

    @Test("moving the only panel out of a row removes the row")
    func emptiedRowRemoved() {
        var layout = PanelLayout.standard

        let moved = layout.move(.transition, to: .beside(.shots, edge: .trailing))
        #expect(moved)

        #expect(Self.arrangement(layout) == [[.monitors], [.shots, .transition], [.layers], [.mixer]])
    }

    @Test("a panel leaving a pair evens the split of the row it leaves and the row it joins")
    func moveEvensSplits() {
        var layout = PanelLayout(.sideBySide)
        layout.setDivider(0, to: 0.3, inRow: 1)
        layout.setDivider(0, to: 0.7, inRow: 2)

        let moved = layout.move(.transition, to: .beside(.monitors, edge: .trailing))
        #expect(moved)

        #expect(Self.arrangement(layout) == [[.monitors, .transition], [.shots], [.layers, .mixer]])
        #expect(layout.rows.map(\.dividers) == [[0.5], [], [0.7]])
    }

    @Test(
        "a move that changes nothing, or has nowhere to go, is refused",
        arguments: [
            PanelDropTarget.newRow(at: 1),
            .newRow(at: 2),
            .newRow(at: -1),
            .newRow(at: 6),
            .beside(.shots, edge: .leading),
        ]
    )
    func noOpMovesRefused(target: PanelDropTarget) {
        var layout = PanelLayout.standard

        let moved = layout.move(.shots, to: target)
        #expect(!moved)

        #expect(layout == .standard)
    }

    @Test("a pair's split is clamped to a quarter and three quarters, and a missing row is ignored")
    func splitClamped() {
        var layout = PanelLayout(.sideBySide)

        layout.setDivider(0, to: 0.1, inRow: 1)
        layout.setDivider(0, to: 0.95, inRow: 2)
        layout.setDivider(0, to: 0.4, inRow: 9)
        layout.setDivider(3, to: 0.4, inRow: 1)

        #expect(layout.rows.map(\.dividers) == [[], [0.25], [0.75]])
    }

    @Test("in a row of three, each divider keeps every panel at least a sixth")
    func tripleDividersClamped() {
        var row = PanelRow([.shots, .transition, .layers])

        row.setDivider(0, to: 0.05)
        row.setDivider(1, to: 0.2)

        let sixth = 1.0 / 6
        #expect(row.dividers[0] == sixth)
        #expect(abs(row.dividers[1] - 2 * sixth) < 1e-12)
        #expect(PanelRow([.shots, .layers, .mixer], dividers: [0.9, 0.1]).dividers.allSatisfy { $0 < 1 })
    }

    @Test("an even split is halves for a pair and thirds for three")
    func evenDividers() {
        #expect(PanelRow.evenDividers(forPanelCount: 1).isEmpty)
        #expect(PanelRow.evenDividers(forPanelCount: 2) == [0.5])
        #expect(PanelRow.evenDividers(forPanelCount: 3) == [1.0 / 3, 2.0 / 3])
        #expect(PanelRow([.layers, .mixer], dividers: [0.2, 0.4]).dividers == [0.5])
    }

    @Test("a row stored before rows held three reads its one split from leadingFraction")
    func decodesLegacyRow() throws {
        let layout = try Self.decode(
            #"{"rows":[{"panels":["layers","mixer"],"leadingFraction":0.3}],"hidden":[]}"#)

        #expect(layout.rows[0].dividers == [0.3])
    }

    @Test("a row is stored with its first divider under leadingFraction too")
    func encodesLeadingFraction() throws {
        let layout = PanelLayout(rows: [PanelRow([.shots, .transition, .layers], dividers: [0.25, 0.6])])

        let object = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(layout)) as? [String: Any]
        let row = (object?["rows"] as? [[String: Any]])?.first

        #expect(row?["leadingFraction"] as? Double == 0.25)
        #expect(row?["dividers"] as? [Double] == [0.25, 0.6])
    }

    // MARK: - Fit

    @Test("a single panel takes the whole column")
    func singleFit() {
        #expect(
            PanelRow([.mixer]).fit(inColumnWidth: 800, spacing: 12) == PanelRowFit(isStacked: false, widths: [800]))
    }

    @Test("a pair splits the column less the gap at its leading fraction")
    func pairFit() {
        let even = PanelRow([.layers, .mixer]).fit(inColumnWidth: 1212, spacing: 12)
        let quarter = PanelRow([.shots, .mixer], dividers: [0.25]).fit(inColumnWidth: 1212, spacing: 12)

        #expect(even == PanelRowFit(isStacked: false, widths: [600, 600]))
        #expect(quarter == PanelRowFit(isStacked: false, widths: [300, 900]))
    }

    @Test("a split gives way so each panel of a pair keeps its minimum width")
    func splitYieldsToMinimums() {
        let narrowLeading = PanelRow([.layers, .mixer], dividers: [0.25]).fit(inColumnWidth: 1012, spacing: 12)
        let narrowTrailing = PanelRow([.layers, .mixer], dividers: [0.75]).fit(inColumnWidth: 1012, spacing: 12)

        #expect(narrowLeading.widths == [340, 660])
        #expect(narrowTrailing.widths == [500, 500])
    }

    @Test("a pair stacks when the column cannot hold both minimums, and pairs again when it can")
    func pairStacks() {
        let row = PanelRow([.layers, .mixer])

        #expect(row.fit(inColumnWidth: 851, spacing: 12) == PanelRowFit(isStacked: true, widths: [851, 851]))
        #expect(row.fit(inColumnWidth: 852, spacing: 12) == PanelRowFit(isStacked: false, widths: [340, 500]))
    }

    @Test("every panel's minimum width leaves Monitors usable alone in the narrowest window")
    func minimumsFitAlone() {
        // The window's narrowest content column: 640 points less the
        // column's padding on both sides.
        let narrowestColumn: CGFloat = 600
        #expect(MainWindowPanel.allCases.allSatisfy { $0.minimumWidth <= narrowestColumn })
    }

    @Test("three panels split the column less both gaps at their dividers")
    func tripleFit() {
        let row = PanelRow([.shots, .layers, .mixer], dividers: [0.25, 0.5])

        let fit = row.fit(inColumnWidth: 2024, spacing: 12)

        #expect(fit == PanelRowFit(isStacked: false, widths: [500, 500, 1000]))
    }

    @Test("in a row of three, dividers give way so every panel keeps its minimum width")
    func tripleYieldsToMinimums() {
        let row = PanelRow([.shots, .transition, .layers], dividers: [1.0 / 6, 2.0 / 6])

        let fit = row.fit(inColumnWidth: 1224, spacing: 12)

        #expect(fit.widths == [300, 520, 380])
    }

    @Test("a row of three stacks whole when the column cannot hold all three minimums")
    func tripleStacks() {
        let row = PanelRow([.shots, .transition, .layers])

        #expect(row.fit(inColumnWidth: 1183, spacing: 12) == PanelRowFit(isStacked: true, widths: [1183, 1183, 1183]))
        #expect(!row.fit(inColumnWidth: 1184, spacing: 12).isStacked)
    }

    @Test("a divider's range in a row keeps both neighbors at their minimum widths")
    func dividerRangeByWidth() {
        let row = PanelRow([.shots, .transition, .layers])

        let first = row.dividerRange(at: 0, availableWidth: 1500)
        let second = row.dividerRange(at: 1, availableWidth: 1500)

        #expect(abs(first.lowerBound - 300.0 / 1500) < 1e-12)
        #expect(abs(first.upperBound - (2.0 / 3 - 520.0 / 1500)) < 1e-12)
        #expect(abs(second.lowerBound - (1.0 / 3 + 520.0 / 1500)) < 1e-12)
        #expect(abs(second.upperBound - (1 - 340.0 / 1500)) < 1e-12)
    }
}
