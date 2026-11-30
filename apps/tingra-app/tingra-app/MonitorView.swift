//
//  MonitorView.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-07-06.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import CoreImage
import CoreMedia
import CoreVideo
@preconcurrency import MetalKit
import SwiftUI
import TingraMonitorPlugIns
import TingraPlugInKit

/// Where a monitor reads the frame it is about to draw: the bus-agnostic
/// (and now input-agnostic) half of ``MonitorView``.
///
/// Two things conform. ``ProgramFrameRelay`` holds the latest frame of a
/// **bus**, written by the model's program or preview drain. An
/// `InputFrameSource` reads one **input**'s latest frame straight from the
/// compositor's latest-wins slot for a multiview tile (ARCHITECTURE.md,
/// "Multiview"). Both are sampled the same way — a plain read on each draw,
/// at display cadence (CLOCK.md) — which is what lets program, preview, and
/// every tile share one draw path instead of three that could drift.
@MainActor
protocol MonitorFrameSource {
    /// The frame to draw now, or nil when there is nothing to show: before
    /// the first one arrives (for an input tile, until that input delivers),
    /// and for preview whenever no shot is staged — the relay empties when
    /// preview is cleared, and the monitor clears with it.
    var latest: CVPixelBuffer? { get }

    /// The image to draw for a frame: the frame itself, by default — the
    /// layer monitor alone hands it through the layer's effect chain
    /// (ARCHITECTURE.md, "The effect chain says its order, and the layer
    /// gets a monitor"). Lazy, `CIImage` to `CIImage`, so the draw stays
    /// one GPU-resident pass.
    ///
    /// - Parameter pixelBuffer: The frame ``latest`` returned.
    /// - Returns: The image the monitor fits and draws.
    func image(for pixelBuffer: CVPixelBuffer) -> CIImage

    /// Everything the picture drawn now depends on — which frame, and
    /// whatever else goes into ``image(for:)`` — so the monitor can tell a
    /// refresh with something new to show from one that would draw the same
    /// pixels again, and skip the latter (``MonitorView``, "Drawing only a
    /// changed picture").
    ///
    /// Two reads return equal values exactly when nothing the picture
    /// depends on changed between them. The monitor reads this **before**
    /// ``latest``, so a frame that lands between the two reads shows up as a
    /// new state on the next refresh and is drawn then — never mistaken for
    /// the picture already on screen.
    var pictureState: any Equatable { get }
}

extension MonitorFrameSource {
    /// The frame as it is.
    func image(for pixelBuffer: CVPixelBuffer) -> CIImage {
        CIImage(cvPixelBuffer: pixelBuffer)
    }
}

/// One frame's identity, for telling a new frame from the one a monitor last
/// drew: its buffer and its presentation time together.
///
/// Neither half is enough alone. A buffer pool hands the same buffer object
/// back for a later frame once the earlier one is let go — so the buffer
/// alone would take that later frame for the one already drawn — and two
/// different buffers can carry one time. Together they change with every
/// frame an input delivers.
struct MonitorFrameStamp: Equatable {
    /// The frame's buffer object.
    let buffer: ObjectIdentifier

    /// The frame's presentation time on the master clock.
    let presentationTime: CMTime

    /// The stamp of a frame.
    ///
    /// - Parameter frame: The frame.
    init(_ frame: CapturedFrame) {
        buffer = ObjectIdentifier(frame.pixelBuffer)
        presentationTime = frame.presentationTime
    }
}

/// The Metal device, command queue, and Core Image context every monitor
/// draws through.
///
/// Shared rather than per-view: with multiview open the app draws program,
/// preview, and one tile per running input at display rate, and a `CIContext`
/// per view would mean that many shader caches and texture pools for one
/// identical job.
@MainActor
final class MonitorRenderContext {
    /// The context every ``MonitorView`` in the app draws through.
    static let shared = MonitorRenderContext()

    /// The Metal device backing the views and the Core Image context, or
    /// nil if the platform has no GPU (not expected on Apple Silicon).
    let device: MTLDevice?

