//
//  MixerView.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-07-12.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import AppKit
import SwiftUI
import TingraAudio
import TingraEventBus
import TingraPlugInKit

/// The mixer panel: one channel strip per audio input the operator added to
/// the mixer, each a **column** laid out as a console strip —
/// the name, the Effects button, the pan slider, the peak-hold readout, the
/// fader standing beside the meter, the level readout, and the mute at the
/// foot, with **Audio Follows Video** and **Remove from Mixer** in the
/// strip's context menu (GLOSSARY.md, "Mixer", "Channel strip", "Fader",
/// "Audio follows video"; ARCHITECTURE.md, "The console mixer", "Audio
/// follows video"). Every strip mixes into the program audio the
/// stream carries, and muting a strip also stops its device so the
/// microphone indicator stays honest (ARCHITECTURE.md, "The audio mixer").
/// Strip settings persist in the active preset; a strip whose device is
/// absent stays on the panel, marked not connected, its settings editable
/// and kept for the device's return (ARCHITECTURE.md, "Per-strip routing").
///
/// **The mixer holds what the show uses, not what is connected**
/// (ARCHITECTURE.md, "Per-strip routing", the amendment of 2026-11-07). A
/// discovered input is not a strip until the operator adds it — through the
/// plus button beside the heading (``AddChannelMenu``), or by dropping a
/// sidebar audio row on the strips — and a strip's context menu takes it off
/// again with **Remove from Mixer**.
///
/// The panel is leading-aligned and only as wide as its content. The strips
/// sit side by side, each on a panel of its own, with the master strip right
/// after them on the same rows, so every meter and mute lines up; a show
/// with more strips than fit grows the panel sideways into a horizontal
/// scroll rather than taller, the master staying beside it, outside the
/// scroll. Every meter stands
/// beside its decibel scale (``MeterScale``). The monitor — the operator's
/// own listening, not a mix bus — sits in the heading row
/// (``monitorControls``), with the Solo badge that shows while any strip's
/// **solo** has the monitor playing only the soloed strips, pre-fader
/// (GLOSSARY.md, "Solo"; ARCHITECTURE.md, "Solo").
/// Under overlay scrollers the strips leave room at their foot for the
/// scroller, which would otherwise be drawn over the mutes while they
/// scroll (``scrollerClearance(for:)``).
///
/// Faders read in decibels through ``FaderScale`` while the engine and the
/// document keep linear gain. Level and pan edits apply live, tick by tick,
/// like the layer sliders; each control reports its own `tap` event right
/// where it executes — the mute, the solo, and the Audio Follows Video menu
/// toggle on flip, the sliders at drag end
/// (EVENTS.md, "The `tap` convention"). A double-click returns a fader to
/// unity and the pan slider to center, the macOS convention for a control
/// with a meaningful default, each reporting its own reset `tap`.
struct MixerView: View {
    /// The engine model whose strips the panel edits.
    @Bindable var model: EngineModel

    /// The strip whose effect chain popover is open, if any — view-local
    /// session state, like any other popover presentation.
    @State private var chainStripID: InputID?

    /// The strip whose Input Settings popover is open, if any — the same
    /// view-local presentation state, one popover at a time.
    @State private var settingsStripID: InputID?

    /// The system's scroller style, followed as it changes — a mouse
    /// plugged in, or the Show scroll bars setting — since it decides
    /// whether the strips leave room under them for the scroller.
    @State private var scrollerStyle = NSScroller.preferredScrollerStyle

    /// Whether a dragged input is over the strips, drawing the drop
    /// highlight — view-local, like any drag feedback.
    @State private var isDropTargeted = false

    /// The display's points-to-pixels scale, which sizes the strip panels'
    /// outline to one device pixel on any display.
    @Environment(\.displayScale) private var displayScale

    /// A strip panel's outline width: one device pixel.
    private var panelOutlineWidth: CGFloat { 1 / displayScale }

    /// A strip column's width in points: enough for a fader beside a meter,
    /// a short pan slider, and a truncating name.
    static let stripWidth: CGFloat = 92

    /// How far a strip's widest row (the pan slider) stays in from its
    /// panel's edges.
    static let stripInset: CGFloat = 6

    /// The width of the line between the strips and the master strip, in
    /// points: twice a divider's, for a clearer separation.
    static let masterSeparatorWidth: CGFloat = 2

