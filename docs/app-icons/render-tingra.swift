//
//  render-tingra.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-08.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

// The source of Tingra's app icon: a silver T-bar, the transition lever of a video switcher, set
// in a raised block on a brushed gunmetal panel. SceneKit renders it with physically based
// materials, then Core Graphics darkens the edges and writes a 1024 x 1024 PNG. Run it as a script:
//
//     swift docs/app-icons/render-tingra.swift [output.png]
//
// With no argument it writes tingra.png beside this file. Copy that into
// apps/tingra-app/tingra-app/AppIcon.icon/Assets, the Icon Composer file the app builds its icon
// from. The art is full bleed with no transparency: Icon Composer masks it, and Xcode generates
// the shaped icons older macOS versions use. The block is short and the handle long so the
// T-bar's bounding box is square, which gives it the same margin on all four sides once the
// camera centers it.

import AppKit
import Metal
import SceneKit

let out =
    CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("tingra.png").path
/// The SceneKit render size; it is downsampled to `iconSize` for smoother edges.
let renderSize = 1648
/// The icon's edge length in pixels.
let iconSize = 1024
/// Grey level of the brushed panel behind the block.
let panelShade: CGFloat = 0.32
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

let scene = SCNScene()
scene.lightingEnvironment.contents = environment()
scene.lightingEnvironment.intensity = 2.2
scene.background.contents = NSColor.black

// Panel: dark anodized aluminium, the switcher's control surface.
let panel = SCNNode(geometry: SCNBox(width: 6, height: 6, length: 0.2, chamferRadius: 0))
panel.geometry?.firstMaterial = pbr(
    NSColor(calibratedRed: 0.13, green: 0.14, blue: 0.16, alpha: 1), metal: 0.35, rough: 0.5)
panel.geometry?.firstMaterial?.diffuse.contents = brushed(panelShade, spread: 0.035)
panel.geometry?.firstMaterial?.diffuse.contentsTransform = SCNMatrix4MakeScale(1, 1, 1)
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
let plinthBevel = NSBezierPath()
plinthBevel.move(to: NSPoint(x: 0, y: 1))
plinthBevel.curve(to: NSPoint(x: 1, y: 0), controlPoint1: NSPoint(x: 0.55, y: 1), controlPoint2: NSPoint(x: 1, y: 0.55))
plinthBevel.flatness = 0.01
plinthShape.chamferProfile = plinthBevel
let plinth = SCNNode(geometry: plinthShape)
plinth.geometry?.firstMaterial = pbr(
    NSColor(calibratedRed: 0.16, green: 0.17, blue: 0.19, alpha: 1), metal: 0.45, rough: 0.45)
plinth.geometry?.firstMaterial?.diffuse.contents = brushed(0.19, spread: 0.035)
let plinthY = 0.34 - plinthH / 2
plinth.position = SCNVector3(0, plinthY, 0)
scene.rootNode.addChildNode(plinth)

// Slot: a raised bezel with a recessed black channel.
let bezel = SCNNode(geometry: SCNBox(width: 0.30, height: plinthH - 0.20, length: 0.05, chamferRadius: 0.025))
bezel.geometry?.firstMaterial = pbr(NSColor(white: 0.30, alpha: 1), metal: 0.9, rough: 0.28)
bezel.position = SCNVector3(0, plinthY, plinthTop)
scene.rootNode.addChildNode(bezel)
let channel = SCNNode(geometry: SCNBox(width: 0.13, height: plinthH - 0.36, length: 0.06, chamferRadius: 0.05))
channel.geometry?.firstMaterial = pbr(NSColor(white: 0.015, alpha: 1), metal: 0.0, rough: 0.9)
channel.position = SCNVector3(0, plinthY, plinthTop + 0.004)
scene.rootNode.addChildNode(channel)

// Lever: its path runs from a pivot under the panel, up through the slot, toward the viewer.
let p0 = SCNVector3(0, -0.62, -0.62)
let p1 = SCNVector3(0, 0.50, 0.72)
let dy = p1.y - p0.y
let dz = p1.z - p0.z
let len = sqrt(dy * dy + dz * dz)
// The blade: a flat, beveled fin that hangs from the handle and narrows to a stem where it enters the slot.
let half = len / 2
let stem: CGFloat = 0.055
let top: CGFloat = 0.19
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
let bevel = NSBezierPath()
bevel.move(to: NSPoint(x: 0, y: 1))
bevel.curve(to: NSPoint(x: 1, y: 0), controlPoint1: NSPoint(x: 0.55, y: 1), controlPoint2: NSPoint(x: 1, y: 0.55))
bevel.flatness = 0.01
blade.chamferProfile = bevel
let lever = SCNNode(geometry: blade)
lever.geometry?.firstMaterial = pbr(NSColor(white: 0.26, alpha: 1), metal: 0.6, rough: 0.30)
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

// Key light with soft shadows onto the panel, plus a fill.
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
key.light?.orthographicScale = 3
key.light?.zNear = 0.1
key.light?.zFar = 20
key.position = SCNVector3(-0.3, 3.2, 4.6)
key.look(at: SCNVector3(0, 0, 0))
scene.rootNode.addChildNode(key)
let pool = SCNNode()
pool.light = SCNLight()
pool.light?.type = .spot
pool.light?.intensity = 0
pool.light?.spotInnerAngle = 10
pool.light?.spotOuterAngle = 75
pool.position = SCNVector3(-0.4, 2.2, 3.2)
pool.look(at: SCNVector3(0, -0.3, 0))
scene.rootNode.addChildNode(pool)
// The blade faces down toward the panel, so a fill only it receives lifts its face and rims its bevels.
let bladeFill = SCNNode()
bladeFill.light = SCNLight()
bladeFill.light?.type = .directional
bladeFill.light?.intensity = 700
bladeFill.light?.categoryBitMask = 2
bladeFill.position = SCNVector3(1.2, -2.0, 4.0)
bladeFill.look(at: SCNVector3(0, 0.2, 0.4))
scene.rootNode.addChildNode(bladeFill)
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

// Downsample, then darken the edges like a panel lit from above: a soft ellipse a little above
// center stays full brightness and the falloff reaches 45 percent darker in the far corners.
let s = CGFloat(iconSize)
guard
    let ctx = CGContext(
        data: nil, width: iconSize, height: iconSize, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
else { fatalError("context failed") }
ctx.interpolationQuality = .high
ctx.draw(rendered, in: CGRect(x: 0, y: 0, width: s, height: s))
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
    falloff, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: reach, options: .drawsAfterEndLocation)
ctx.restoreGState()

guard let icon = ctx.makeImage() else { fatalError("encode failed") }
let png = NSBitmapImageRep(cgImage: icon).representation(using: .png, properties: [:])
guard let png else { fatalError("encode failed") }
try png.write(to: URL(fileURLWithPath: out))
print("wrote", out)
