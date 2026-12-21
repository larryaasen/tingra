//
//  StripRowSpacerTests.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import AppKit
import SwiftUI
import Testing

@testable import TingraApp

/// The mixer rows whose content differs between strips take one height
/// whatever they hold, so every strip is as tall as the next.
@Suite("StripRowSpacer")
@MainActor
struct StripRowSpacerTests {
    /// The height a row lays out at in a strip's width.
    private func height(of row: some View) -> CGFloat {
        NSHostingView(rootView: row.frame(width: MixerView.stripWidth).controlSize(.small)).fittingSize.height
    }

    /// A name row holding a strip's name as the mixer draws it.
    private func nameRow(_ name: String) -> some View {
        StripRowSpacer.nameRow {
            Text(verbatim: name).fontWeight(.semibold).lineLimit(2)
        }
    }

    /// A button row holding one button per symbol.
    private func buttonRow(_ symbols: [String]) -> some View {
        StripRowSpacer.buttonRow {
            HStack(spacing: 4) {
                ForEach(symbols, id: \.self) { symbol in
                    Button {
                    } label: {
                        Image(systemName: symbol)
                    }
                }
            }
        }
    }

    @Test("a name row is as tall for a one-line name as for one that wraps or truncates")
    func nameRowHeight() {
        let oneLine = height(of: nameRow("Mic"))

        #expect(oneLine > 0)
        #expect(height(of: nameRow("Ableton Live 12 Lite")) == oneLine)
        #expect(height(of: nameRow("A Very Long Audio Interface Name That Truncates")) == oneLine)
    }

    @Test("a button row is as tall with Input Settings or active effects as without")
    func buttonRowHeight() {
        let effectsOnly = height(of: buttonRow([StripRowSpacer.effectsSymbol]))

        #expect(effectsOnly > 0)
        #expect(effectsOnly == height(of: StripRowSpacer.buttons))
        #expect(
            height(of: buttonRow([StripRowSpacer.effectsSymbol, StripRowSpacer.inputSettingsSymbol])) == effectsOnly)
        #expect(height(of: buttonRow([StripRowSpacer.activeEffectsSymbol])) == effectsOnly)
    }

    @Test("the button row's stand-in is at least as tall as every button it makes room for")
    func standInCoversEveryButton() {
        let standIn = height(of: StripRowSpacer.buttons)
        for symbol in [
            StripRowSpacer.effectsSymbol, StripRowSpacer.activeEffectsSymbol, StripRowSpacer.inputSettingsSymbol,
        ] {
            let button = Button {
            } label: {
                Image(systemName: symbol)
            }
            #expect(height(of: button) <= standIn)
        }
    }
}