    /// The corner radius of a strip's panel.
    static let panelCornerRadius: CGFloat = 8

    /// The panel body: the heading row — the Add Channel menu, then the
    /// monitor controls (``monitorControls``) — over the strips with the
    /// master strip right after them behind a separating line (or a placeholder
    /// saying how to add a channel).
    ///
    /// The whole panel is **leading-aligned and only as wide as its
    /// content**, so the master stands beside the last strip rather than at
    /// the window's far edge, and the room beside the mixer stays free for
    /// another section (Larry, 2026-11-29). Only when the strips outgrow the
    /// width offered do they scroll sideways, with the master still pinned
    /// beside them (``strips``).
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("Mixer", comment: "Section heading over the audio channel strips")
                    .font(.headline)
                AddChannelMenu(model: model)

                monitorControls
                    .padding(.leading, 16)
            }

            HStack(alignment: .top, spacing: 8) {
                if model.mixerStrips.isEmpty {
                    Text(
                        "No channels. Add an audio input with the + button, or drag one here from the sidebar.",
                        comment: "Mixer placeholder when no audio input has been added to the mixer"
                    )
                    .foregroundStyle(.secondary)
                    .frame(width: Self.stripWidth * 3, alignment: .leading)
                } else {
                    strips
                }

                masterStrip
                    .padding(.leading, Self.masterSeparatorWidth + 8)
                    // The line between the strips and the master: twice a
                    // divider's weight, so the master reads as apart from
                    // the channels, and drawn on the master's leading edge
                    // so it is exactly as tall as the strip panels.
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(.separator)
                            .frame(width: Self.masterSeparatorWidth)
                    }
            }
            // Inside the window's scroll view the height offered is
            // unbounded, so the row sizes to its content.
            .fixedSize(horizontal: false, vertical: true)
            // A sidebar audio row dropped here adds its strip. Anything else
            // a row can carry — a camera, a display — has no sound, so it
            // adds nothing and the drop is refused.
            .dropDestination(for: DraggedInput.self) { items, _ in
                addStrips(for: items)
            } isTargeted: {
                isDropTargeted = $0
            }
            .background {
                if isDropTargeted {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(.tint, lineWidth: 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task {
            // Made before the style is read, so a change in between is not
            // missed.
            let changes = NotificationCenter.default.notifications(
                named: NSScroller.preferredScrollerStyleDidChangeNotification)
            scrollerStyle = NSScroller.preferredScrollerStyle
            for await _ in changes {
                scrollerStyle = NSScroller.preferredScrollerStyle
            }
        }
    }

    /// The strips side by side, at their own width while the panel has room
    /// for them, and otherwise in a horizontal scroll view taking the width
    /// that is left. `ViewThatFits` picks between the two, so a few strips
    /// never stretch into an empty scroll view and many never push the
    /// master out of the window.
    private var strips: some View {
        ViewThatFits(in: .horizontal) {
            stripRow

            ScrollView(.horizontal) {
                stripRow
                    .padding(.bottom, Self.scrollerClearance(for: scrollerStyle))
            }
        }
    }

    /// One column per strip, in panel order.
    private var stripRow: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(model.mixerStrips) { strip in
                stripColumn(strip)
            }
        }
    }

    /// Adds a strip for each dropped input that is an audio input not yet on
    /// the mixer, reporting the drop's `tap` first.
    ///
    /// - Parameter items: The dropped inputs.
    /// - Returns: Whether any strip was added — false refuses the drop.
    private func addStrips(for items: [DraggedInput]) -> Bool {
        let addable = items.map(\.id).filter { id in model.audioInputsOffMixer.contains { $0.id == id } }
        guard !addable.isEmpty else { return false }
        model.eventBus.tap(
            "mixerAddChannel.drop",
            domain: .audio,
            params: ["ids": .string(addable.map(\.rawValue).joined(separator: ","))]
        )
        for id in addable {
            model.addStrip(for: id)
        }
        return true
    }

    /// The room the strips leave under them for the scroll view's scroller.
    /// An overlay scroller is drawn over the foot of the content while it
    /// scrolls — the mutes, on this panel — so the strips leave its
    /// thickness free and the scroller runs under the buttons; a legacy
    /// scroller has its own row below the content, so they leave nothing.
    /// The thickness is AppKit's for a regular-size scroller, the size the
    /// panel's scroll view draws.
    ///
    /// - Parameter style: The system's scroller style.
    /// - Returns: The room to leave, in points.
    static func scrollerClearance(for style: NSScroller.Style) -> CGFloat {
        guard style != .legacy else { return 0 }
        return NSScroller.scrollerWidth(for: .regular, scrollerStyle: style)
    }

    /// The master strip, pinned at the mixer panel's trailing edge
    /// (GLOSSARY.md, "Master"): the **post-fader** stereo master meter under
    /// its peak-hold readout — the program mix as the stream and the
    /// recording receive it — over the **master mute**, which takes the
    /// program's sound off air while its picture keeps going (GLOSSARY.md,
    /// "Master mute"); the meter, being post-mute, drops to the floor with it.
    ///
    /// It is laid out on the **same rows as a channel strip**, its empty rows
    /// held open by hidden stand-ins (``StripRowSpacer``), so its readout,
    /// meter, and mute line up with every strip's across the panel.
    ///
    /// **There is deliberately no master fader**: the engine has no master
    /// gain of the operator's — the mute is a latch, not a level — and the
    /// monitor level, now in the heading row (``monitorControls``), is not
    /// one: it scales only what the operator hears, never the program mix,
    /// the stream, or the recording (ARCHITECTURE.md, "The monitor path";
    /// DONE.md, "Does the recorded mix need a master fader?").
    private var masterStrip: some View {
        VStack(spacing: 8) {
            groupHeading(symbol: "waveform", Text("Master", comment: "Label of the mixer's master strip"))
                .lineLimit(2, reservesSpace: true)

            StripRowSpacer.buttons
            StripRowSpacer.pan

            PeakReadout(displayLink: model.meterDisplayLink, subject: .master, eventBus: model.eventBus)

            HStack(spacing: 4) {
                MasterMeter(displayLink: model.meterDisplayLink)
                MeterScale()
            }

            StripRowSpacer.readout

            Toggle(isOn: masterMuteBinding) {
                MuteLabel(isMuted: model.isMasterMuted)
            }
            .toggleStyle(.button)
            .tint(.orange)
            .help(
                Text(
                    "Mute the program's sound: the stream, the recording, and the monitor go silent while the picture keeps going",
                    comment: "Help tag on the master mute toggle")
            )
            .accessibilityLabel(Text("Master mute", comment: "Accessibility label of the master mute toggle"))
        }
        .frame(width: Self.stripWidth)
        .padding(.vertical, 8)
        .background(.fill.tertiary, in: .rect(cornerRadius: Self.panelCornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Self.panelCornerRadius)
                .strokeBorder(.separator, lineWidth: panelOutlineWidth)
        }
        .controlSize(.small)
    }

    /// The monitor controls, at the trailing end of the mixer's heading row:
    /// the operator's own listening path, kept out of the row of strips
    /// because it is not a mix bus and must never read as part of the
    /// program (ARCHITECTURE.md, "The monitor path").
    ///
    /// Left to right: the **Solo** badge while any strip is soloed (its
    /// space held while it is hidden, so nothing shifts), the
    /// headphones lamp, the device picker (dimmed while solo overrides what
    /// it monitors), the monitor level lying flat and read in decibels, the
    /// level's readout, and the monitor mute — the control room cut, keeping
    /// device and level while silencing playback. The level tops out at
    /// unity (``FaderScale/monitor``): the playback gain clamps at 1, and a
    /// slider whose last quarter did nothing would lie.
    private var monitorControls: some View {
        let isSoloing = !model.soloedStrips.isEmpty
        let isLit = model.isMonitoring && !model.isMonitorMuted
        return HStack(spacing: 6) {
            // Always laid out and only shown while soloing, so its space is
            // held when it is hidden and the controls after it never shift
            // as a solo comes and goes.
            Text("Solo", comment: "Badge in the mixer heading while a strip is soloed to the monitor")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(.tint, in: .rect(cornerRadius: 4))
                .help(
                    Text(
                        "The monitor plays only the soloed channels. The program is unchanged.",
                        comment: "Help tag on the mixer's Solo badge")
                )
                .opacity(isSoloing ? 1 : 0)
                .accessibilityHidden(!isSoloing)

            Image(systemName: isLit ? "headphones" : "headphones.slash")
                .foregroundStyle(isSoloing ? AnyShapeStyle(.tint) : AnyShapeStyle(isLit ? .primary : .secondary))
                .accessibilityHidden(true)

            Picker(selection: monitorDeviceBinding) {
                Text("No monitoring", comment: "Monitor device picker entry for monitoring nothing")
                    .tag(String?.none)
                // A selection with no matching tag is undefined behaviour in
                // SwiftUI, and this picker has two ways to reach one: the
                // device list fills asynchronously while the selection is
                // restored synchronously at launch, and a chosen device can
                // be unplugged while the app deliberately keeps it selected.
                // So the absent device gets its own entry rather than the
                // selection being silently dropped — the dormant channel
                // strip, one control over.
                if let uid = dormantMonitorDeviceUID {
                    Text(
                        "\(model.monitorDeviceName ?? uid) (Not connected)",
                        comment: "Picker entry for a selected device that is not currently connected"
                    )
                    .tag(String?.some(uid))
                }
                ForEach(model.monitorDevices) { device in
                    Text(device.name).tag(String?.some(device.uid))
                }
            } label: {
                Text("Monitor", comment: "Label of the master strip's monitor device picker")
            }
            .labelsHidden()
            .frame(width: 150)
            // Dimmed, not disabled, while solo is on: the device still plays
            // the solo bus, and the operator may still change it.
            .opacity(isSoloing ? 0.6 : 1)
            .help(Text("Monitor", comment: "Label of the master strip's monitor device picker"))
            .accessibilityLabel(
                Text("Monitor", comment: "Label of the master strip's monitor device picker"))

            MixerSlider(
                value: monitorLevelBinding,
                in: 0...1,
                axis: .horizontal,
                label: String(
                    localized: "Monitor level",
                    comment: "Accessibility label of the master strip's monitor level slider"),
                onDoubleClick: {
                    model.eventBus.tap("monitorLevel.reset", domain: .audio)
                    Task { await model.setMonitorLevel(1) }
                }
            ) { editing in
                guard !editing else { return }
                model.eventBus.tap(
                    "monitorLevel.slider",
                    domain: .audio,
                    // Three decimal places: the gain's full precision
                    // (0.08256329203882862) is noise in a log line.
                    params: ["value": .double((model.monitorLevel * 1000).rounded() / 1000)]
                )
            }
            .frame(width: 90)
            .disabled(model.monitorDeviceUID == nil)

            levelReadout(gain: model.monitorLevel, dimmed: model.isMonitorMuted)
                .frame(minWidth: 56, alignment: .trailing)

            Toggle(isOn: monitorMuteBinding) {
                MuteLabel(isMuted: model.isMonitorMuted)
            }
            .toggleStyle(.button)
            .tint(.orange)
            .disabled(model.monitorDeviceUID == nil)
            .help(Text("Mute the monitor", comment: "Help tag on the monitor mute toggle"))
            .accessibilityLabel(Text("Monitor mute", comment: "Accessibility label of the monitor mute toggle"))
        }
        .controlSize(.small)
    }

    /// A heading naming a strip's group: a secondary symbol beside the name.
    ///
    /// Aligned on the **first text baseline**, not centered: the master's
    /// heading reserves two lines like a strip's name, so the strips' rows
    /// below line up, and a centered symbol would sit between those lines
    /// rather than beside the name on the first.
    private func groupHeading(symbol: String, _ title: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)

            title.fontWeight(.semibold)
        }
    }

    /// A fader's readout: the gain in decibels to one decimal with an
    /// explicit sign, or `−∞` at silence (``FaderScale/readout(forGain:)``).
    /// `dimmed` draws it tertiary — the monitor's while muted.
    private func levelReadout(gain: Double, dimmed: Bool) -> some View {
        Group {
            if let figure = FaderScale.readout(forGain: gain) {
                Text("\(figure) dB", comment: "A fader's readout: its gain in decibels")
            } else {
                Text("−∞ dB", comment: "A fader's readout at silence")
            }
        }
        .foregroundStyle(dimmed ? .tertiary : .secondary)
        .monospacedDigit()
    }

    /// The selected monitor device's UID when the device list does not
    /// currently contain it, or nil when the selection resolves (or there is
    /// none) — what the picker needs its own entry for.
    private var dormantMonitorDeviceUID: String? {
        guard let uid = model.monitorDeviceUID else { return nil }
        return model.monitorDevices.contains { $0.uid == uid } ? nil : uid
    }

    /// A binding to the monitored device, reporting the picker's `tap` before
    /// the model opens or closes the output path.
    private var monitorDeviceBinding: Binding<String?> {
        Binding {
            model.monitorDeviceUID
        } set: { newValue in
            model.eventBus.tap(
                "monitorDevice.picker",
                domain: .audio,
                params: ["device": .string(newValue ?? "none")]
            )
            Task { await model.setMonitorDevice(newValue) }
        }
    }

    /// A binding to the master mute, reporting the toggle's `tap` before the
    /// model takes the program's sound off air or puts it back.
    private var masterMuteBinding: Binding<Bool> {
        Binding {
            model.isMasterMuted
        } set: { newValue in
            model.eventBus.tap(
                "masterMute.toggle",
                domain: .audio,
                params: ["muted": .bool(newValue)]
            )
            model.setMasterMuted(newValue)
        }
    }

    /// A binding to the monitor mute — the control room cut — reporting the
    /// toggle's `tap` before the model silences or restores playback. The
    /// same control as a strip's mute, one group over, so it reads the same.
    private var monitorMuteBinding: Binding<Bool> {
        Binding {
            model.isMonitorMuted
        } set: { newValue in
            model.eventBus.tap(
                "monitorMute.toggle",
                domain: .audio,
                params: ["muted": .bool(newValue)]
            )
            Task { await model.setMonitorMuted(newValue) }
        }
    }

    /// A binding to the monitor fader's position on ``FaderScale/monitor``,
    /// applying the gain it stands for as it drags. Gesture-rate, so the
    /// slider's drag-end `tap` carries the observability.
    private var monitorLevelBinding: Binding<Double> {
        Binding {
            FaderScale.monitor.position(forGain: model.monitorLevel)
        } set: { newValue in
            let gain = FaderScale.monitor.gain(forPosition: newValue)
            Task { await model.setMonitorLevel(gain) }
        }
    }

    /// One channel strip's column, top to bottom: the name, the Effects and
    /// Input Settings buttons — or, while the strip's device is absent, a
    /// **Not connected** caption in their place (``notConnectedCaption``) —
    /// then the controls (``stripControls(_:)``), drawn disabled and dimmed
    /// while the device is absent, and the column's context menu: the Audio
    /// Follows Video toggle, disabled with the controls, and Remove from
    /// Mixer, which works either way.
    ///
    /// The name wraps to **two lines** (Larry, 2026-09-13) — a device name
    /// like "MacBook Pro Microphone" is three words, and one line at 92
    /// points showed the first and an ellipsis — and it reserves those two
    /// lines whether it needs them or not, so every strip's Effects button,
    /// pan, and fader sit at the same height across the row. A name longer
    /// still truncates at the end, with the full name as the help tag.
    private func stripColumn(_ strip: MixerStrip) -> some View {
        let isConnected = isConnected(strip)
        return VStack(spacing: 8) {
            Text(strip.name)
                .fontWeight(.semibold)
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
                .truncationMode(.tail)
                .foregroundStyle(strip.isMuted || !isConnected ? .secondary : .primary)
                .help(Text(strip.name))

            // Where Effects and Input Settings sit, or — while the device is
            // absent and they would do nothing — the Not connected caption,
            // drawn over the buttons' own space so the rows below stay level
            // with every other strip's.
            HStack(spacing: 4) {
                effectsButton(for: strip)
                settingsButton(for: strip)
            }
            .opacity(isConnected ? 1 : 0)
            .disabled(!isConnected)
            .accessibilityHidden(!isConnected)
            .overlay {
                if !isConnected {
                    notConnectedCaption
                }
            }

            // A dormant strip's controls are drawn disabled and dimmed: its
            // device is gone, so there is nothing to mute, ride, or pan, and
            // a strip that answered every click read as a device still
            // plugged in (Larry, 2026-11-07, unplugging a Vocaster). Its
            // settings are kept and apply when the device returns; the
            // column's context menu, outside this group, still removes it.
            VStack(spacing: 8) {
                stripControls(strip)
            }
            .disabled(!isConnected)
            .opacity(isConnected ? 1 : 0.5)
        }
        .frame(width: Self.stripWidth)
        .padding(.vertical, 8)
        // Each strip on a panel of its own, so its controls read as one
        // column; a soloed strip's panel is outlined in the tint, the same
        // color as its lit S and the heading's Solo badge. Either way the
        // outline is one device pixel, so solo changes only its color.
        .background(.fill.quaternary, in: .rect(cornerRadius: Self.panelCornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Self.panelCornerRadius)
                .strokeBorder(
                    model.soloedStrips.contains(strip.id) ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator),
                    lineWidth: panelOutlineWidth)
        }
        .controlSize(.small)
        // The whole column answers the right-click, not just its controls.
        .contentShape(.rect)
        .contextMenu {
            // Audio follows video is set once per strip and rarely touched,
            // so it lives here rather than taking a key on the strip's face
            // (Larry, 2026-11-07). Disabled while the device is absent, like
            // the strip's other controls; Remove from Mixer works either way.
            Toggle(isOn: afvBinding(for: strip.id)) {
                Text(
                    "Audio Follows Video",
                    comment:
                        "Context menu toggle on a channel strip: the strip feeds the program only while its input is on program"
                )
            }
            .disabled(!isConnected)

            Divider()

            Button(role: .destructive) {
                model.eventBus.tap(
                    "mixerRemoveChannel.menuItem",
                    domain: .audio,
                    params: ["id": .string(strip.id.rawValue), "name": .string(strip.name)]
                )
                if chainStripID == strip.id { chainStripID = nil }
                if settingsStripID == strip.id { settingsStripID = nil }
                Task { await model.removeStrip(strip.id) }
            } label: {
                Text("Remove from Mixer", comment: "Context menu item removing an audio input's channel strip")
            }
        }
    }

    /// The **Not connected** caption a dormant strip shows in place of its
    /// Effects and Input Settings buttons. It replaced a lone `mic.slash`
    /// glyph beside the name, which was the only sign of a missing device and
    /// too small to read as one; it sits under the name rather than taking a
    /// line of it, so the name keeps the two lines every strip wraps into
    /// (Larry, 2026-11-07: a one-line "Vocaster One…" looked bad).
    private var notConnectedCaption: some View {
        Label {
            Text("Not connected", comment: "Help tag on a channel strip whose device is absent")
        } icon: {
            Image(systemName: "mic.slash")
        }
        .font(.caption)
        .labelStyle(.titleAndIcon)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .fixedSize()
    }

    /// A strip's controls below the Effects row, top to bottom: pan, the
    /// peak readout, the fader beside the meter and its scale, the level
    /// readout, and the mute beside the solo. A lit mute is orange and a lit
    /// solo takes the tint: red would read as the program tally, and green
    /// as preview.
    ///
    /// - Parameter strip: The strip.
    /// - Returns: The controls.
    @ViewBuilder private func stripControls(_ strip: MixerStrip) -> some View {
        panSlider(for: strip)

        PeakReadout(displayLink: model.meterDisplayLink, subject: .strip(strip.id), eventBus: model.eventBus)

        HStack(spacing: 6) {
            MixerSlider(
                value: levelPositionBinding(for: strip.id),
                in: 0...1,
                label: String(localized: "Level", comment: "Accessibility label of a channel strip's level slider"),
                onDoubleClick: {
                    model.eventBus.tap(
                        "mixerLevel.reset",
                        domain: .audio,
                        params: ["id": .string(strip.id.rawValue)]
                    )
                    model.setStripLevel(1, forStrip: strip.id)
                }
            ) { editing in
                guard !editing else { return }
                let level = model.mixerStrips.first { $0.id == strip.id }?.level ?? 0
                model.eventBus.tap(
                    "mixerLevel.slider",
                    domain: .audio,
                    params: ["id": .string(strip.id.rawValue), "value": .double(level)]
                )
            }
            .frame(height: MasterMeter.length)

            StripMeter(displayLink: model.meterDisplayLink, id: strip.id)

            MeterScale()
        }

        levelReadout(gain: strip.level, dimmed: strip.isMuted)

        HStack(spacing: 4) {
            Toggle(isOn: muteBinding(for: strip.id)) {
                MuteLabel(isMuted: strip.isMuted)
            }
            .toggleStyle(.button)
            .tint(.orange)
            .help(Text("Mute", comment: "Help tag on a channel strip's mute toggle"))
            .accessibilityLabel(Text("Mute", comment: "Help tag on a channel strip's mute toggle"))

            Toggle(isOn: soloBinding(for: strip.id)) {
                Text("S", comment: "Label of a channel strip's solo toggle")
                    .fontWeight(.semibold)
            }
            .toggleStyle(.button)
            .help(
                Text(
                    "Solo: hear this channel alone on the monitor. Option-click to solo only this channel.",
                    comment: "Help tag on a channel strip's solo toggle")
            )
            .accessibilityLabel(Text("Solo", comment: "Accessibility label of a channel strip's solo toggle"))
        }
    }

    /// A live binding to one strip's solo, reporting the `tap` before the
    /// model applies it. A plain click adds to the solo; an Option-click
    /// solos this strip alone (the broadcast convention). The modifier is
    /// read from the click that set the toggle, since a toggle's binding
    /// carries no event of its own.
    private func soloBinding(for id: InputID) -> Binding<Bool> {
        Binding {
            model.soloedStrips.contains(id)
        } set: { newValue in
            let exclusive = NSEvent.modifierFlags.contains(.option)
            model.eventBus.tap(
                "mixerSolo.toggle",
                domain: .audio,
                params: ["id": .string(id.rawValue), "soloed": .bool(newValue), "exclusive": .bool(exclusive)]
            )
            model.setStripSoloed(newValue, forStrip: id, exclusive: exclusive)
        }
    }

    /// One strip's Effects button: opens the chain popover, badged with
    /// the chain's length so a strip's processing is visible at a glance
    /// on the panel (a console's insert indicator).
    private func effectsButton(for strip: MixerStrip) -> some View {
        Button {
            model.eventBus.tap(
                "effects.button",
                domain: .audio,
                params: ["id": .string(strip.id.rawValue), "count": .int(strip.effects.count)]
            )
            chainStripID = strip.id
        } label: {
            HStack(spacing: 2) {
                Image(
                    systemName: strip.effects.isEmpty
                        ? "slider.horizontal.3" : "slider.horizontal.below.square.filled.and.square")
                if !strip.effects.isEmpty {
                    Text(strip.effects.count.formatted())
                        .monospacedDigit()
                }
            }
        }
        .help(Text("Effects", comment: "Heading of a channel strip's audio effect chain popover"))
        .accessibilityLabel(Text("Effects", comment: "Heading of a channel strip's audio effect chain popover"))
        .popover(isPresented: chainPopoverBinding(for: strip.id)) {
            EffectChainView(model: model, stripID: strip.id)
        }
    }

    /// A binding presenting the chain popover for one strip — the shared
    /// ``chainStripID`` expressed per strip, so only one popover is open.
    private func chainPopoverBinding(for id: InputID) -> Binding<Bool> {
        Binding {
            chainStripID == id
        } set: { isPresented in
            chainStripID = isPresented ? id : nil
        }
    }

    /// One strip's Input Settings button — present only when the strip's
    /// input declares parameters (PLUGINS.md, Decision 15): the 440 Hz
    /// tone's frequency and level today, a third-party input's settings
    /// tomorrow, drawn by the same popover with no app code for either. A
    /// microphone declares nothing and shows no button.
    @ViewBuilder private func settingsButton(for strip: MixerStrip) -> some View {
        if model.declaredInputParameters[strip.id]?.isEmpty == false {
            Button {
                model.eventBus.tap(
                    "inputSettings.button",
                    domain: .audio,
                    params: ["id": .string(strip.id.rawValue)]
                )
                settingsStripID = strip.id
            } label: {
                Image(systemName: "gearshape")
            }
            .help(
                Text(
                    "Input Settings", comment: "Heading of an input's settings popover, over the parameters it declares"
                )
            )
            .accessibilityLabel(
                Text(
                    "Input Settings", comment: "Heading of an input's settings popover, over the parameters it declares"
                )
            )
            .popover(isPresented: settingsPopoverBinding(for: strip.id)) {
                InputParametersView(model: model, inputID: strip.id)
            }
        }
    }

    /// A binding presenting the Input Settings popover for one strip — the
    /// shared ``settingsStripID`` expressed per strip.
    private func settingsPopoverBinding(for id: InputID) -> Binding<Bool> {
        Binding {
            settingsStripID == id
        } set: { isPresented in
            settingsStripID = isPresented ? id : nil
        }
    }

    /// One strip's pan slider: hard left to hard right around a centered
    /// default, flanked by the broadcast L/R value labels. The drag-end
    /// `tap` reports where the pan landed; a double-click recenters it (the
    /// macOS slider-reset convention), reporting its own `tap` since a reset
    /// is a discrete action, not a drag. A ``MixerSlider`` lying flat, like
    /// the faders, because only an `NSSlider` subclass sees the double-click.
    private func panSlider(for strip: MixerStrip) -> some View {
        HStack(spacing: 4) {
            Text("L", comment: "Left label beside a channel strip's pan slider")
                .accessibilityHidden(true)
            MixerSlider(
                value: panBinding(for: strip.id),
                in: -1...1,
                axis: .horizontal,
                label: String(localized: "Pan", comment: "Label of a channel strip's pan slider"),
                onDoubleClick: {
                    model.eventBus.tap(
                        "mixerPan.reset",
                        domain: .audio,
                        params: ["id": .string(strip.id.rawValue)]
                    )
                    model.setStripPan(0, forStrip: strip.id)
                }
            ) { editing in
                guard !editing else { return }
                let pan = model.mixerStrips.first { $0.id == strip.id }?.pan ?? 0
                model.eventBus.tap(
                    "mixerPan.slider",
                    domain: .audio,
                    params: ["id": .string(strip.id.rawValue), "value": .double(pan)]
                )
            }
            Text("R", comment: "Right label beside a channel strip's pan slider")
                .accessibilityHidden(true)
        }
        // Clear of the panel's edges, so L and R never touch them.
        .padding(.horizontal, Self.stripInset)
    }

    /// Whether a strip's input is currently discovered. A strip with no
    /// input — an authored channel whose device is absent — stays on the
    /// panel as a dormant strip, contributing silence until it returns.
    private func isConnected(_ strip: MixerStrip) -> Bool {
        model.audioInputs.contains { $0.id == strip.id }
    }

    /// A live binding to one strip's mute, reporting the `tap` before the
    /// model applies it (which also starts or stops the strip's device).
    private func muteBinding(for id: InputID) -> Binding<Bool> {
        Binding {
            model.mixerStrips.first { $0.id == id }?.isMuted ?? false
        } set: { newValue in
            model.eventBus.tap(
                "mixerMute.toggle",
                domain: .audio,
                params: ["id": .string(id.rawValue), "muted": .bool(newValue)]
            )
            Task { await model.setStripMuted(newValue, forStrip: id) }
        }
    }

    /// A live binding to one strip's audio-follows-video setting, reporting
    /// the `tap` before the model applies it to the mix.
    private func afvBinding(for id: InputID) -> Binding<Bool> {
        Binding {
            model.mixerStrips.first { $0.id == id }?.isFollowingProgram ?? false
        } set: { newValue in
            model.eventBus.tap(
                "mixerAFV.toggle",
                domain: .audio,
                params: ["id": .string(id.rawValue), "on": .bool(newValue)]
            )
            model.setStripFollowsProgram(newValue, forStrip: id)
        }
    }

    /// A live binding to one strip's fader position on ``FaderScale/strip``,
    /// applying the gain it stands for to the mix as it drags.
    private func levelPositionBinding(for id: InputID) -> Binding<Double> {
        Binding {
            FaderScale.strip.position(forGain: model.mixerStrips.first { $0.id == id }?.level ?? 0)
        } set: { newValue in
            model.setStripLevel(FaderScale.strip.gain(forPosition: newValue), forStrip: id)
        }
    }

    /// A live binding to one strip's pan, applied to the mix as it drags.
    private func panBinding(for id: InputID) -> Binding<Double> {
        Binding {
            model.mixerStrips.first { $0.id == id }?.pan ?? 0
        } set: { newValue in
            model.setStripPan(newValue, forStrip: id)
        }
    }
}

/// The label of a mute toggle — a strip's or the monitor's: the speaker
/// symbol, slashed while muted. Sized to the **union of both symbols**,
/// because they differ in glyph width and height and a bordered button
/// sizes to its label — so without this every mute button on the panel
/// jumped a few points as it flipped. Both symbols are laid out, hidden,
/// under the visible one, which keeps the size right at any control size
/// or symbol scale without a hard-coded frame.
struct MuteLabel: View {
    /// Whether the control is muted.
    let isMuted: Bool

    /// The symbol shown while muted.
    private static let mutedSymbol = "speaker.slash.fill"

    /// The symbol shown while live.
    private static let liveSymbol = "speaker.wave.2.fill"

    /// The current symbol over both symbols' footprints.
    var body: some View {
        ZStack {
            Image(systemName: Self.mutedSymbol).hidden()
            Image(systemName: Self.liveSymbol).hidden()
            Image(systemName: isMuted ? Self.mutedSymbol : Self.liveSymbol)
        }
    }
}
