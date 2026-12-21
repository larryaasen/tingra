//
//  LaunchProgressView.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI

/// What the main window shows while the engine boots
/// (``EngineModel/isStarting``): a spinner naming the project being opened,
/// over both columns, in place of the sidebar's and the panels' empty
/// states.
///
/// Before the project is loaded, the window's lists say "No cameras
/// connected" and "No channels" and its monitors read "No shot staged",
/// which are true of an empty show and false of one still opening: the
/// window looked ready and empty when it was neither (Larry, 2026-12-20).
/// An opaque cover rather than dimmed panels, so nothing behind it can be
/// read as the show's state or clicked before the show is up; it fades out
/// once the project is loaded and program is running.
struct LaunchProgressView: View {
    /// The name of the project being opened.
    let projectName: String

    /// The spinner over its line of text, centered on the window's ground.
    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
            Text(
                "Opening “\(projectName)”…",
                comment: "Shown over the main window while the app starts, naming the project being opened"
            )
            .font(.title3)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .accessibilityElement(children: .combine)
    }
}
