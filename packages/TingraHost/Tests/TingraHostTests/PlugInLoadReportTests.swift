//
//  PlugInLoadReportTests.swift
//  TingraHost
//
//  Created by Larry Aasen on 2026-09-29.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Foundation
import Testing

@testable import TingraHost

@Suite("PlugInLoadReport")
struct PlugInLoadReportTests {
    /// A report with one entry in each shape: a compiled-in plug-in, a
    /// refused bundle carrying every optional value, and active bundles with
    /// attributions, with and without a link.
    private let report = PlugInLoadReport(
        kitVersion: "0.1.0", safeMode: false, folders: ["~/Library/Application Support/Tingra/Plug-ins"],
        plugIns: [
            PlugInLoadReport.Entry(
                id: "com.moonwink.tingra.capture", name: "Capture", version: nil, source: .compiledIn, path: nil,
                state: .active, reason: nil, message: nil, warnings: []),
            PlugInLoadReport.Entry(
                id: "com.example.alpha", name: "Alpha", version: "1.0", source: .bundle,
                path: "~/Library/Application Support/Tingra/Plug-ins/Alpha.tingraplugin", state: .refused,
                reason: "unsigned", message: "'Alpha.tingraplugin' has no valid code signature.",
                warnings: ["an embedded kit"]),
            PlugInLoadReport.Entry(
                id: "com.example.linked", name: "Linked", version: "2.0", source: .bundle,
                path: "~/Library/Application Support/Tingra/Plug-ins/Linked.tingraplugin", state: .active,
                reason: nil, message: nil, warnings: [],
                attributions: [.init(text: "Example is a trademark of Example Corp.", url: "https://example.com")]),
            PlugInLoadReport.Entry(
                id: "com.example.textOnly", name: "Text Only", version: nil, source: .bundle,
                path: "~/Library/Application Support/Tingra/Plug-ins/TextOnly.tingraplugin", state: .active,
                reason: nil, message: nil, warnings: [], attributions: [.init(text: "Uses Example.", url: nil)]),
        ])

    /// Decodes an entry from a JSON object literal.
    private func entry(_ json: String) throws -> PlugInLoadReport.Entry {
        try JSONDecoder().decode(PlugInLoadReport.Entry.self, from: Data(json.utf8))
    }

    @Test("a report round-trips through JSON unchanged")
    func roundTrips() throws {
        let data = try JSONEncoder().encode(report)

        #expect(try JSONDecoder().decode(PlugInLoadReport.self, from: data) == report)
    }

    @Test("the document's keys are the stable camelCase contract, and an absent value is written as null")
    func keysAndNulls() throws {
        let data = try JSONEncoder().encode(report)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let entries = try #require(object["plugIns"] as? [[String: Any]])

        #expect(Set(object.keys) == ["kitVersion", "safeMode", "folders", "plugIns"])
        #expect(
            Set(entries[0].keys)
                == [
                    "id", "name", "version", "source", "path", "state", "reason", "message", "warnings",
                    "attributions",
                ])
        #expect(entries[0]["path"] is NSNull)
        #expect((entries[0]["attributions"] as? [Any])?.isEmpty == true)
        #expect(entries[0]["source"] as? String == "compiledIn")
        #expect(entries[1]["state"] as? String == "refused")
    }

    @Test("each attribution is an object of text and url, and a missing link is written as null")
    func attributionKeysAndNulls() throws {
        let data = try JSONEncoder().encode(report)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let entries = try #require(object["plugIns"] as? [[String: Any]])
        let linked = try #require((entries[2]["attributions"] as? [[String: Any]])?.first)
        let textOnly = try #require((entries[3]["attributions"] as? [[String: Any]])?.first)

        #expect(Set(linked.keys) == ["text", "url"])
        #expect(linked["text"] as? String == "Example is a trademark of Example Corp.")
        #expect(linked["url"] as? String == "https://example.com")
        #expect(Set(textOnly.keys) == ["text", "url"])
        #expect(textOnly["url"] is NSNull)
    }

    @Test("an attribution missing its link decodes it as nil, and one missing its text throws keyNotFound")
    func attributionMissingKeys() throws {
        let fields = #""name":"Alpha","source":"bundle","state":"active","warnings":[]"#

        #expect(
            try entry(#"{\#(fields),"attributions":[{"text":"Uses Example."}]}"#).attributions
                == [.init(text: "Uses Example.", url: nil)])
        #expect {
            try entry(#"{\#(fields),"attributions":[{"url":"https://example.com"}]}"#)
        } throws: { error in
            guard case DecodingError.keyNotFound(let missing, _) = error else { return false }
            return missing.stringValue == "text"
        }
    }

    @Test("an entry missing an optional key decodes it as nil")
    func missingOptionalKeys() throws {
        let decoded = try entry(#"{"name":"Alpha","source":"bundle","state":"skipped","warnings":[]}"#)

        #expect(decoded.id == nil)
        #expect(decoded.version == nil)
        #expect(decoded.path == nil)
        #expect(decoded.reason == nil)
        #expect(decoded.message == nil)
        #expect(decoded.attributions.isEmpty)
    }

    @Test("an entry missing a required key throws keyNotFound", arguments: ["name", "source", "state", "warnings"])
    func missingRequiredKeyThrows(key: String) throws {
        var fields: [String: Any] = ["name": "Alpha", "source": "bundle", "state": "active", "warnings": []]
        fields[key] = nil
        let data = try JSONSerialization.data(withJSONObject: fields)

        #expect {
            try JSONDecoder().decode(PlugInLoadReport.Entry.self, from: data)
        } throws: { error in
            guard case DecodingError.keyNotFound(let missing, _) = error else { return false }
            return missing.stringValue == key
        }
    }

    @Test(
        "a report missing a top-level key throws keyNotFound",
        arguments: ["kitVersion", "safeMode", "folders", "plugIns"])
    func missingTopLevelKeyThrows(key: String) throws {
        var fields: [String: Any] = ["kitVersion": "0.1.0", "safeMode": false, "folders": [], "plugIns": []]
        fields[key] = nil
        let data = try JSONSerialization.data(withJSONObject: fields)

        #expect {
            try JSONDecoder().decode(PlugInLoadReport.self, from: data)
        } throws: { error in
            guard case DecodingError.keyNotFound(let missing, _) = error else { return false }
            return missing.stringValue == key
        }
    }

    @Test("an unknown state throws rather than guessing")
    func unknownStateThrows() {
        #expect(throws: DecodingError.self) {
            try entry(#"{"name":"Alpha","source":"bundle","state":"sleeping","warnings":[]}"#)
        }
    }

    @Test("reports are equal when every value is, and differ when one does")
    func equality() {
        let other = PlugInLoadReport(
            kitVersion: report.kitVersion, safeMode: true, folders: report.folders, plugIns: report.plugIns)

        #expect(
            report
                == PlugInLoadReport(
                    kitVersion: "0.1.0", safeMode: false, folders: report.folders, plugIns: report.plugIns))
        #expect(report != other)
        #expect(report.plugIns[0] != report.plugIns[1])
        #expect(report.plugIns[2].attributions != report.plugIns[3].attributions)
        #expect(report.plugIns[3].attributions == [.init(text: "Uses Example.", url: nil)])
    }
}
