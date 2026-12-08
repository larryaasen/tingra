//
//  render-tingra.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-08.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

// The source of Tingra's app icon: a silver T-bar, the transition lever of a video switcher, set
// in a raised block. SceneKit builds the scene in code and renders it with physically based
// materials, so this script is the 3D source; there is no separate model file. Run it as a script:
//
//     swift docs/app-icons/render-tingra.swift [preset] [output.png] [--usdz scene.usdz]
//
// The presets are the variants tried while designing the icon (see `Preset.all`):
//
//     blue-rod     The shipped icon: the T-bar and its shadow on a transparent layer.
//     blue-keel    The same layer, with a ridged blade in place of the rod.
//     gray-rod     A brushed gunmetal panel behind the T-bar, full bleed, with the rod.
//     gray-keel    The gunmetal panel with the ridged blade.
//     gray-blade   The gunmetal panel with a flat dark blade, the icon before the blue.
//
// With no preset it renders blue-rod. With no output it writes <preset>.png beside this file.
//
// A blue preset writes a transparent layer. Its blue is not in the render: Icon Composer fills
// the icon with a linear gradient from #54ABFF at the top to #2B83FF at the bottom (sRGB), set in
// the `.icon` file's icon.json. The shipped icon is apps/tingra-app/tingra-app/AppIcon.icon:
// render blue-rod and copy the PNG over AppIcon.icon/Assets/tbar.png. A gray preset writes opaque
// full-bleed art with darkened edges; Icon Composer masks it either way, and Xcode generates the
// shaped icons older macOS versions use.
//
// `--usdz` also writes the scene as a USDZ file, which Preview, Reality Composer, and Blender
// open, for anyone who wants to work on the model itself. A blue preset's panel only catches
// shadows when rendered, so the export gives it a matte blue instead.
//
// The block is short and the handle long so the T-bar's bounding box is square, which gives it
// the same margin on all four sides once the camera centers it.

import AppKit
import Metal
import SceneKit

/// What sits behind the T-bar.
enum Panel {
    /// Brushed gunmetal at this grey level, rendered full bleed with darkened edges.
    case brushed(CGFloat)
    /// Nothing: the panel only catches the T-bar's shadow, over a transparent background.
    case clear
}

/// What joins the handle to the block.
enum Lever {
    /// A flat, beveled dark fin that narrows to a stem where it enters the slot.
    case blade
    /// A silver fin with a center ridge, so one side catches the light and the other falls into shade.
    case keel
    /// A round silver rod, with no edges anywhere.
    case rod
}

/// One variant of the icon.
struct Preset {
    let name: String
    let panel: Panel
    let lever: Lever

    static let all: [Preset] = [
        Preset(name: "blue-rod", panel: .clear, lever: .rod),
        Preset(name: "blue-keel", panel: .clear, lever: .keel),
        Preset(name: "gray-rod", panel: .brushed(0.32), lever: .rod),
        Preset(name: "gray-keel", panel: .brushed(0.32), lever: .keel),
        Preset(name: "gray-blade", panel: .brushed(0.32), lever: .blade),
    ]
}

var arguments = Array(CommandLine.arguments.dropFirst())
var usdzPath: String?
if let flag = arguments.firstIndex(of: "--usdz") {
    guard flag + 1 < arguments.count else { fatalError("--usdz needs a path") }
    usdzPath = arguments[flag + 1]
    arguments.removeSubrange(flag...(flag + 1))
}
let presetName = arguments.first ?? "blue-rod"
guard let preset = Preset.all.first(where: { $0.name == presetName }) else {
    fatalError("unknown preset \(presetName); use one of \(Preset.all.map(\.name).joined(separator: ", "))")
}
let out =
    arguments.count > 1
    ? arguments[1]
    : URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("\(preset.name).png").path

/// The SceneKit render size; it is downsampled to `iconSize` for smoother edges.
let renderSize = 1648
/// The icon's edge length in pixels.
let iconSize = 1024
/// Height of the raised block; its top edge stays put as this changes.
let plinthH: CGFloat = 1.40
/// Length of the handle relative to its modeled size.
let handleScale: CGFloat = 1.18
/// How far the camera sits above the T-bar's center, which centers it vertically in the frame.
let camDY: CGFloat = 0.02

