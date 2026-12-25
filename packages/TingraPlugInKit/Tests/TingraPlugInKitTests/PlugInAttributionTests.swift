//
//  PlugInAttributionTests.swift
//  TingraPlugInKit
//
//  Created by Larry Aasen on 2026-12-25.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Foundation
import Testing

@testable import TingraPlugInKit

/// A plug-in written before plug-ins had attributions: it declares none.
private struct PlainPlugIn: PlugIn {
    let id = PlugInID(rawValue: "com.example.plain")
    let name = "Plain"

    func activate(in context: PlugInContext) async throws {}
}

/// A plug-in carrying the attributions it is given.
private struct CreditedPlugIn: PlugIn {
    let id = PlugInID(rawValue: "com.example.credited")
    let name = "Credited"
    let attributions: [PlugInAttribution]

    func activate(in context: PlugInContext) async throws {}
}

@Suite("A plug-in's attributions")
struct PlugInAttributionTests {
    @Test("a plug-in has no attributions unless it says otherwise")
    func defaultsToNone() {
        let plugIn: any PlugIn = PlainPlugIn()

        #expect(plugIn.attributions.isEmpty)
    }

    @Test("a plug-in's attribution reaches the host through the protocol, text and link unchanged")
    func carriesTextAndLink() throws {
        let url = try #require(URL(string: "https://example.com/credits"))
        let plugIn: any PlugIn = CreditedPlugIn(attributions: [
            PlugInAttribution(text: "Example® is a trademark of Example Corp.", url: url)
        ])

        #expect(plugIn.attributions.map(\.text) == ["Example® is a trademark of Example Corp."])
        #expect(plugIn.attributions.map(\.url) == [url])
    }

    @Test("an attribution may be text alone, with no link")
    func textAlone() {
        let plugIn: any PlugIn = CreditedPlugIn(attributions: [PlugInAttribution(text: "Uses Example.")])

        #expect(plugIn.attributions.map(\.text) == ["Uses Example."])
        #expect(plugIn.attributions.map(\.url) == [nil])
    }

    @Test("a plug-in may carry several attributions, kept in the order it gives them")
    func severalInOrder() {
        let plugIn: any PlugIn = CreditedPlugIn(attributions: [
            PlugInAttribution(text: "Uses Example."), PlugInAttribution(text: "Uses Another."),
        ])

        #expect(plugIn.attributions.map(\.text) == ["Uses Example.", "Uses Another."])
    }

    @Test("attributions are equal when their text and link are, and differ when either does")
    func equality() throws {
        let url = try #require(URL(string: "https://example.com"))
        let attribution = PlugInAttribution(text: "Uses Example.", url: url)

        #expect(attribution == PlugInAttribution(text: "Uses Example.", url: url))
        #expect(attribution != PlugInAttribution(text: "Uses Example."))
        #expect(attribution != PlugInAttribution(text: "Uses Another.", url: url))
    }
}
