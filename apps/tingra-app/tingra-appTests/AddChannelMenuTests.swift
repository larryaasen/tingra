//
//  AddChannelMenuTests.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-18.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Testing
import TingraPlugInKit

@testable import TingraApp

/// The mixer's Add Channel menu groups: which audio inputs each lists, so
/// no input the mixer can take is missing from the menu.
@Suite("AddChannelMenu groups")
@MainActor
struct AddChannelMenuTests {
    /// A discovered audio input, as the model's lists carry it.
    private static func choice(_ id: String, _ name: String, _ kind: InputKind) -> EngineModel.InputChoice {
        EngineModel.InputChoice(id: InputID(rawValue: id), name: name, kind: kind)
    }

    /// One audio input of every kind that produces sound, in the model's
    /// listing order.
    private static var available: [EngineModel.InputChoice] {
        [
            choice("mic", "MacBook Pro Microphone", .microphone),
            choice("feed", "STUDIO (Tingra Test Bars)", .network),
            choice("tone", "440 Hz Tone", .generator),
            choice("app", "Music Maker", .application),
            choice("clip", "Interview.mov", .media),
        ]
    }

    @Test("a network feed is listed under Network")
    func networkFeedIsListedUnderNetwork() {
        let network = AddChannelMenu.ChannelGroup.network.inputs(from: Self.available)

        #expect(network.map(\.id.rawValue) == ["feed"])
    }

    @Test("the groups run in the sidebar's order, with Network after Media")
    func groupsRunInSidebarOrder() {
        #expect(AddChannelMenu.ChannelGroup.allCases == [.audioInputs, .audioGenerators, .media, .network])
    }

    @Test("Audio Inputs lists the microphones and the applications, as the sidebar's section does")
    func audioInputsListMicrophonesAndApplications() {
        let inputs = AddChannelMenu.ChannelGroup.audioInputs.inputs(from: Self.available)

        #expect(inputs.map(\.id.rawValue) == ["mic", "app"])
    }

    @Test("every audio input is listed in exactly one group")
    func everyAudioInputIsInExactlyOneGroup() {
        for input in Self.available {
            let groups = AddChannelMenu.ChannelGroup.allCases.filter { group in
                group.inputs(from: Self.available).contains(input)
            }
            #expect(groups.count == 1, "\(input.kind) is in \(groups.count) groups")
        }
    }

    @Test("every input kind belongs to at most one group")
    func groupKindsAreDisjoint() {
        for kind in InputKind.allCases {
            let groups = AddChannelMenu.ChannelGroup.allCases.filter { $0.kinds.contains(kind) }
            #expect(groups.count <= 1, "\(kind) is in \(groups.count) groups")
        }
    }

    @Test("a group keeps the model's order")
    func groupKeepsModelOrder() {
        let available = [
            Self.choice("feed-b", "B", .network),
            Self.choice("feed-a", "A", .network),
        ]

        #expect(AddChannelMenu.ChannelGroup.network.inputs(from: available).map(\.id.rawValue) == ["feed-b", "feed-a"])
    }

    @Test("a group with nothing of its kinds lists nothing")
    func emptyGroupListsNothing() {
        #expect(AddChannelMenu.ChannelGroup.network.inputs(from: []).isEmpty)
        #expect(
            AddChannelMenu.ChannelGroup.network.inputs(from: [Self.choice("mic", "Mic", .microphone)]).isEmpty)
    }
}