/// A seeded generator, so every run draws the same brushed streaks.
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// Studio environment: dark room, a large soft box overhead-front, a thin rim strip behind.
func environment() -> NSImage {
    let w = 2048
    let h = 1024
    let img = NSImage(size: NSSize(width: w, height: h))
    img.lockFocus()
    let g = NSGradient(
        colors: [NSColor(white: 0.55, alpha: 1), NSColor(white: 0.10, alpha: 1), NSColor(white: 0.0, alpha: 1)],
        atLocations: [0, 0.5, 1], colorSpace: .deviceRGB)
    g?.draw(in: NSRect(x: 0, y: 0, width: w, height: h), angle: -90)
    NSColor(white: 1.0, alpha: 1).setFill()
    // The key soft box, then the rim strips.
    NSBezierPath(roundedRect: NSRect(x: 760, y: 700, width: 560, height: 220), xRadius: 50, yRadius: 50).fill()
    NSBezierPath(rect: NSRect(x: 1560, y: 520, width: 420, height: 46)).fill()
    NSBezierPath(rect: NSRect(x: 40, y: 540, width: 380, height: 40)).fill()
    img.unlockFocus()
    return img
}

func pbr(_ color: NSColor, metal: CGFloat, rough: CGFloat) -> SCNMaterial {
    let m = SCNMaterial()
    m.lightingModel = .physicallyBased
    m.diffuse.contents = color
    m.metalness.contents = metal
    m.roughness.contents = rough
    return m
}

func brushed(_ base: CGFloat, spread: CGFloat, vertical: Bool = false) -> NSImage {
    let w = 1024
    let h = 1024
    let img = NSImage(size: NSSize(width: w, height: h))
    img.lockFocus()
    NSColor(white: base, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: w, height: h).fill()
    var rng = SplitMix64(state: UInt64(base * 1000))
    for _ in 0..<5000 {
        NSColor(white: base + CGFloat.random(in: -spread...spread, using: &rng), alpha: 0.5).setFill()
        let a = CGFloat.random(in: 0..<CGFloat(vertical ? w : h), using: &rng)
        let len = CGFloat.random(in: 80...700, using: &rng)
        let off = CGFloat.random(in: 0..<CGFloat(w), using: &rng)
        (vertical ? NSRect(x: a, y: off, width: 1.2, height: len) : NSRect(x: off, y: a, width: len, height: 1.2))
            .fill()
    }
    img.unlockFocus()
    return img
}

/// The handle's brushed silver, which the keel and rod share so the T-bar reads as one piece.
func silver(metal: CGFloat, rough: CGFloat) -> SCNMaterial {
    let m = pbr(NSColor(white: 0.82, alpha: 1), metal: metal, rough: rough)
    m.diffuse.contents = brushed(0.82, spread: 0.12, vertical: true)
    return m
}

/// A quarter-round chamfer profile, for soft rounded bevels.
func roundBevel() -> NSBezierPath {
    let bevel = NSBezierPath()
    bevel.move(to: NSPoint(x: 0, y: 1))
    bevel.curve(to: NSPoint(x: 1, y: 0), controlPoint1: NSPoint(x: 0.55, y: 1), controlPoint2: NSPoint(x: 1, y: 0.55))
    bevel.flatness = 0.01
    return bevel
}

let scene = SCNScene()
scene.lightingEnvironment.contents = environment()
scene.lightingEnvironment.intensity = 2.2

// Panel: the switcher's control surface, or for a clear preset a surface that only catches shadows.
let panel = SCNNode(geometry: SCNBox(width: 6, height: 6, length: 0.2, chamferRadius: 0))
switch preset.panel {
case .brushed(let shade):
    scene.background.contents = NSColor.black
    panel.geometry?.firstMaterial = pbr(
        NSColor(calibratedRed: 0.13, green: 0.14, blue: 0.16, alpha: 1), metal: 0.35, rough: 0.5)
    panel.geometry?.firstMaterial?.diffuse.contents = brushed(shade, spread: 0.035)
case .clear:
    scene.background.contents = NSColor.clear
    panel.geometry?.firstMaterial = SCNMaterial()
    panel.geometry?.firstMaterial?.lightingModel = .shadowOnly
}
panel.position = SCNVector3(0, 0, -0.1)
scene.rootNode.addChildNode(panel)