    /// The command queue for the drawing command buffers.
    let commandQueue: MTLCommandQueue?

    /// The Core Image context that renders a frame into a drawable.
    let ciContext: CIContext

    /// The output color space monitors render into (sRGB, matching the
    /// pipeline's SDR BT.709 delivery convention).
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    /// Creates the context from the system default Metal device.
    private init() {
        let device = MTLCreateSystemDefaultDevice()
        self.device = device
        self.commandQueue = device?.makeCommandQueue()
        self.ciContext = device.map { CIContext(mtlDevice: $0) } ?? CIContext()
    }
}

/// An on-screen monitor over one of the compositor's buses — or, in
/// multiview, over one input: an `MTKView` that samples the latest frame
/// from the given source and draws it, aspect-fit and centered, at the
/// display's rate. One instance monitors **program**, another monitors
/// **preview**, and multiview adds one per running input — the view is the
/// source-agnostic half, and the ``MonitorFrameSource`` it is handed decides
/// what it shows.
///
/// Named for what it is rather than for program alone (it was
/// `ProgramPreviewView` while program was the only bus): with the preview bus
/// landed, "preview" names the staging bus in this codebase (GLOSSARY.md,
/// "Preview"), so a type called `…PreviewView` that renders *program* would
/// read as exactly the wrong thing.
///
/// This is the ARCHITECTURE.md "UI layer" plan realized — Metal preview
/// content hosted in an `MTKView` — and CLOCK.md's preview-sampling rule:
/// the monitor draws whatever frame is current at display rate and never
/// drives the program tick itself (the compositor does). Core Image
/// composites the frame into the drawable, so the path stays GPU-resident.
///
/// **Drawing only a changed picture.** The display asks for a draw on every
/// refresh, but a picture changes only when a frame arrives or what it is
/// composed from is edited: program at the program's frame rate, a still
/// image's tile never. Each refresh therefore reads the source's
/// ``MonitorFrameSource/pictureState`` first and returns at once when it
/// equals the state last drawn at the same drawable size — the layer keeps
/// presenting the last drawable, so the screen is unchanged. Drawing every
/// refresh regardless cost a full Core Image render per monitor per refresh
/// on the main thread: with program, preview, and ten tiles open, over half
/// the main thread, and most of an idle app's CPU (measured 2026-09-26).
///
/// **Thumbnails sample less often.** A tile the operator glances at — a shot
/// bank tile, a layer row's thumbnail, an input grid tile — samples at most
/// ``thumbnailFramesPerSecond`` times a second (Larry, 2026-09-26). Skipping
/// unchanged pictures left nearly every tile drawing at the program rate,
/// since nearly every source is live; the tiles were still the largest single
/// load in the app. Program, preview, and the layer monitor, where the
/// operator judges motion, sample at the display's rate.
struct MonitorView: NSViewRepresentable {
    /// Where this monitor reads the frame it draws — a bus's relay, or one
    /// input's slot in multiview.
    let source: any MonitorFrameSource

    /// The corner radius of the picture, applied to the `MTKView`'s own
    /// layer. ``MonitorTile`` clips its whole stack with a SwiftUI
    /// `clipShape`, and that clip is enough for the badge and the tally
    /// border — but not, it turned out, for the hosted Metal view once a
    /// tile carries ``LayerHandlesOverlay``: the preview monitor drew
    /// square corners under a rounded outline while the program monitor
    /// beside it stayed rounded (Larry, 2026-09-13, from a screenshot).
    /// Rounding the layer itself does not depend on how SwiftUI hosts the
    /// view, so the picture keeps its corners whatever sits over it. The
    /// main monitors have since gone square by decision (they pass zero);
    /// the layer rounding stays for any rounded tile that grows an overlay.
    var cornerRadius: CGFloat = 0

    /// The most times a second the monitor samples its source, or nil for
    /// the display's rate — ``thumbnailFramesPerSecond`` for a tile the
    /// operator glances at.
    var maximumFramesPerSecond: Int?

