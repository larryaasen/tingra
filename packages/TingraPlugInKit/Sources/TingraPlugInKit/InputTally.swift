//
//  InputTally.swift
//  TingraPlugInKit
//
//  Created by Larry Aasen on 2026-12-08.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

/// Where an input's picture is, in GLOSSARY.md's tally terms, as a host
/// hands it to ``Input/setTally(_:)`` (PLUGINS.md, Decision 63).
///
/// An input on both buses is ``program``: red wins over green, as on every
/// tally lamp. A separate type from ``MonitorOverlayContext/Tally``, which
/// describes a monitor's picture rather than an input's, so either can grow
/// without the other.
public enum InputTally: String, Sendable, Hashable, Codable, CaseIterable {
    /// Contributing to what viewers see: red.
    case program

    /// Contributing to the staged shot and not to program: green.
    case preview

    /// On neither bus: no lamp.
    case unlit

    /// The tally of an input that is or is not on each bus, red winning
    /// over green.
    ///
    /// - Parameters:
    ///   - isOnProgram: Whether the input contributes to program.
    ///   - isOnPreview: Whether the input contributes to the staged shot.
    public init(isOnProgram: Bool, isOnPreview: Bool) {
        if isOnProgram {
            self = .program
        } else if isOnPreview {
            self = .preview
        } else {
            self = .unlit
        }
    }
}
