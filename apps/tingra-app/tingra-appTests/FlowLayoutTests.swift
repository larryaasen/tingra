//
//  FlowLayoutTests.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-06.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import CoreGraphics
import Testing

@testable import TingraApp

/// The wrapping arithmetic behind the shot bank's rows (``FlowLayout``), and
/// the tile height the bank derives from its width.
@Suite("FlowLayout")
struct FlowLayoutTests {
    /// A tile of the shot bank's shape: a 16:9 picture over a caption line.
    private static let tile = CGSize(width: 160, height: 110)

    /// Arranges `count` tiles at the given width with 8-point gaps.
    private static func arrange(_ count: Int, within width: CGFloat?) -> FlowLayout.Arrangement {
        FlowLayout.arrange(Array(repeating: tile, count: count), within: width, spacing: 8, lineSpacing: 8)
    }

    @Test("tiles that fit the width sit in one row")
    func oneRow() {
        let arrangement = Self.arrange(3, within: 600)

        #expect(arrangement.frames.map(\.minX) == [0, 168, 336])
        #expect(arrangement.frames.allSatisfy { $0.minY == 0 })
        #expect(arrangement.size == CGSize(width: 496, height: 110))
    }

    @Test("a tile that would pass the width starts a new row at the leading edge")
    func wrapsOntoSecondRow() {
        // 160 + 8 + 160 + 8 + 160 = 496: two fit in 400, the third wraps.
        let arrangement = Self.arrange(4, within: 400)

        #expect(arrangement.frames.map(\.minX) == [0, 168, 0, 168])
        #expect(arrangement.frames.map(\.minY) == [0, 0, 118, 118])
        #expect(arrangement.size == CGSize(width: 328, height: 228))
    }

    @Test("a part-filled last row still counts toward the height")
    func partialLastRow() {
        let arrangement = Self.arrange(5, within: 400)

        #expect(arrangement.frames.last?.origin == CGPoint(x: 0, y: 236))
        #expect(arrangement.size.height == 346)
    }

    @Test("tiles that fill the width exactly stay on one row despite a rounding overshoot")
    func exactFitStaysOnOneRow() {
        // 3 × 160 + 2 × 8 = 496, offered a hair less.
        let arrangement = Self.arrange(3, within: 496 - 0.000_1)

        #expect(arrangement.frames.allSatisfy { $0.minY == 0 })
    }

    @Test("a tile wider than the width gets a row of its own, with no empty row before it")
    func oversizedTile() {
        let arrangement = FlowLayout.arrange(
            [CGSize(width: 500, height: 50), CGSize(width: 100, height: 50)], within: 300, spacing: 8,
            lineSpacing: 8)

        #expect(arrangement.frames.map(\.minY) == [0, 58])
        #expect(arrangement.size == CGSize(width: 500, height: 108))
    }

    @Test("with no width proposed everything sits in one row")
    func noWidthMeansOneRow() {
        #expect(Self.arrange(10, within: nil).frames.allSatisfy { $0.minY == 0 })
        #expect(Self.arrange(10, within: .infinity).frames.allSatisfy { $0.minY == 0 })
    }

    @Test("no subviews take no room")
    func empty() {
        let arrangement = Self.arrange(0, within: 400)

        #expect(arrangement.frames.isEmpty)
        #expect(arrangement.size == .zero)
    }

    @Test("the bank's tiles fit seven across a wide row")
    func sevenAcrossAWideRow() {
        let width: CGFloat = 1200
        let tileHeight = ShotBankView.tileHeight(forRowWidth: width)
        let tile = CGSize(width: tileHeight * 16 / 9, height: tileHeight)
        let arrangement = FlowLayout.arrange(
            Array(repeating: tile, count: 8), within: width, spacing: 8, lineSpacing: 8)

        #expect(arrangement.frames.prefix(7).allSatisfy { $0.minY == 0 })
        #expect(arrangement.frames.last?.minY == tileHeight + 8)
    }

    @Test("a narrow row floors the tile height and wraps four tiles onto two rows")
    func narrowRowWraps() {
        // A Shots panel beside the mixer: the floor makes 107-point tiles,
        // of which three fit across 340 points.
        let width: CGFloat = 340
        let tileHeight = ShotBankView.tileHeight(forRowWidth: width)
        let tile = CGSize(width: tileHeight * 16 / 9, height: tileHeight)
        let arrangement = FlowLayout.arrange(
            Array(repeating: tile, count: 4), within: width, spacing: 8, lineSpacing: 8)

        #expect(tileHeight == 60)
        #expect(arrangement.frames.map(\.minY) == [0, 0, 0, 68])
        #expect(arrangement.frames.allSatisfy { $0.maxX <= width })
    }
}
