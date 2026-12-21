//
//  StagedShotCue.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraComposition

/// The Monitors panel's **green cue** while the preview monitor is hidden: the
/// name of the staged shot, beside the panel's title, so an operator still
/// sees what Take would put on air and which shot the layer editor changes.
/// ``TakeToProgramCue``'s shape in the staged tally's colour, with the bus in
/// words so it does not rest on telling red from green.
struct StagedShotCue: View {
    /// The staged shot's name.
    let name: String

    /// The cue: the staged shot's name in a green capsule.
    var body: some View {
        Text("Preview: \(name)", comment: "Cue naming the staged shot while the preview monitor is hidden")
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .truncationMode(.tail)
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            // No taller than the title, so the monitor below never shifts as
            // the cue comes and goes.
            .padding(.vertical, 1)
            .background(MultiviewTile.Tally.staged.badgeTint, in: .capsule)
            .help(
                Text(
                    "This shot is staged on preview. Choose View > Show Preview Monitor to see it.",
                    comment: "Tooltip on the cue naming the staged shot while the preview monitor is hidden"
                )
            )
    }

    /// The staged shot no monitor shows while the preview monitor is hidden:
    /// the one on preview, unless program already shows it.
    ///
    /// - Parameters:
    ///   - staged: The shot staged on preview, if any.
    ///   - onProgram: The id of the shot on program, if any.
    /// - Returns: The shot to name, or `nil` for none.
    static func unseenShot(staged: Shot?, onProgram: ShotID?) -> Shot? {
        guard let staged, staged.id != onProgram else { return nil }
        return staged
    }
}