// Plinth: a raised block the T-bar sits in, rising a little above the panel with rounded bevels.
let plinthTop: CGFloat = 0.22
let plinthPath = NSBezierPath(
    roundedRect: NSRect(x: -0.45, y: -plinthH / 2, width: 0.90, height: plinthH), xRadius: 0.16, yRadius: 0.16)
plinthPath.flatness = 0.002
let plinthShape = SCNShape(path: plinthPath, extrusionDepth: plinthTop * 2)
plinthShape.chamferRadius = 0.06
plinthShape.chamferMode = .front
plinthShape.chamferProfile = roundBevel()
let plinth = SCNNode(geometry: plinthShape)
plinth.geometry?.firstMaterial = pbr(
    NSColor(calibratedRed: 0.16, green: 0.17, blue: 0.19, alpha: 1), metal: 0.45, rough: 0.45)
plinth.geometry?.firstMaterial?.diffuse.contents = brushed(0.19, spread: 0.035)
let plinthY = 0.34 - plinthH / 2
plinth.position = SCNVector3(0, plinthY, 0)
scene.rootNode.addChildNode(plinth)

// Slot: a raised bezel with a recessed black channel. Beside the thin rod a glossy bezel shows a
// glint either side of it that reads as a cross, so the rod presets give it a duller finish.
let bezel = SCNNode(geometry: SCNBox(width: 0.30, height: plinthH - 0.20, length: 0.05, chamferRadius: 0.025))
bezel.geometry?.firstMaterial =
    preset.lever == .rod
    ? pbr(NSColor(white: 0.30, alpha: 1), metal: 0.6, rough: 0.55)
    : pbr(NSColor(white: 0.30, alpha: 1), metal: 0.9, rough: 0.28)
bezel.position = SCNVector3(0, plinthY, plinthTop)
scene.rootNode.addChildNode(bezel)
let channel = SCNNode(geometry: SCNBox(width: 0.13, height: plinthH - 0.36, length: 0.06, chamferRadius: 0.05))
channel.geometry?.firstMaterial = pbr(NSColor(white: 0.015, alpha: 1), metal: 0.0, rough: 0.9)
channel.position = SCNVector3(0, plinthY, plinthTop + 0.004)
scene.rootNode.addChildNode(channel)

// Lever: its path runs from a pivot under the panel, up through the slot, toward the viewer. The
// node's local y axis runs along that path, and its local z axis faces the camera.
let p0 = SCNVector3(0, -0.62, -0.62)
let p1 = SCNVector3(0, 0.50, 0.72)
let dy = p1.y - p0.y
let dz = p1.z - p0.z
let len = sqrt(dy * dy + dz * dz)
let half = len / 2
let stem: CGFloat = 0.055
let top: CGFloat = 0.19
let lever = SCNNode()
switch preset.lever {
case .blade:
    let profile = NSBezierPath()
    profile.move(to: NSPoint(x: -stem, y: -half))
    profile.line(to: NSPoint(x: stem, y: -half))
    profile.line(to: NSPoint(x: stem, y: 0.25))
    profile.line(to: NSPoint(x: top, y: half - 0.10))
    profile.line(to: NSPoint(x: top, y: half))
    profile.line(to: NSPoint(x: -top, y: half))
    profile.line(to: NSPoint(x: -top, y: half - 0.10))
    profile.line(to: NSPoint(x: -stem, y: 0.25))
    profile.close()
    profile.flatness = 0.002
    let blade = SCNShape(path: profile, extrusionDepth: 0.12)
    blade.chamferRadius = 0.045
    blade.chamferMode = .both
    blade.chamferProfile = roundBevel()
    blade.firstMaterial = pbr(NSColor(white: 0.26, alpha: 1), metal: 0.6, rough: 0.30)
    lever.geometry = blade
case .keel:
    let material = silver(metal: 0.75, rough: 0.30)
    let ridge: CGFloat = 20 * .pi / 180
    for side in [-1.0, 1.0] {
        let s = CGFloat(side)
        // Each half reaches a little past center, so the seam's bevel is buried in the other half
        // and the ridge stays a crisp line.
        let seam = -s * 0.03
        let path = NSBezierPath()
        path.move(to: NSPoint(x: seam, y: 0.24))
        path.line(to: NSPoint(x: s * stem, y: 0.24))
        path.line(to: NSPoint(x: s * stem, y: 0.25))
        path.line(to: NSPoint(x: s * top, y: half - 0.10))
        path.line(to: NSPoint(x: s * top, y: half))
        path.line(to: NSPoint(x: seam, y: half))
        path.close()
        path.flatness = 0.002
        let shape = SCNShape(path: path, extrusionDepth: 0.10)
        shape.chamferRadius = 0.02
        shape.chamferMode = .both
        shape.chamferProfile = roundBevel()
        shape.firstMaterial = material
        let halfNode = SCNNode(geometry: shape)
        halfNode.eulerAngles.y = -s * ridge
        halfNode.categoryBitMask = 1 | 2
        lever.addChildNode(halfNode)
    }
    // The stem below the wedge stays one straight piece, so the tip has no seam.
    let stemShape = SCNShape(
        path: NSBezierPath(rect: NSRect(x: -stem, y: -half, width: stem * 2, height: half + 0.27)),
        extrusionDepth: 0.10)
    stemShape.chamferRadius = 0.02
    stemShape.chamferMode = .both
    stemShape.chamferProfile = roundBevel()
    stemShape.firstMaterial = material
    let stemNode = SCNNode(geometry: stemShape)
    stemNode.categoryBitMask = 1 | 2
    lever.addChildNode(stemNode)
case .rod:
    let rod = SCNCapsule(capRadius: 0.06, height: len)
    rod.firstMaterial = silver(metal: 0.9, rough: 0.40)
    lever.geometry = rod
}
lever.categoryBitMask = 1 | 2
lever.position = SCNVector3(0, (p0.y + p1.y) / 2, (p0.z + p1.z) / 2)
lever.eulerAngles.x = atan2(dz, dy)
scene.rootNode.addChildNode(lever)

