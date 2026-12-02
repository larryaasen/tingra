//
//  StatusBarView.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-08-08.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraAppPlugInKit

/// The window's status bar: whether the program is being **recorded**,
/// whether it is being **streamed**, and what **format** it is, across the
/// bottom of the window — and, only while it is on, that the **master is
/// muted**.
///
/// **Why a status bar rather than the panels that already say this.** The main
/// window's recording and streaming panels are at the bottom of a scrolling
/// column of eight surfaces, so the two facts an operator must never misread —
/// am I on air, am I recording — are exactly the two that scroll out of sight
/// while they work the switcher. The multiview window never had them at all.
/// A status bar is where macOS puts a persistent readout of what a window's
/// document is doing, and pinning it outside the scroll view is the whole
/// point: it is drawn once per window and never moves.
///
/// It carries **status only, no controls**. A bar that is always on screen is
/// also always one stray click from whatever it holds, and the two actions it
/// would hold are the two that go out to viewers. Those live in the toolbar
/// (``StreamButton``, ``RecordButton``), which is a different surface with a
/// different promise — it is where a window's primary actions belong — and
/// ⌘G and ⌘R already reach them (``ProductionShortcut``).
///
/// Shared by the main window and the multiview window, so a reading cannot
/// differ between the two surfaces — the rule ``MonitorTile`` follows for
/// tiles. It draws nothing at all when the operator has turned it off in
/// General settings (``StatusBarModel``), which is what lets both windows
/// attach it unconditionally as a bottom safe-area inset.
struct StatusBarView: View {
    /// The engine model, read only: the bar reports and never acts.
    let model: EngineModel

    /// Whether the bar is shown.
    let statusBar: StatusBarModel

    /// The app-tier plug-in host, whose status items ride at the bar's
    /// trailing end; absent in a window that was handed none.
    @Environment(AppPlugInHost.self) private var plugInHost: AppPlugInHost?

    /// The bar's height — the standard macOS status bar's, near enough that it
    /// reads as one rather than as a row of controls.
    private static let height: CGFloat = 24

    /// How much of the window's bottom edge the bar takes when shown: its
    /// row and the hairline separator above it. The trailing sidebar stops
    /// this far short of the window's bottom, because an inspector column
    /// runs the window's full height and never receives the bar's safe-area
    /// inset, so without it the bar covered the bottom of the Notes pane
    /// (measured 2026-09-24: the pane ended at the window's bottom edge,
    /// under the bar). The main column's scroll view pads its content by the
    /// same amount, for the same reason: attaching the inspector moves it
    /// into a split column the inset never reaches either, so the mixer's
    /// last row scrolled under the bar (``ContentView``).
    static let occupiedHeight: CGFloat = height + 1

    /// The inset before the first reading, matching the padding around the
    /// panels (``ContentView/columnPadding``) plus a panel's own inset
    /// (``PanelChrome/contentInset``), so the readings line up with the panel
    /// titles above them rather than sitting a few points off from everything
    /// else in the column.
    ///
    /// It is what the bar looks like with the **sidebar collapsed** that
    /// settles the value: the detail column then starts at the window's own
    /// edge, and a bar hugging that edge reads as text that fell off the
    /// layout. With the sidebar open the inset is measured from the split
    /// view's divider instead, which is the same relationship the content has.
    private static let horizontalPadding =
        ContentView.columnPadding + PanelChrome<EmptyView, EmptyView>.contentInset

    /// The bar, or nothing when it is turned off.
    ///
    /// The separator rides **above** the material rather than being drawn by
    /// it: a status bar is a strip taken off the bottom of the content, and the
    /// hairline is what says where the content ended.
    @ViewBuilder var body: some View {
        if statusBar.isVisible {
            VStack(spacing: 0) {
                Divider()

                HStack(spacing: 10) {
                    // Recording first: it is the reading with something to
                    // lose. A stream that drops can be restarted; a take that
                    // was never recorded is gone.
                    recordingReading

                    Divider()
                        .frame(height: 12)

                    streamingReading

                    Divider()
                        .frame(height: 12)

                    // Beside the two readings it can silence, and only
                    // while it is on: a muted master is the one way the
                    // program can be live and recording with nobody able
                    // to hear it.
                    if model.isMasterMuted {
                        masterMutedReading

                        Divider()
                            .frame(height: 12)
                    }

                    // The format last: it never changes on air, so it is the
                    // reading an operator checks before a show, not during.
                    formatReading

                    Spacer()

                    // Plug-ins' readings at the trailing end, apart from the
                    // app's own: the three an operator must never misread
                    // keep the leading edge to themselves, whatever a
                    // plug-in reports.
                    if let plugInHost {
                        ForEach(plugInHost.statusItems.readings, id: \.item.id) { reading in
                            plugInReading(reading.item, text: reading.text)
                        }
                    }
                }
                .font(.caption)
                .padding(.horizontal, Self.horizontalPadding)
                .frame(height: Self.height)
            }
            .background(.bar)
        }
    }

