//
//  ShotBankView.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-09-07.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import CoreVideo
import SwiftUI
import TingraComposition
import TingraEventBus
import TingraPlugInKit

/// The main window's **shot bank**: one tile per shot of the active preset,
/// in switcher order, under the monitors — the row that used to list every
/// video input and now lists what the operator can actually take
/// (ARCHITECTURE.md, "The shot bank"). The tiles wrap onto further rows when
/// the panel is too narrow for all of them (``FlowLayout``), so none is ever
/// clipped at the panel's edge.
///
/// **A tile is a shot.** It is captioned beneath with the shot's name — the
/// way the monitors above are captioned with the shot they show, rather than
/// a badge on the picture, which on a thumbnail this size covered a quarter of
/// it — and wears the tally border the monitors' convention gives it: red on
/// program, green staged, none idle. For its picture it draws **the whole
/// shot** — every layer's latest frame through its chain, placed and blended
/// over the background as program would — composed lazily on each draw by
/// ``ShotThumbnailSource`` over the bank's one renderer and the compositor's
/// read-only frame slots, drawn and dropped (ARCHITECTURE.md, "Shot
/// thumbnails are the shot"); a shot with no layers, or none delivering yet,
/// is black over its caption. Clicking a
/// tile stages that shot on preview — staging is not taking, and Take stays
/// the one step to air — unless the switching mode is Take to Program, where
/// the click takes the shot and ⌥-click stages it (``ShotClick``;
/// ARCHITECTURE.md, "Taking a shot with one click"). The tile's context menu is the shared
/// ``ShotContextMenu`` on the `switcher` surface: Move Left / Move Right, and
/// an immediate Remove Shot.
///
/// **A dashed tile is a transient shot** — the app made it to stage an input
/// the operator clicked in the sidebar, and it will be discarded when they
/// look away unless they **Keep** it, edit it, or take it to air
/// (``EngineModel/stagePreview(showing:)``). It sits last, with a Keep button
/// on it, so the bank says outright which shot is not yet part of the show.
///
/// **The bank is where an input becomes a shot.** A sidebar camera, display,
/// or video generator row dragged here inserts a full-frame authored shot of
/// it — before or after the tile it lands on by which half was hit, or at the
/// end when it lands on empty row — and the Add Shot menu (``AddShotMenu``)
/// beside the **Shots** heading above the bank, the same items as the Shots
/// menu's and the sidebar's Add Shot submenus, adds one by choice. An empty bank shows a placeholder
/// naming both ways in. Reordering stays on the
/// context menu rather than on drag, so a tile's click is always a stage and
/// never half a drag; a drop's payload is an *input*, never a shot, so the
/// two gestures cannot be confused.
///
/// Every control reports its own `tap` where it executes (EVENTS.md, "The
/// `tap` convention").
struct ShotBankView: View {
    /// The engine model: the shots, the buses, and the frames.
    let model: EngineModel

    /// The display's pixels per point, which a hairline tally border is
    /// one of (``EngineModel/tallyBorderLineWidth(displayScale:)``).
    @Environment(\.displayScale) private var displayScale

    /// The tiles' picture height; each is 16:9 within it, and each row of
    /// tiles is this plus a caption. Passed in rather than measured because
    /// the bank sits in a scrolling column that proposes an unbounded height,
    /// so the caller derives it from the panel's width — normally through
    /// ``tileHeight(forRowWidth:)``. The bank's own height is its rows'.
    let tileHeight: CGFloat

    /// What Rename… in a tile's context menu does after its `tap`: the owning
    /// view opens its rename dialog over the shot handed back.
    let onRename: (Shot) -> Void

    /// The tile a drag is currently over, or nil — drawn with an accent
    /// outline so the operator can see where the shot will land.
    @State private var targetedTileID: ShotID?

    /// Whether a drag is over the row's empty end, where a drop appends.
    @State private var isEndTargeted = false

    /// The bank's one renderer, shared by every tile's
    /// ``ShotThumbnailSource`` over the monitors' Core Image context, so its
    /// per-layer chain instances persist across draws — state, because the
    /// renderer caches and the view is rebuilt on every model change.
    @State private var thumbnailRenderer: CoreImageShotRenderer