    /// The monitor overlays drawn over the fitted picture (ARCHITECTURE.md,
    /// "Monitor overlays"): the project's choices for this monitor, and
    /// nothing for a monitor without any (a shot bank tile, a layer row).
    var overlays: MonitorOverlayLineup = .none

    /// The rate a thumbnail tile samples at: enough to read as live, a
    /// quarter of a 60 Hz display's refreshes and an eighth of a ProMotion
    /// display's.
    static let thumbnailFramesPerSecond = 15

    /// The rate a monitor with no maximum asks for, which samples at the
    /// display's own rate: the fastest program Tingra makes,
    /// ``ProgramFormatChoice/maximumFrameRate``, which `MTKView` lowers to
    /// the closest rate the screen it is on supports — 120 on a ProMotion
    /// screen, 60 on a 60 Hz one. A display faster than the fastest program
    /// is sampled at the program's rate, all a monitor can show.
    ///
    /// Not `MTKView`'s default, which is not the display's rate: on the
    /// built-in 120 Hz display it read 60, capping program at half the
    /// screen's refreshes, and in another run 0, which stops the view
    /// drawing. Measured 2026-09-27 on that display: asking for 60, 120, and
    /// 240 drew 60, 121, and 120 times a second. The refreshes a faster rate
    /// adds cost nothing when the picture has not changed (``MonitorView``,
    /// "Drawing only a changed picture"): three idle views used the same CPU
    /// at 60 and at 120.
    static let displayFramesPerSecond = ProgramFormatChoice.maximumFrameRate

    /// Builds the drawing coordinator.
    func makeCoordinator() -> Coordinator {
        Coordinator(source: source)
    }

    /// Creates the `MTKView`, configured for Core Image drawing at display
    /// rate.
    func makeNSView(context: Context) -> MTKView {
        let view = MTKView()
        view.device = context.coordinator.device
        view.delegate = context.coordinator
        // Core Image renders into the drawable's texture, so the framebuffer
        // must be readable/writable, not framebuffer-only.
        view.framebufferOnly = false
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        // Draw continuously at display rate, sampling the latest frame —
        // the program tick, not the view, paces the compositor.
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.preferredFramesPerSecond = Self.framesPerSecond(maximum: maximumFramesPerSecond)
        view.wantsLayer = true
        view.layer?.masksToBounds = true
        view.layer?.cornerRadius = cornerRadius
        return view
    }

    /// Hands the coordinator the current source. The coordinator pulls the
    /// latest frame from it each draw, so nothing else is pushed — but the
    /// source itself can change under a stable view identity: a layer row
    /// whose layer was rebound to another input keeps its row, and the
    /// coordinator made at creation would otherwise keep drawing the old
    /// input (found on the Library's first use, 2026-09-10).
    func updateNSView(_ nsView: MTKView, context: Context) {
        context.coordinator.source = source
        context.coordinator.overlays = overlays
        nsView.layer?.cornerRadius = cornerRadius
        nsView.preferredFramesPerSecond = Self.framesPerSecond(maximum: maximumFramesPerSecond)
    }

    /// The rate an `MTKView` samples at for a maximum: the maximum, or the
    /// display's rate when there is none.
    ///
    /// - Parameter maximum: The most samples a second, or nil for none.
    /// - Returns: The `MTKView`'s `preferredFramesPerSecond`.
    static func framesPerSecond(maximum: Int?) -> Int {
        maximum ?? displayFramesPerSecond
    }

    /// Draws the source's latest frame into the `MTKView`'s drawable with
    /// Core Image, GPU-resident. `@MainActor`: `MTKView` calls the delegate
    /// on the main run loop.
    @MainActor
    final class Coordinator: NSObject, MTKViewDelegate {
        /// The Metal device backing the view, from the shared render
        /// context.
        var device: MTLDevice? { renderContext.device }

        /// Where the draw loop samples its frame — replaced by
        /// ``MonitorView/updateNSView(_:context:)`` when the view's source
        /// changes. A new source that is empty gets the one cleared drawable
        /// an emptied source gets, so a rebound layer never shows the old
        /// input's last frame.
        var source: any MonitorFrameSource