    /// The recording reading: what the local file is doing, with the elapsed
    /// time while one is rolling.
    @ViewBuilder private var recordingReading: some View {
        let item = StatusBarItem.recording(model.recordingStatus)
        switch model.recordingStatus {
        case .idle:
            reading(item, label: Text("Not recording", comment: "Status bar reading: nothing is being recorded"))
        case .starting:
            reading(item, label: Text("Starting…", comment: "Recording status: the file is being opened"))
        case .recording:
            reading(
                item,
                label: Text("Recording", comment: "Status bar reading: the program is being written to a file")
            ) {
                elapsedTime
            }
        case .finalizing:
            reading(
                item,
                label: Text("Finishing…", comment: "Recording status: the file is being closed so it is playable")
            )
        case .error(let message):
            reading(
                item,
                label: Text(
                    "Recording error",
                    comment: "Status bar reading: the recording could not start or could not continue"
                ),
                help: message
            )
        }
    }

    /// The streaming reading: what the session is doing, with the time on
    /// air while it is live — and what is wrong with the delivery, when
    /// something is (``StreamHealth``). When the stream went on air and the
    /// delivery figures themselves are the reading's tooltip
    /// (``liveHelp(startedAt:stats:locale:timeZone:)``): the figures are for
    /// diagnosing, which the streaming panel is for, and a healthy stream
    /// has nothing to say with them.
    @ViewBuilder private var streamingReading: some View {
        let item = StatusBarItem.streaming(model.streamStatus)
        switch model.streamStatus {
        case .idle, .stopped:
            reading(item, label: Text("Not streaming", comment: "Status bar reading: the program is not on air"))
        case .starting:
            reading(item, label: Text("Connecting…", comment: "Stream status: connecting to the destination"))
        case .live:
            reading(
                item,
                label: Text("Live", comment: "Status bar reading: the program is on air"),
                help: Self.liveHelp(startedAt: model.streamStartedAt, stats: model.streamStats)
            ) {
                streamElapsedTime
                if let trouble = model.streamTrouble {
                    troubleReading(trouble)
                }
            }
        case .reconnecting(let attempt, let maxAttempts):
            reading(item, label: Text("Reconnecting…", comment: "Stream status: a reconnect attempt is in flight")) {
                Text(verbatim: "\(attempt)/\(maxAttempts)")
                    .monospacedDigit()
            }
        case .stopping:
            reading(
                item,
                label: Text(
                    "Stopping…", comment: "Stream status: Stop was clicked and the connections are being closed")
            )
        case .error(let message):
            reading(
                item,
                label: Text(
                    "Streaming error",
                    comment: "Status bar reading: the stream could not start or could not continue"
                ),
                help: message
            )
        }
    }

    /// The master mute reading: the program's sound is off air.
    private var masterMutedReading: some View {
        reading(
            StatusBarItem.masterMuted(stream: model.streamStatus, recording: model.recordingStatus),
            label: Text("Master muted", comment: "Status bar reading: the program's sound is muted at the master")
        )
    }

    /// The program format reading: size and rate, the way the delivery
    /// counters read — verbatim, in every language.
    private var formatReading: some View {
        reading(
            StatusBarItem.programFormat,
            label: Text(verbatim: ProgramFormatChoice.label(for: model.format))
        )
    }