    /// Creates the bank over the model.
    ///
    /// - Parameters:
    ///   - model: The engine model.
    ///   - tileHeight: The tiles' picture height.
    ///   - onRename: What Rename… does after its `tap`.
    init(model: EngineModel, tileHeight: CGFloat, onRename: @escaping (Shot) -> Void) {
        self.model = model
        self.tileHeight = tileHeight
        self.onRename = onRename
        _thumbnailRenderer = State(
            initialValue: model.makeThumbnailRenderer(context: MonitorRenderContext.shared.ciContext))
    }

    /// The gap between tiles, across a row and between rows.
    private static let tileSpacing: CGFloat = 8

    /// The gap between a tile's picture and its caption.
    private static let captionSpacing: CGFloat = 4

    /// How many 16:9 tiles a row is sized to show across its width before
    /// the bank wraps onto another row, until the operator picks a size with
    /// the Shots panel's size slider (``ShotSizeSlider``). Sizing by count
    /// keeps the tiles proportional to the window — the same reason the
    /// monitors above take their height from the width — while leaving each
    /// large enough to read a face or a pattern in.
    private static let tilesAcrossRow: CGFloat = 7

    /// The picture heights the size slider offers, in points: the smallest
    /// still shows a face, the largest is a 480-point-wide 16:9 tile. A
    /// height, not a count of tiles a row: a count fits nothing in a narrow
    /// panel, where every count floors at ``minimumHeight`` and the slider
    /// would change nothing.
    static let chosenHeightRange: ClosedRange<CGFloat> = 48...270

    /// The shortest a tile's picture may be, so tiles stay readable in a
    /// window near the 640-point minimum width.
    private static let minimumHeight: CGFloat = 60

    /// The tiles' corner radius — ``MonitorTile``'s, so the borders drawn
    /// here sit on the same edge.
    private static let cornerRadius: CGFloat = 8

    /// The picture height the bank's tiles need at a given row width, until
    /// the operator picks a size: 16:9 pictures, ``tilesAcrossRow`` of them
    /// fitting across the width. Past
    /// that many, or once the floor at ``minimumHeight`` makes fewer fit,
    /// the tiles wrap onto further rows. The captions beneath add their own
    /// line, and the bank's height is its rows', taken from the tiles
    /// themselves (``FlowLayout``).
    ///
    /// - Parameter width: The width a row spans.
    /// - Returns: The height to pass as ``tileHeight``.
    static func tileHeight(forRowWidth width: CGFloat) -> CGFloat {
        let tileWidth = (width - tileSpacing * (tilesAcrossRow - 1)) / tilesAcrossRow
        return max(minimumHeight, tileWidth * 9 / 16)
    }

    /// The tallest picture the size slider offers in a row: one tile across
    /// the whole width, within ``chosenHeightRange``.
    ///
    /// - Parameters:
    ///   - width: The width a row spans.
    ///   - aspectRatio: The pictures' width over their height.
    /// - Returns: The slider's largest height.
    static func largestChosenHeight(forRowWidth width: CGFloat, aspectRatio: CGFloat) -> CGFloat {
        guard aspectRatio > 0 else { return chosenHeightRange.lowerBound }
        return min(max(width / aspectRatio, chosenHeightRange.lowerBound), chosenHeightRange.upperBound)
    }

    /// The tiles' picture height: the operator's chosen height, held within
    /// ``chosenHeightRange`` and to what fits the row, or the width-derived
    /// height of ``tileHeight(forRowWidth:)`` while none is chosen.
    ///
    /// - Parameters:
    ///   - width: The width a row spans.
    ///   - chosen: The height picked on the size slider, or nil for none.
    ///   - aspectRatio: The pictures' width over their height.
    /// - Returns: The height to pass as ``tileHeight``.
    static func tileHeight(forRowWidth width: CGFloat, chosen: CGFloat?, aspectRatio: CGFloat) -> CGFloat {
        guard let chosen else { return tileHeight(forRowWidth: width) }
        let largest = largestChosenHeight(forRowWidth: width, aspectRatio: aspectRatio)
        return min(max(chosen, chosenHeightRange.lowerBound), largest)
    }