// Handle: the T. Brushed aluminium throughout, with polished collars where the grips meet the body.
let handle = SCNNode()
handle.position = p1
let body = SCNNode(geometry: SCNCapsule(capRadius: 0.125, height: 1.16))
body.geometry?.firstMaterial = pbr(NSColor(white: 0.85, alpha: 1), metal: 1.0, rough: 0.26)
body.geometry?.firstMaterial?.diffuse.contents = brushed(0.82, spread: 0.12, vertical: true)
body.eulerAngles.z = .pi / 2
handle.addChildNode(body)
for side in [-1.0, 1.0] {
    let grip = SCNNode(geometry: SCNCapsule(capRadius: 0.132, height: 0.36))
    grip.geometry?.firstMaterial = pbr(NSColor(white: 0.85, alpha: 1), metal: 1.0, rough: 0.26)
    grip.geometry?.firstMaterial?.diffuse.contents = brushed(0.82, spread: 0.12, vertical: true)
    grip.eulerAngles.z = .pi / 2
    grip.position = SCNVector3(CGFloat(side) * 0.42, 0, 0)
    handle.addChildNode(grip)
    let collar = SCNNode(geometry: SCNCylinder(radius: 0.137, height: 0.03))
    collar.geometry?.firstMaterial = pbr(NSColor(white: 0.95, alpha: 1), metal: 1.0, rough: 0.1)
    collar.eulerAngles.z = .pi / 2
    collar.position = SCNVector3(CGFloat(side) * 0.235, 0, 0)
    handle.addChildNode(collar)
}

handle.eulerAngles.x = -0.25
handle.scale = SCNVector3(handleScale, 1, 1)
scene.rootNode.addChildNode(handle)

// Key light with soft shadows onto the panel. A fixed shadow projection keeps the bottom of the
// panel out of the shadow map's edge, which a clear panel would otherwise show as a dark band.
let key = SCNNode()
key.light = SCNLight()
key.light?.type = .directional
key.light?.intensity = 1100
key.light?.castsShadow = true
key.light?.shadowRadius = 30
key.light?.shadowSampleCount = 32
key.light?.shadowMapSize = CGSize(width: 4096, height: 4096)
key.light?.shadowMode = .forward
key.light?.shadowColor = NSColor(white: 0, alpha: 0.55)
key.light?.automaticallyAdjustsShadowProjection = false
key.light?.shadowBias = 1
key.light?.orthographicScale = 3
key.light?.zNear = 0.1
key.light?.zFar = 20
key.position = SCNVector3(-0.3, 3.2, 4.6)
key.look(at: SCNVector3(0, 0, 0))
scene.rootNode.addChildNode(key)