    /// One plug-in's reading: the declared symbol and the text the plug-in
    /// reported, drawn by the app in the bar's own style so a plug-in's
    /// reading cannot shout over the app's (PLUGINS.md, Decision 5: the app
    /// supplies uniform chrome). Secondary, since no plug-in's reading
    /// outranks on air or recording.
    ///
    /// - Parameters:
    ///   - item: The status item as registered.
    ///   - text: What the plug-in reported.
    /// - Returns: The reading.
    private func plugInReading(_ item: RegisteredStatusItem, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: item.descriptor.systemImage)
            Text(verbatim: text)
                .lineLimit(1)
        }
        .foregroundStyle(.secondary)
        .help(Text(verbatim: "\(item.plugInName): \(item.descriptor.title)"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(item.descriptor.title), \(text)"))
    }

    /// How long the current recording has been rolling.
    ///
    /// A once-a-second redraw of a label — the ``RecordingPanel`` timeline,
    /// and never a poll of engine state: the start instant comes
    /// from the model, and only the *clock* ticks. It exists only while a
    /// recording does, so an idle app redraws nothing.
    private var elapsedTime: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if let started = model.recordingStartedAt {
                Text(
                    verbatim: Duration.seconds(max(0, context.date.timeIntervalSince(started)))
                        .formatted(.time(pattern: .hourMinuteSecond))
                )
                .monospacedDigit()
            }
        }
    }

    /// How long the current stream has been on air, worded as the stream
    /// history words a session's length ("4m 13s",
    /// ``StreamHistoryFormat/duration(_:locale:)``) so the bar and the
    /// history read alike.
    ///
    /// The same once-a-second redraw as ``elapsedTime``: the start instant
    /// comes from the model, and only the clock ticks. Whole seconds elapsed,
    /// rounded down, so a second is shown once it has passed.
    private var streamElapsedTime: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if let started = model.streamStartedAt {
                Text(
                    verbatim: StreamHistoryFormat.duration(
                        max(0, context.date.timeIntervalSince(started)).rounded(.down))
                )
                .monospacedDigit()
            }
        }
    }

    /// The Live reading's tooltip: when the stream went on air, as a date
    /// and a time to the second — the elapsed time beside it counts in
    /// seconds, so the start it counts from is given as finely — and the
    /// delivery figures on a line beneath — whichever of the two are known.
    ///
    /// - Parameters:
    ///   - startedAt: When the stream went on air, or nil if not known.
    ///   - stats: The latest delivery figures, or nil before the first.
    ///   - locale: The locale to format in (the current one by default).
    ///   - timeZone: The time zone to show the time in (the current one by
    ///     default).
    /// - Returns: The tooltip; empty with neither, which shows none.
    static func liveHelp(
        startedAt: Date?,
        stats: EngineModel.StreamStats?,
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) -> String {
        var lines: [String] = []
        if let startedAt {
            var style = Date.FormatStyle(date: .abbreviated, time: .standard, locale: locale)
            style.timeZone = timeZone
            let started = startedAt.formatted(style)
            lines.append(
                String(
                    localized: "Started \(started)",
                    comment: "Status bar tooltip on the Live reading: the date and time the stream went on air"))
        }
        if let stats {
            lines.append("\(stats.bitrateKbps) kbps · \(stats.fps) fps")
        }
        return lines.joined(separator: "\n")
    }

    /// What is wrong with the stream on air, beside the time: a warning
    /// triangle and a few words, in the pending lamp's orange so it reads as
    /// "look at this" against the red of Live without reading as off air.
    ///
    /// - Parameter trouble: The trouble to show.
    /// - Returns: The warning.
    private func troubleReading(_ trouble: StreamHealth.Trouble) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "exclamationmark.triangle.fill")
            switch trouble {
            case .stalled:
                Text("No data sent", comment: "Status bar warning: the stream is live but nothing is being delivered")
            case .destinationsOffAir(let count, let total):
                Text(
                    "\(count) of \(total) destinations off air",
                    comment: "Status bar warning: how many of the stream's destinations are not being streamed to"
                )
            case .framesBehind(let fps, let target):
                // Verbatim, like the reconnect count: delivered over the
                // program's rate, the same in every language.
                Text(verbatim: "\(fps)/\(target) fps")
                    .monospacedDigit()
            }
        }
        .foregroundStyle(StatusBarItem.Light.pending.tint)
    }

    /// One reading on the bar: its symbol, its label, and any detail beside
    /// it, tinted and weighted by what the lamp reads.
    ///
    /// - Parameters:
    ///   - item: The reading's lamp and symbol (``StatusBarItem``).
    ///   - label: What the reading says.
    ///   - help: The tooltip, used to carry an error's developer-facing
    ///     message the way the panels do. Empty for the readings that have
    ///     nothing more to say, which shows no tooltip.
    ///   - detail: The secondary text beside the label — an elapsed time, a
    ///     warning — or nothing.
    /// - Returns: The reading.
    private func reading<Detail: View>(
        _ item: StatusBarItem,
        label: Text,
        help: String = "",
        @ViewBuilder detail: () -> Detail = { EmptyView() }
    ) -> some View {
        HStack(spacing: 4) {
            Image(systemName: item.systemImage)
            label
            detail()
                .foregroundStyle(.secondary)
        }
        .foregroundStyle(item.light.tint)
        .fontWeight(item.light.isProminent ? .semibold : .regular)
        .help(help)
        // One reading is one thing VoiceOver should say — "Recording,
        // 00:01:23" — rather than a symbol, a word, and a number in a row.
        .accessibilityElement(children: .combine)
    }
}
