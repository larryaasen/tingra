//
//  PlugInAttribution.swift
//  TingraPlugInKit
//
//  Created by Larry Aasen on 2026-12-25.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Foundation

/// A notice a plug-in asks the host to show wherever it lists the plug-in:
/// a credit, a trademark line, or a license notice that a technology the
/// plug-in uses requires a product to display (PLUGINS.md, Decision 74). A
/// plug-in returns one per technology from ``PlugIn/attributions``.
///
/// A host shows ``text`` exactly as given and never translates it, and shows
/// ``url`` as a link beside it. A host shows nothing for a text that is
/// empty or only whitespace.
public struct PlugInAttribution: Sendable, Hashable {
    /// The notice, shown verbatim. Keep it to a sentence or two.
    public let text: String

    /// A page the notice points to, shown as a link, or `nil` for none.
    public let url: URL?

    /// Creates an attribution.
    ///
    /// - Parameters:
    ///   - text: The notice, shown verbatim.
    ///   - url: A page the notice points to, or `nil` for none.
    public init(text: String, url: URL? = nil) {
        self.text = text
        self.url = url
    }
}