        /// The monitor overlays drawn over the picture, replaced by
        /// ``MonitorView/updateNSView(_:context:)`` when the project's
        /// choices change.
        var overlays: MonitorOverlayLineup = .none

        /// The device, queue, and Core Image context shared by every
        /// monitor in the app.
        private let renderContext = MonitorRenderContext.shared

        /// Whether a frame is on the drawable right now. A draw that finds
        /// no frame and returns leaves whatever was last presented on
        /// screen, so when the source goes empty after showing frames
        /// (preview cleared) the monitor must present one cleared drawable
        /// — once, not at display rate for as long as it stays empty.
        private var hasPresentedFrame = false

        /// The source's ``MonitorFrameSource/pictureState`` when the picture
        /// on the drawable was drawn, or nil before the first draw and after
        /// the drawable is resized. A refresh that reads an equal state has
        /// nothing new to show and skips the draw.
        private var drawnPictureState: (any Equatable)?

        /// The overlays drawn with ``drawnPictureState``: the half of the
        /// drawn state the source cannot know, so a refresh after an overlay
        /// is turned on or off draws again even though the picture has not
        /// changed (ARCHITECTURE.md, "Monitor overlays").
        private var drawnOverlays: MonitorOverlayLineup?

        /// The audio levels drawn with ``drawnPictureState``: empty unless an
        /// overlay meters the monitor's sound, so only then does a change in
        /// the sound draw a still picture again.
        private var drawnAudioLevels: [MonitorOverlayContext.AudioLevel] = []

        /// Creates a coordinator sampling the given source.
        init(source: any MonitorFrameSource) {
            self.source = source
        }

        /// Forgets the picture drawn: a resized drawable must be drawn again
        /// at its new size even though the source has not changed.
        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            drawnPictureState = nil
            drawnOverlays = nil
        }

        /// Renders the source's current frame, aspect-fit and centered, into
        /// the drawable. Shows the black clear color while the source has no
        /// frame — before the first one arrives (for a multiview tile, until
        /// that input delivers), and for preview while no shot is staged: a
        /// source that empties after showing frames gets one cleared
        /// drawable, so a cleared preview never reads as a frozen picture.
        ///
        /// The frame is read, drawn, and dropped within this call: a monitor
        /// never accumulates frames, which would starve a capture
        /// framework's buffer pool (ARCHITECTURE.md, "Frame ownership across
        /// the `Input` seam", clause 4).
        ///
        /// A refresh whose picture state equals the one last drawn returns
        /// before reading the frame (``MonitorView``, "Drawing only a changed
        /// picture"). The state is recorded only once its picture is on the
        /// drawable, so a refresh that could not get a drawable is retried
        /// on the next one.
        func draw(in view: MTKView) {
            guard let commandQueue = renderContext.commandQueue else { return }
            let pictureState = source.pictureState
            let audioLevels = overlays.audioLevels()
            if let drawnPictureState, Self.isEqual(pictureState, drawnPictureState), drawnOverlays == overlays,
                drawnAudioLevels == audioLevels
            {
                return
            }
            guard let pixelBuffer = source.latest else {
                if clearIfNeeded(view, commandQueue: commandQueue) {
                    drawnPictureState = pictureState
                    drawnOverlays = overlays
                    drawnAudioLevels = audioLevels
                }
                return
            }
            guard
                let drawable = view.currentDrawable,
                let commandBuffer = commandQueue.makeCommandBuffer()
            else { return }

            let image = self.source.image(for: pixelBuffer)
            let source = image.extent
            let target = view.drawableSize
            guard source.width > 0, source.height > 0, target.width > 0, target.height > 0 else { return }

            let scale = min(target.width / source.width, target.height / source.height)
            let scaledWidth = source.width * scale
            let scaledHeight = source.height * scale
            let transform = CGAffineTransform(scaleX: scale, y: scale)
                .concatenating(
                    CGAffineTransform(
                        translationX: (target.width - scaledWidth) / 2,
                        y: (target.height - scaledHeight) / 2
                    )
                )
            let bounds = CGRect(origin: .zero, size: target)
            let fitted = image.transformed(by: transform)
            // The monitor overlays draw after the fit, at the drawable's
            // resolution, and only here: nothing they draw reaches the
            // program or a snapshot, which reads the source, not this.
            // They get the picture before the black goes under it, so Show
            // Alpha can show the frame's transparency.
            let pictureRect = CGRect(
                x: (target.width - scaledWidth) / 2, y: (target.height - scaledHeight) / 2,
                width: scaledWidth, height: scaledHeight)
            // Over opaque black covering the whole drawable: Core Image
            // writes only where the image has pixels, and a drawable is
            // reused from the swap chain, so a picture smaller than the
            // drawable (a cropped layer, a portrait input) or one with
            // transparent pixels (a Frame's rounded corners) would
            // otherwise leave the previous draws showing through as
            // ghosts. Every pixel is now defined on every draw.
            let drawn = overlays.render(
                over: fitted, canvasSize: source.size, pictureRect: pictureRect, drawableRect: bounds,
                backingScale: view.bounds.width > 0 ? target.width / view.bounds.width : 1, audioLevels: audioLevels
            )
            .composited(over: CIImage(color: CIColor(red: 0, green: 0, blue: 0)).cropped(to: bounds))

            renderContext.ciContext.render(
                drawn,
                to: drawable.texture,
                commandBuffer: commandBuffer,
                bounds: bounds,
                colorSpace: renderContext.colorSpace
            )
            commandBuffer.present(drawable)
            commandBuffer.commit()
            hasPresentedFrame = true
            drawnPictureState = pictureState
            drawnOverlays = overlays
            drawnAudioLevels = audioLevels
        }