// A light only the lever receives. The blade faces down toward the panel, so this lifts its face
// and rims its bevels; the keel is lit from the right so its two faces part; and the rod is lit
// low and from behind, along its axis, the one direction whose highlight runs down its length.
let leverLight = SCNNode()
leverLight.light = SCNLight()
leverLight.light?.type = .directional
leverLight.light?.categoryBitMask = 2
switch preset.lever {
case .blade:
    leverLight.light?.intensity = 700
    leverLight.position = SCNVector3(1.2, -2.0, 4.0)
case .keel:
    leverLight.light?.intensity = 1100
    leverLight.position = SCNVector3(3.0, -2.0, 4.0)
case .rod:
    leverLight.light?.intensity = 90
    leverLight.position = SCNVector3(1.5, -4.25, -2.15)
}
leverLight.look(at: SCNVector3(0, 0.2, 0.4))
scene.rootNode.addChildNode(leverLight)
let fill = SCNNode()
fill.light = SCNLight()
fill.light?.type = .ambient
fill.light?.intensity = 120
scene.rootNode.addChildNode(fill)

let cam = SCNNode()
cam.camera = SCNCamera()
cam.camera?.fieldOfView = 24
cam.camera?.wantsHDR = true
cam.camera?.exposureOffset = 0.2
// Straight on, tilted down but never turned sideways: any sideways turn makes the panel's
// horizontal brushing recede at an angle and leaves the T-bar looking rotated.
cam.position = SCNVector3(0, 0.95 + camDY, 5.6)
cam.look(at: SCNVector3(0, -0.22 + camDY, 0.2))
scene.rootNode.addChildNode(cam)

guard let device = MTLCreateSystemDefaultDevice() else { fatalError("No Metal device") }
let renderer = SCNRenderer(device: device, options: nil)
renderer.scene = scene
renderer.pointOfView = cam
let snapshot = renderer.snapshot(
    atTime: 0, with: CGSize(width: renderSize, height: renderSize), antialiasingMode: .multisampling16X)
guard let rendered = snapshot.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fatalError("render failed")
}

// Downsample. Full-bleed art then gets its edges darkened like a panel lit from above: a soft
// ellipse a little above center stays full brightness and the falloff reaches 45 percent darker in
// the far corners. A clear layer keeps its transparency and gets no falloff.
let s = CGFloat(iconSize)
let isClear: Bool
if case .clear = preset.panel { isClear = true } else { isClear = false }
guard
    let ctx = CGContext(
        data: nil, width: iconSize, height: iconSize, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: isClear ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue)
else { fatalError("context failed") }
ctx.interpolationQuality = .high
ctx.draw(rendered, in: CGRect(x: 0, y: 0, width: s, height: s))
if !isClear {
    let radius = 0.82 * s
    let sigma = 0.17 * s
    func darkness(_ d: CGFloat) -> CGFloat { 0.45 * (1 - 0.5 * erfc((d - radius) / (sigma * sqrt(2)))) }
    let stops = (0...24).map { CGFloat($0) / 24 }
    let reach = radius + 3 * sigma
    let colors = stops.map { NSColor(white: 0, alpha: darkness($0 * reach)).cgColor } as CFArray
    guard let falloff = CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: colors, locations: stops)
    else { fatalError("gradient failed") }
    ctx.saveGState()
    ctx.translateBy(x: s / 2, y: s * 0.54)
    ctx.scaleBy(x: 1, y: 1.012)
    ctx.drawRadialGradient(
        falloff, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: reach,
        options: .drawsAfterEndLocation)
    ctx.restoreGState()
}

guard let icon = ctx.makeImage() else { fatalError("encode failed") }
let png = NSBitmapImageRep(cgImage: icon).representation(using: .png, properties: [:])
guard let png else { fatalError("encode failed") }
try png.write(to: URL(fileURLWithPath: out))
print("wrote", out)

if let usdzPath {
    if isClear {
        // A shadow-only surface has nothing to export; stand in the icon's blue as a matte panel.
        panel.geometry?.firstMaterial = pbr(
            NSColor(srgbRed: 0.25, green: 0.59, blue: 1.0, alpha: 1), metal: 0, rough: 0.8)
    }
    guard scene.write(to: URL(fileURLWithPath: usdzPath), options: nil, delegate: nil, progressHandler: nil) else {
        fatalError("USDZ export failed")
    }
    print("wrote", usdzPath)
}
