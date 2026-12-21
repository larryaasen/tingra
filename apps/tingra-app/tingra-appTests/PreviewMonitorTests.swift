//
//  PreviewMonitorTests.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import CoreGraphics
import Testing
import TingraComposition

@testable import TingraApp

/// What the Monitors panel does while the preview monitor is hidden: how
/// large program is drawn, and when the header names the staged shot.
@Suite("Hidden preview monitor")
@MainActor
struct PreviewMonitorTests {
    @Test("program alone fills the panel's width when the window is tall enough")
    func fillsTheWidth() {
        let size = ContentView.programAloneSize(forContentWidth: 800, windowHeight: 1000)

        #expect(size == CGSize(width: 800, height: 450))
    }

    @Test("program alone stops at its share of a short window's height, keeping 16:9")
    func stopsAtTheHeightShare() {
        let size = ContentView.programAloneSize(forContentWidth: 1600, windowHeight: 900)

        #expect(abs(size.height - 540) < 0.001)
        #expect(abs(size.width - 960) < 0.001)
    }

    @Test("program alone is never smaller than it is beside preview", arguments: [200.0, 600, 1600])
    func neverSmallerThanPaired(width: Double) {
        let size = ContentView.programAloneSize(forContentWidth: width, windowHeight: 100)

        #expect(size.height == ContentView.monitorsHeight(forContentWidth: width))
        #expect(size.width <= width)
    }

    @Test("the cue names a staged shot unless program already shows it")
    func cueNamesTheUnseenShot() {
        let shot = Shot(id: ShotID(rawValue: "wide"), name: "Wide", layers: [])

        #expect(StagedShotCue.unseenShot(staged: shot, onProgram: ShotID(rawValue: "close")) == shot)
        #expect(StagedShotCue.unseenShot(staged: shot, onProgram: nil) == shot)
        #expect(StagedShotCue.unseenShot(staged: shot, onProgram: shot.id) == nil)
        #expect(StagedShotCue.unseenShot(staged: nil, onProgram: shot.id) == nil)
    }
}