        /// Presents one drawable holding only the view's clear color, if a
        /// frame is on screen — the view's own render pass descriptor loads
        /// with a clear, so an empty encoder is the whole job. A monitor
        /// that has never shown a frame is already black and skips this.
        ///
        /// - Parameters:
        ///   - view: The view whose drawable to clear.
        ///   - commandQueue: The queue the clearing command buffer comes from.
        /// - Returns: Whether the drawable now shows the clear color — true
        ///   when it already did — or false when no drawable could be had,
        ///   so the next refresh tries again.
        private func clearIfNeeded(_ view: MTKView, commandQueue: MTLCommandQueue) -> Bool {
            guard hasPresentedFrame else { return true }
            guard let descriptor = view.currentRenderPassDescriptor,
                let drawable = view.currentDrawable,
                let commandBuffer = commandQueue.makeCommandBuffer(),
                let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor)
            else { return false }
            encoder.endEncoding()
            commandBuffer.present(drawable)
            commandBuffer.commit()
            hasPresentedFrame = false
            return true
        }

        /// Whether two picture states are equal: false when they are of
        /// different types, which only a source swapped for another kind can
        /// produce — and that must draw.
        ///
        /// - Parameters:
        ///   - state: The state read now.
        ///   - drawn: The state last drawn.
        /// - Returns: Whether the two are the same picture.
        private static func isEqual<State: Equatable>(_ state: State, _ drawn: any Equatable) -> Bool {
            (drawn as? State) == state
        }
    }
}

/// One framed monitor: the `MTKView` over a frame source, letterboxed on
/// black, rounded, and badged with what it is showing.
///
/// Shared by the main window's program and preview monitors, every multiview
/// tile, and the shot bank's tiles, so the surfaces cannot drift in how a
/// monitor reads — the lesson `MeterCapsule` learned on the audio side.
struct MonitorTile<Overlay: View>: View {
    /// Where the monitor reads its frames.
    let source: any MonitorFrameSource

    /// What this monitor is showing — a bus name, or an input's name — worn
    /// as a badge on the picture, or nil for no badge. The shot bank passes
    /// nil: its tiles are captioned beneath, the way the main window's
    /// monitors are captioned with the shot they show, so a small thumbnail
    /// is not half covered by its own name.
    let label: Text?

