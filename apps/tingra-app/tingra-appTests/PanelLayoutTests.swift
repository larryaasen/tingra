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

    @Test("a hidden preview monitor survives a round trip, a repair, and a rearrangement, and Standard shows it")
    func previewMonitorHidden() throws {
        var layout = PanelLayout.standard
        #expect(!layout.isPreviewMonitorHidden)
        layout.isPreviewMonitorHidden = true
        layout.arrange(as: .sideBySide)

        let decoded = try JSONDecoder().decode(PanelLayout.self, from: try JSONEncoder().encode(layout))

        #expect(decoded == layout)
        #expect(decoded.repaired().isPreviewMonitorHidden)
        #expect(decoded != PanelLayout(.sideBySide))
    }

    @Test("the preview monitor's key is optional, read as shown and written only while it is hidden")
    func previewMonitorKeyIsOptional() throws {
        let object = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(PanelLayout.standard))

        #expect((object as? [String: Any])?["previewMonitorHidden"] == nil)
        #expect(try !Self.decode(#"{"rows":[],"hidden":[]}"#).isPreviewMonitorHidden)
        #expect(try Self.decode(#"{"rows":[],"hidden":[],"previewMonitorHidden":true}"#).isPreviewMonitorHidden)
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
            #expect(builtIn.rows.allSatisfy { (1...PanelRow.maximumStacks).contains($0.stacks.count) })
            #expect(builtIn.rows.allSatisfy { $0.canonicalRows == [$0] })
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
        #expect(layout.rows[1].dividers == PanelRow.evenDividers(forStackCount: 3))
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
        #expect(PanelRow.evenDividers(forStackCount: 1).isEmpty)
        #expect(PanelRow.evenDividers(forStackCount: 2) == [0.5])
        #expect(PanelRow.evenDividers(forStackCount: 3) == [1.0 / 3, 2.0 / 3])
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

    // MARK: - Stacks

    /// The Tall Mixer layout's rows as stacks, the shape the stack tests
    /// compare.
    private static func stacks(_ layout: PanelLayout) -> [[[MainWindowPanel]]] {
        layout.rows.map(\.stacks)
    }

    @Test("Tall Mixer stacks Shots over Layers beside the Mixer, under Transition")
    func tallMixerRows() {
        #expect(
            Self.stacks(PanelLayout(.tallMixer)) == [[[.monitors]], [[.transition]], [[.shots, .layers], [.mixer]]])
        #expect(PanelLayout(.tallMixer).rows[2].panels == [.shots, .layers, .mixer])
    }

    @Test("a stacked row survives an encode and decode round trip with its split")
    func stackedRoundTrip() throws {
        var layout = PanelLayout(.tallMixer)
        layout.setDivider(0, to: 0.4, inRow: 2)

        let decoded = try JSONDecoder().decode(PanelLayout.self, from: try JSONEncoder().encode(layout))

        #expect(decoded == layout)
        #expect(decoded.rows[2].dividers == [0.4])
    }

    @Test("a row is stored with its stacks only when one holds more than one panel, and every panel listed")
    func stacksEncodedOnlyWhenStacked() throws {
        let object = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(PanelLayout(.tallMixer)))
        let rows = (object as? [String: Any])?["rows"] as? [[String: Any]]

        #expect(rows?[1]["stacks"] == nil)
        #expect(rows?[2]["stacks"] as? [[String]] == [["shots", "layers"], ["mixer"]])
        #expect(rows?[2]["panels"] as? [String] == ["shots", "layers", "mixer"])
    }

    @Test("a stored stack drops a panel name this build does not know, and a stack left empty")
    func stackUnknownPanelDropped() throws {
        let layout = try Self.decode(
            #"{"rows":[{"panels":["shots","clock","mixer"],"stacks":[["shots","layers"],["clock"],["mixer"]],"#
                + #""leadingFraction":0.3,"dividers":[0.3,0.6]}],"hidden":[]}"#)

        #expect(layout.rows[0].stacks == [[.shots, .layers], [.mixer]])
        #expect(layout.rows[0].dividers == [0.5])
    }

    @Test("a stack is as narrow as its widest panel allows, and its row fits by stacks")
    func stackFit() {
        let row = PanelRow(stacks: [[.shots, .layers], [.mixer]])

        #expect(PanelRow.minimumWidth(of: [.shots, .layers]) == 340)
        #expect(PanelRow.minimumWidth(of: []) == 0)
        #expect(row.fit(inColumnWidth: 852, spacing: 12) == PanelRowFit(isStacked: false, widths: [340, 500]))
        #expect(row.fit(inColumnWidth: 851, spacing: 12) == PanelRowFit(isStacked: true, widths: [851, 851]))
    }

    @Test("a row whose only stack holds several panels is those panels in rows of their own")
    func canonicalRows() {
        #expect(PanelRow(stacks: [[.shots, .layers]]).canonicalRows == [PanelRow([.shots]), PanelRow([.layers])])
        #expect(PanelRow([]).canonicalRows.isEmpty)
        #expect(PanelRow(stacks: [[.shots, .layers], [.mixer]]).canonicalRows.count == 1)
    }

    @Test("repair makes a lone stack into rows, drops a repeated panel from a stack, and keeps a valid stack")
    func repairStacks() {
        let layout = PanelLayout(rows: [
            PanelRow(stacks: [[.monitors, .transition]]),
            PanelRow(stacks: [[.shots, .layers, .monitors], [.mixer]], dividers: [0.3]),
        ])

        let repaired = layout.repaired()

        #expect(Self.stacks(repaired) == [[[.monitors]], [[.transition]], [[.shots, .layers], [.mixer]]])
        #expect(repaired.rows[2].dividers == [0.3])
        #expect(PanelLayout(.tallMixer).repaired() == PanelLayout(.tallMixer))
    }

    @Test("a hidden panel in a stack leaves the stack its width, and a hidden stack evens the row")
    func hiddenInStack() {
        var layers = PanelLayout(.tallMixer)
        layers.setDivider(0, to: 0.4, inRow: 2)
        var mixer = layers

        layers.setHidden(.layers, true)
        mixer.setHidden(.mixer, true)

        #expect(layers.visibleRows[2].stacks == [[.shots], [.mixer]])
        #expect(layers.visibleRows[2].dividers == [0.4])
        #expect(mixer.visibleRows[2].stacks == [[.shots, .layers]])
    }

    @Test("a panel stacks above a panel of a shared row, which keeps its split")
    func moveIntoStack() {
        var layout = PanelLayout(.sideBySide)
        layout.setDivider(0, to: 0.4, inRow: 2)

        let moved = layout.move(.shots, to: .stacked(.layers, edge: .top))
        #expect(moved)

        #expect(layout.isArranged(as: .tallMixer))
        #expect(layout.rows[2].dividers == [0.4])
    }

    @Test("panels trade places within a stack")
    func moveWithinStack() {
        var layout = PanelLayout(.tallMixer)

        let moved = layout.move(.shots, to: .stacked(.layers, edge: .bottom))
        #expect(moved)

        #expect(layout.rows[2].stacks == [[.layers, .shots], [.mixer]])
    }

    @Test("a panel leaving a stack for a row of its own leaves the row's split alone")
    func moveOutOfStack() {
        var layout = PanelLayout(.tallMixer)
        layout.setDivider(0, to: 0.4, inRow: 2)

        let moved = layout.move(.layers, to: .newRow(at: 3))
        #expect(moved)

        #expect(Self.stacks(layout) == [[[.monitors]], [[.transition]], [[.shots], [.mixer]], [[.layers]]])
        #expect(layout.rows[2].dividers == [0.4])
    }

    @Test("a stack left alone in its row becomes rows of its own")
    func loneStackBecomesRows() {
        var layout = PanelLayout(.tallMixer)

        let moved = layout.move(.mixer, to: .newRow(at: 0))
        #expect(moved)

        #expect(Self.arrangement(layout) == [[.mixer], [.monitors], [.transition], [.shots], [.layers]])
    }

    @Test("a panel moves out of its stack into a stack of its own beside it")
    func moveBesideOwnStack() {
        var layout = PanelLayout(.tallMixer)

        let moved = layout.move(.layers, to: .beside(.shots, edge: .leading))
        #expect(moved)

        #expect(layout.rows[2].stacks == [[.layers], [.shots], [.mixer]])
        #expect(layout.rows[2].dividers == PanelRow.evenDividers(forStackCount: 3))
    }

    @Test(
        "stacking a panel where its row would hold no other stack, or onto itself, is refused",
        arguments: [
            (BuiltInPanelLayout.standard, MainWindowPanel.layers, PanelDropTarget.stacked(.shots, edge: .bottom)),
            (.sideBySide, .transition, .stacked(.shots, edge: .bottom)),
            (.tallMixer, .mixer, .stacked(.layers, edge: .bottom)),
            (.tallMixer, .shots, .stacked(.shots, edge: .top)),
            (.tallMixer, .shots, .stacked(.layers, edge: .top)),
        ]
    )
    func refusedStacking(builtIn: BuiltInPanelLayout, panel: MainWindowPanel, target: PanelDropTarget) {
        let layout = PanelLayout(builtIn)
        var moved = layout

        let didMove = moved.move(panel, to: target)

        #expect(!didMove)
        #expect(moved == layout)
    }

    @Test("leaving a stack for a fourth stack in a full row is refused")
    func fourthStackRefused() {
        let full = PanelLayout(rows: [
            PanelRow([.monitors]), PanelRow(stacks: [[.shots, .transition], [.layers], [.mixer]]),
        ])
        var layout = full

        let moved = layout.move(.transition, to: .beside(.mixer, edge: .trailing))
        #expect(!moved)

        #expect(layout == full)
    }

    @Test("a stacked move's event value names the panel and the edge")
    func stackedEventValue() {
        #expect(PanelDropTarget.stacked(.shots, edge: .bottom).eventValue == "stacked:shots:bottom")
        #expect(PanelDropTarget.stacked(.mixer, edge: .top).eventValue == "stacked:mixer:top")
        #expect(PanelDropTarget.stacked(.mixer, edge: .top).neighbor == .mixer)
        #expect(PanelDropTarget.newRow(at: 1).neighbor == nil)
    }
}