    /// The bank: the shot tiles, or the placeholder when there are none, in
    /// rows that wrap when there are more than fit across the panel.
    var body: some View {
        let tiles = ShotBankTile.tiles(
            shots: model.shots,
            onProgram: model.activeShotID,
            onPreview: model.previewShotID
        )
        let tileWidth = tileHeight * model.programAspectRatio
        FlowLayout(spacing: Self.tileSpacing, lineSpacing: Self.tileSpacing) {
            if tiles.isEmpty {
                placeholderTile(width: tileWidth * 2)
            }
            ForEach(Array(tiles.enumerated()), id: \.element.id) { index, tile in
                shotTile(tile, at: index, width: tileWidth)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The bank itself takes a drop that lands on no tile: appended.
        .dropDestination(for: DraggedInput.self) { items, _ in
            drop(items, at: nil)
        } isTargeted: { targeted in
            isEndTargeted = targeted
        }
        .overlay {
            if isEndTargeted {
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
    }

    /// One shot's tile: the picture, staging or taking the shot on click as
    /// the switching mode says (``ShotClick``), over its caption, with the shared context menu on both, and taking a dropped
    /// input before or after itself.
    ///
    /// The picture alone is the button, so Keep and the drop outline ride
    /// over the picture and not the caption; the context menu and the drop
    /// target span both, so a right-click or a drop on the name behaves as one
    /// on the picture.
    ///
    /// - Parameters:
    ///   - tile: The tile to draw.
    ///   - index: The shot's position in the switcher order, for a drop.
    ///   - width: The tile's width.
    /// - Returns: The tile.
    private func shotTile(_ tile: ShotBankTile, at index: Int, width: CGFloat) -> some View {
        VStack(spacing: Self.captionSpacing) {
            Button {
                let click = ShotClick(on: .shotBank, mode: model.switchingMode)
                model.eventBus.tap(
                    click.tapName,
                    domain: .composition,
                    params: ["shot": .string(tile.id.rawValue), "name": .string(tile.name)]
                )
                model.perform(click.action, on: tile.id)
            } label: {
                picture(for: tile, width: width)
            }
            .buttonStyle(.plain)
            .help(model.switchingMode.shotHelp)
            // Keep rides over the button rather than inside its label, so its
            // click is its own and never also a stage or a take.
            .overlay(alignment: .bottomLeading) {
                if tile.isTransient {
                    keepButton(for: tile)
                }
            }
            .overlay {
                if targetedTileID == tile.id {
                    RoundedRectangle(cornerRadius: Self.cornerRadius)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                }
            }

            // The monitors' caption style, with the shot's shortcut before
            // the name for the first nine, so the bank answers "which shot
            // is ⌘4" where the operator is looking.
            Text(verbatim: tile.caption(at: index))
                .font(.callout)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: width)
        }
        .contextMenu {
            if let shot = model.shots.first(where: { $0.id == tile.id }) {
                ShotContextMenu(model: model, shot: shot, surface: .switcher, onRename: onRename) { shot in
                    // Immediate, no confirmation: shots are quick to create,
                    // switch, and discard (GLOSSARY.md, "Shot").
                    Task { await model.removeShot(shot.id) }
                }
            }
        }
        .dropDestination(for: DraggedInput.self) { items, location in
            // The half the drop lands in says which side of this tile the new
            // shot goes on.
            drop(items, at: location.x < width / 2 ? index : index + 1)
        } isTargeted: { targeted in
            if targeted {
                targetedTileID = tile.id
            } else if targetedTileID == tile.id {
                targetedTileID = nil
            }
        }
    }

    /// A tile's picture: the thumbnail, unbadged, with the tally border — or
    /// the transient dash — and the stacked-layers glyph.
    ///
    /// - Parameters:
    ///   - tile: The tile to draw.
    ///   - width: The picture's width.
    /// - Returns: The picture.
    private func picture(for tile: ShotBankTile, width: CGFloat) -> some View {
        MonitorTile(
            source: thumbnailSource(for: tile),
            label: nil,
            badgeTint: tile.tally.badgeTint,
            aspectRatio: model.programAspectRatio,
            // A transient tile draws its own dashed border in the tally's
            // colour, so the solid one stays off.
            borderTint: tile.isTransient ? nil : tile.tally.borderTint,
            borderWidth: model.tallyBorderLineWidth(displayScale: displayScale),
            maximumFramesPerSecond: MonitorView.thumbnailFramesPerSecond
        )
        .frame(width: width, height: tileHeight)
        .overlay {
            if tile.isTransient {
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .strokeBorder(
                        tile.tally.borderTint ?? .secondary,
                        style: StrokeStyle(
                            lineWidth: model.tallyBorderLineWidth(displayScale: displayScale), dash: [6, 4])
                    )
            }
        }
    }

    /// The Keep button on a transient tile: promotes the shot to authored, so
    /// it persists and stays when something else is staged.
    ///
    /// - Parameter tile: The transient tile.
    /// - Returns: The button.
    private func keepButton(for tile: ShotBankTile) -> some View {
        Button {
            model.eventBus.tap(
                "shotBankKeep.button",
                domain: .composition,
                params: ["shot": .string(tile.id.rawValue), "name": .string(tile.name)]
            )
            model.keepShot(tile.id)
        } label: {
            Text("Keep", comment: "Button on a transient shot tile keeping the shot in the preset")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.small)
        .padding(8)
        .help(
            Text(
                "Keep this shot in the preset",
                comment: "Tooltip on a transient shot tile's Keep button"
            )
        )
    }

    /// The placeholder an empty bank shows, naming both ways to put a shot in
    /// it.
    ///
    /// - Parameter width: The placeholder's width — two tiles', for the text.
    /// - Returns: The placeholder.
    private func placeholderTile(width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: Self.cornerRadius)
            .strokeBorder(.secondary, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            .frame(width: width, height: tileHeight)
            .overlay {
                Text(
                    "Drag a camera, display, or generator here, or choose Add Shot.",
                    comment: "Placeholder tile in the shot bank when the preset has no shots"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(12)
            }
    }

    /// Where a tile reads its picture: the whole shot, composed on each draw
    /// (``ShotThumbnailSource``).
    ///
    /// - Parameter tile: The tile.
    /// - Returns: The frame source.
    private func thumbnailSource(for tile: ShotBankTile) -> any MonitorFrameSource {
        ShotThumbnailSource(model: model, shotID: tile.id, renderer: thumbnailRenderer)
    }

    /// Handles a dropped input: inserts a full-frame authored shot of it at
    /// the given position, or appends. A payload naming no discovered video
    /// input is refused — nothing else produces this type, so that is a
    /// device that went away mid-drag.
    ///
    /// - Parameters:
    ///   - items: The dropped payloads; the first is used.
    ///   - index: The switcher position to insert at, or nil to append.
    /// - Returns: Whether the drop was accepted.
    private func drop(_ items: [DraggedInput], at index: Int?) -> Bool {
        guard let input = items.first?.id, model.videoInputs.contains(where: { $0.id == input }) else {
            return false
        }
        model.eventBus.tap(
            "shotBank.drop",
            domain: .composition,
            params: ["input": .string(input.rawValue), "index": .int(index ?? model.shots.count)]
        )
        Task { await model.addShot(showing: input, at: index) }
        return true
    }
}

/// The shot bank's **red cue**, beside its Shots heading while the switching
/// mode is Take to Program: the mode's name on the on-air red, so an operator
/// never clicks a tile without knowing it goes to program (ARCHITECTURE.md,
/// "Taking a shot with one click"). Words on the colour rather than the
/// colour alone, so the cue does not depend on telling red from green.
struct TakeToProgramCue: View {
    /// The cue: the mode's name in a red capsule.
    var body: some View {
        SwitchingMode.takeToProgram.title
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(MultiviewTile.Tally.onAir.badgeTint, in: .capsule)
            .help(
                Text(
                    "Clicking a shot takes it to program. Option-click to stage it on preview.",
                    comment: "Tooltip on the red Take to Program cue beside the shot bank's heading"
                )
            )
    }
}