    /// The badge's tint. Unused when ``label`` is nil.
    let badgeTint: Color

    /// The **tally** border's tint, or nil for no border (GLOSSARY.md,
    /// "Tally"). The main window's two monitors pass nil: their position
    /// and their labels already say which bus is which, so a border would
    /// carry no information there. Multiview tiles are interchangeable, so
    /// the border is what makes an on-air input findable at a glance. The
    /// bus monitors' tally edge, when the operator wants one, is the Tally
    /// Border monitor overlay instead, drawn into the picture through
    /// ``overlays``.
    var borderTint: Color?

    /// The tally border's width in points: the project's one tally width
    /// (``EngineModel/tallyBorderLineWidth(displayScale:)``, a hairline
    /// resolved to one device pixel), so a tile's edge matches the
    /// bus monitors' Tally Border overlay. Unused when ``borderTint`` is nil.
    var borderWidth: CGFloat

    /// A state badge shown opposite the label, or nil for none — the
    /// program monitor's "faded to black" indicator. It exists because the
    /// program monitor deliberately *does* go black with the program
    /// (ARCHITECTURE.md, "Fade to black"), so without it a black monitor
    /// would be indistinguishable from a dead compositor.
    var statusBadge: Text?

    /// The corner radius of the picture and its tally border: 8 for the
    /// multiview, the bank, and the layer monitor; the layer list's row
    /// thumbnails pass a smaller one, since 8 on a 20-point tile is a pill;
    /// and the preview and program monitors — in the main window and in
    /// the multiview alike — pass **zero** (Larry, 2026-09-13) — a monitor shows the exact pixels going to air,
    /// corners included, as Final Cut's Viewer and every switcher's program
    /// pane do, and a rounded corner would hide the very pixels where a
    /// lower-third edge or a safe-area overshoot shows.
    var cornerRadius: CGFloat = 8

    /// The most times a second the picture is sampled, or nil for the
    /// display's rate: ``MonitorView/thumbnailFramesPerSecond`` for the shot
    /// bank, the layer rows, and the input grid; nil for program, preview,
    /// and the layer monitor.
    var maximumFramesPerSecond: Int?

    /// The picture's width over its height — the program's
    /// (``EngineModel/programAspectRatio``), so every tile is the shape of
    /// the canvas it monitors whatever the project's format is; a portrait
    /// program gets portrait tiles (ARCHITECTURE.md, "The program format as
    /// a project setting").
    let aspectRatio: Double

    /// The monitor overlays drawn into the picture (ARCHITECTURE.md,
    /// "Monitor overlays"): the program and preview monitors, the input
    /// tiles, and the layer monitor pass their choices
    /// (``EngineModel/monitorOverlayLineup(for:tally:)``); the shot bank
    /// and the layer rows draw none.
    var monitorOverlays: MonitorOverlayLineup = .none

    /// Interactive content drawn over the video — the layer handles the
    /// main window's monitors carry (``LayerHandlesOverlay``). It sits on
    /// the fitted program-shaped rect, *inside* the tile's flexible frame,
    /// so its bounds are the program's and a normalized layer frame maps
    /// onto it by one scale. Every other tile passes nothing.
    @ViewBuilder let overlay: () -> Overlay

