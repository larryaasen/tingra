//
//  ShotSizeSliderTests.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import CoreGraphics
import Testing

@testable import TingraApp

@MainActor
@Suite("ShotSizeSlider")
struct ShotSizeSliderTests {
    /// A Shots panel paired beside the mixer, where a count of tiles a row
    /// floored every size to the same tiles.
    private static let narrowRow: CGFloat = 330

    /// 16:9 pictures.
    private static let aspectRatio: CGFloat = 16 / 9

    @Test("in a narrow panel every slider height draws a different tile")
    func narrowPanelsStillResize() {
        let small = ShotBankView.tileHeight(forRowWidth: Self.narrowRow, chosen: 50, aspectRatio: Self.aspectRatio)
        let large = ShotBankView.tileHeight(forRowWidth: Self.narrowRow, chosen: 150, aspectRatio: Self.aspectRatio)
        #expect(small == 50)
        #expect(large == 150)
    }

    @Test("a chosen height never outgrows one tile across the row")
    func chosenHeightFitsTheRow() {
        let largest = ShotBankView.largestChosenHeight(forRowWidth: Self.narrowRow, aspectRatio: Self.aspectRatio)
        #expect(largest == Self.narrowRow / Self.aspectRatio)
        #expect(
            ShotBankView.tileHeight(forRowWidth: Self.narrowRow, chosen: 270, aspectRatio: Self.aspectRatio)
                == largest)
    }

    @Test("a chosen height below the range is drawn at its smallest")
    func chosenHeightHasAFloor() {
        #expect(
            ShotBankView.tileHeight(forRowWidth: 1000, chosen: 10, aspectRatio: Self.aspectRatio)
                == ShotBankView.chosenHeightRange.lowerBound)
    }

    @Test("until a height is chosen, the tiles take their size from the row's width as before")
    func unchosenFollowsTheWidth() {
        #expect(
            ShotBankView.tileHeight(forRowWidth: 1000, chosen: nil, aspectRatio: Self.aspectRatio)
                == ShotBankView.tileHeight(forRowWidth: 1000))
    }

    @Test("the slider runs from the smallest height to the largest that fits, and is never empty")
    func sliderRange() {
        let largest = ShotBankView.largestChosenHeight(forRowWidth: Self.narrowRow, aspectRatio: Self.aspectRatio)
        let heights = ShotSizeSlider.heights(upTo: largest)
        #expect(heights.lowerBound == Double(ShotBankView.chosenHeightRange.lowerBound))
        #expect(heights.upperBound == Double(largest))
        #expect(ShotSizeSlider.heights(upTo: 10).upperBound == heights.lowerBound)
    }
}
