//
//  TallyBorderOverlay.swift
//  TingraMonitorPlugIns
//
//  Created by Larry Aasen on 2026-11-14.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import CoreImage
import TingraPlugInKit

/// The tally border's provider: the monitor's tally as a border round its
/// picture, red on program and green on preview (GLOSSARY.md, "Tally"), the
/// edge the multiview's input tiles already wear. On by default (PLUGINS.md,
/// Decision 55).
public struct TallyBorderOverlayProvider: MonitorOverlayProvider {
    /// The tally border's stable identifier.
    public static let overlayID = MonitorOverlayID(rawValue: "tallyBorder")

    /// The provider's stable identifier.
    public let id = Self.overlayID

    /// The user-facing name.
    public let name = "Tally Border"

    /// A guide: drawn over the picture.
    public let stage = MonitorOverlayStage.guide

    /// The border's default width in points: one, the hairline that marks
    /// the bus without covering the picture's edge. The app strokes every
    /// tally border it draws itself, the shot bank's and the multiview
    /// tiles', at this overlay's width too, so a tally edge is one width
    /// everywhere.
    public static let defaultWidth: Double = 1

    /// The persisted parameter key of the border's width.
    public static let widthKey = "width"

    /// The widths accepted, in points.
    public static let widthRange: ClosedRange<Double> = 1...8

    /// The persisted parameter key of the hairline switch.
    public static let hairlineKey = "hairline"

    /// The border's width, and whether it is a **hairline** instead: one
    /// device pixel on any display, half a point on a Retina display, where
    /// a one-point border is two pixels. A switch beside the width rather
    /// than a width of its own, because a pixel is not a fixed number of
    /// points; while it is on the stored width is kept, for when it is
    /// turned off. Its colors are the tally's, the same everywhere a tally
    /// is shown, so they are not settings.
    public var parameters: [Parameter] {
        [
            Parameter(
                key: Self.widthKey, name: "Width", range: Self.widthRange, defaultValue: Self.defaultWidth,
                unit: "pt"),
            Parameter(key: Self.hairlineKey, name: "Hairline", defaultIsOn: false),
        ]
    }

    /// Whether the stored values draw the border as a hairline: `false` for
    /// an absent or ill-shaped value.
    ///
    /// - Parameter parameters: The overlay's stored values.
    /// - Returns: Whether the border is one device pixel wide.
    public static func isHairline(in parameters: [String: JSONValue]) -> Bool {
        parameters[hairlineKey]?.boolValue ?? false
    }

    /// A stored width as drawn: clamped to ``widthRange``, or
    /// ``defaultWidth`` for an absent or ill-shaped value.
    ///
    /// - Parameter parameters: The overlay's stored values.
    /// - Returns: The width in points.
    public static func width(in parameters: [String: JSONValue]) -> Double {
        guard let value = parameters[widthKey]?.doubleValue else { return defaultWidth }
        return widthRange.clamped(value)
    }

    /// Creates the provider.
    public init() {}

    /// Makes one monitor's border at the payload's width.
    public func makeOverlay(parameters: [String: JSONValue]) -> any MonitorOverlay {
        var overlay = TallyBorderOverlay()
        overlay.setParameters(parameters)
        return overlay
    }
}

/// A border inside the picture's edge, one point unless the project says
/// otherwise (a wider one, or a one-pixel hairline), in the tally's color;
/// nothing for an unlit tally.
struct TallyBorderOverlay: MonitorOverlay {
    /// The border's width in points.
    private(set) var width = CGFloat(TallyBorderOverlayProvider.defaultWidth)

    /// Whether the border is a hairline, one drawable pixel wide, in place
    /// of ``width``.
    private(set) var isHairline = false

    /// The program tally's red.
    static let programColor = ParameterColor(red: 1, green: 0.23, blue: 0.19)

    /// The preview tally's green.
    static let previewColor = ParameterColor(red: 0.2, green: 0.78, blue: 0.35)

    /// Reads the width, clamped to its range, and the hairline switch; an
    /// absent or ill-shaped key keeps its value.
    mutating func setParameters(_ parameters: [String: JSONValue]) {
        if let value = parameters[TallyBorderOverlayProvider.widthKey]?.doubleValue {
            width = CGFloat(TallyBorderOverlayProvider.widthRange.clamped(value))
        }
        if let value = parameters[TallyBorderOverlayProvider.hairlineKey]?.boolValue {
            isHairline = value
        }
    }

    /// The border's width in drawable pixels for a draw: one for a
    /// hairline, and otherwise ``width`` at the display's backing scale.
    ///
    /// - Parameter context: The monitor's draw.
    /// - Returns: The width in pixels.
    func lineWidth(in context: MonitorOverlayContext) -> CGFloat {
        isHairline ? 1 : GuideDrawing.pixels(width, in: context)
    }

    /// Draws the border in the tally's color.
    func render(over picture: CIImage, in context: MonitorOverlayContext) -> CIImage {
        guard let color = Self.color(for: context.tally) else { return picture }
        let strips = MonitorGuideGeometry.outline(of: context.pictureRect, lineWidth: lineWidth(in: context))
        return GuideDrawing.fill(strips, color: color, over: picture)
    }

    /// The border color for a tally, or `nil` for none.
    ///
    /// - Parameter tally: The monitor's tally.
    /// - Returns: Red for program, green for preview, `nil` when unlit.
    static func color(for tally: MonitorOverlayContext.Tally) -> ParameterColor? {
        switch tally {
        case .program: programColor
        case .preview: previewColor
        case .unlit: nil
        @unknown default: nil
        }
    }
}