    /// Creates a tile with content over the video.
    ///
    /// - Parameters:
    ///   - source: Where the monitor reads its frames.
    ///   - label: The badge worn on the picture, or nil for none.
    ///   - badgeTint: The badge's tint.
    ///   - aspectRatio: The picture's width over height — the program's.
    ///   - borderTint: The tally border's tint, or nil for no border.
    ///   - borderWidth: The tally border's width in points (default: the
    ///     Tally Border overlay's default).
    ///   - statusBadge: A state badge opposite the label, or nil.
    ///   - cornerRadius: The picture's corner radius (default 8).
    ///   - maximumFramesPerSecond: The most samples a second, or nil for the
    ///     display's rate (default).
    ///   - monitorOverlays: The monitor overlays drawn into the picture
    ///     (default: none).
    ///   - overlay: The content drawn over the fitted video rect.
    init(
        source: any MonitorFrameSource,
        label: Text?,
        badgeTint: Color,
        aspectRatio: Double,
        borderTint: Color? = nil,
        borderWidth: CGFloat = CGFloat(TallyBorderOverlayProvider.defaultWidth),
        statusBadge: Text? = nil,
        cornerRadius: CGFloat = 8,
        maximumFramesPerSecond: Int? = nil,
        monitorOverlays: MonitorOverlayLineup = .none,
        @ViewBuilder overlay: @escaping () -> Overlay
    ) {
        self.source = source
        self.label = label
        self.badgeTint = badgeTint
        self.aspectRatio = aspectRatio
        self.borderTint = borderTint
        self.borderWidth = borderWidth
        self.statusBadge = statusBadge
        self.cornerRadius = cornerRadius
        self.maximumFramesPerSecond = maximumFramesPerSecond
        self.monitorOverlays = monitorOverlays
        self.overlay = overlay
    }

    /// The monitor: video (rounded on its own layer — see
    /// ``MonitorView/cornerRadius``), its overlay, tally border, then badge.
    var body: some View {
        MonitorView(
            source: source, cornerRadius: cornerRadius, maximumFramesPerSecond: maximumFramesPerSecond,
            overlays: monitorOverlays
        )
        .aspectRatio(aspectRatio, contentMode: .fit)
        .overlay { overlay() }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .clipShape(.rect(cornerRadius: cornerRadius))
        .overlay {
            if let borderTint {
                RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(borderTint, lineWidth: borderWidth)
            }
        }
        .overlay(alignment: .topLeading) {
            if let label {
                label
                    .font(.caption.weight(.semibold))
                    .padding(6)
                    .background(badgeTint.opacity(0.85), in: .capsule)
                    .foregroundStyle(.white)
                    .padding(8)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let statusBadge {
                statusBadge
                    .font(.caption.weight(.semibold))
                    .padding(6)
                    .background(.red.opacity(0.85), in: .capsule)
                    .foregroundStyle(.white)
                    .padding(8)
            }
        }
    }
}

extension MonitorTile where Overlay == EmptyView {
    /// Creates a tile with nothing over the video — every tile but the main
    /// window's two monitors.
    ///
    /// - Parameters:
    ///   - source: Where the monitor reads its frames.
    ///   - label: The badge worn on the picture, or nil for none.
    ///   - badgeTint: The badge's tint.
    ///   - aspectRatio: The picture's width over height — the program's.
    ///   - borderTint: The tally border's tint, or nil for no border.
    ///   - borderWidth: The tally border's width in points (default: the
    ///     Tally Border overlay's default).
    ///   - statusBadge: A state badge opposite the label, or nil.
    ///   - cornerRadius: The picture's corner radius (default 8).
    ///   - maximumFramesPerSecond: The most samples a second, or nil for the
    ///     display's rate (default).
    ///   - monitorOverlays: The monitor overlays drawn into the picture
    ///     (default: none).
    init(
        source: any MonitorFrameSource,
        label: Text?,
        badgeTint: Color,
        aspectRatio: Double,
        borderTint: Color? = nil,
        borderWidth: CGFloat = CGFloat(TallyBorderOverlayProvider.defaultWidth),
        statusBadge: Text? = nil,
        cornerRadius: CGFloat = 8,
        maximumFramesPerSecond: Int? = nil,
        monitorOverlays: MonitorOverlayLineup = .none
    ) {
        self.init(
            source: source, label: label, badgeTint: badgeTint, aspectRatio: aspectRatio, borderTint: borderTint,
            borderWidth: borderWidth, statusBadge: statusBadge, cornerRadius: cornerRadius,
            maximumFramesPerSecond: maximumFramesPerSecond,
            monitorOverlays: monitorOverlays
        ) {
            EmptyView()
        }
    }
}
