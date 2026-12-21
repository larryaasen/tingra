//
//  LaunchProgressTests.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Foundation
import Testing

@testable import TingraApp

/// What the window shows while the engine boots, and which project it names.
@MainActor
@Suite("Launch progress")
struct LaunchProgressTests {
    /// The default project document, for the fallbacks.
    private static let defaultURL = URL(filePath: "/Users/operator/Library/Tingra/Project 1.tingra")

    /// The project the operator last had open.
    private static let lastURL = URL(filePath: "/Users/operator/Shows/Friday.tingra")

    @Test("a model that has not booted is starting, so the window shows the project opening")
    func freshModelIsStarting() throws {
        let suite = "LaunchProgressTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = EngineModel(
            monitor: SilentMonitor(),
            snapshotPreferences: SnapshotPreferences(defaults: defaults),
            recordingPreferences: RecordingPreferences(defaults: defaults))

        #expect(model.isStarting)
    }

    @Test("the window names the last project while it opens, when its file is still there")
    func namesTheLastProject() {
        let url = EngineModel.expectedProjectURL(last: Self.lastURL, defaultURL: Self.defaultURL) { _ in true }
        #expect(url == Self.lastURL)
    }

    @Test("a last project whose file is gone, or none at all, names the default project")
    func fallsBackToTheDefault() {
        #expect(
            EngineModel.expectedProjectURL(last: Self.lastURL, defaultURL: Self.defaultURL) { _ in false }
                == Self.defaultURL)
        #expect(EngineModel.expectedProjectURL(last: nil, defaultURL: Self.defaultURL) { _ in true } == Self.defaultURL)
    }
}
