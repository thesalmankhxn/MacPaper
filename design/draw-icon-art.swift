// Draws MacPaper's icon artwork into design/app-icon-source.png.
// Run `swift design/draw-icon-art.swift`, then `swift design/make-icon.swift`
// to mask it to the icon shape and write every size into the asset catalog.
//
// The picture: two displays side by side, one scene of sky, sun and waves
// running through both across the gap between them, and a play button on the
// right display's corner for the video wallpaper.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Side of the artwork in pixels: twice the 824pt icon body, so the 1024px
/// icon is drawn from more detail than it shows.
let side: CGFloat = 1648

/// An sRGB colour from a hex value.
func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xff) / 255,
        green: CGFloat((hex >> 8) & 0xff) / 255,
        blue: CGFloat(hex & 0xff) / 255,
        alpha: alpha
    )
}

/// A gradient through evenly spaced colours.
func gradient(_ colors: [CGColor], locations: [CGFloat]? = nil) -> CGGradient {
    CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
        colors: colors as CFArray,
        locations: locations
    )!
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(
    data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0,
    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
)!
ctx.interpolationQuality = .high
ctx.setShouldAntialias(true)

// MARK: Background

// Deep indigo, lighter at the top, as macOS lights an icon from above.
ctx.drawLinearGradient(
    gradient([color(0x2a2a5c), color(0x14142e), color(0x0b0b18)], locations: [0, 0.55, 1]),
    start: CGPoint(x: side / 2, y: side),
    end: CGPoint(x: side / 2, y: 0),
    options: []
)
// A soft glow behind the displays, in the app's accent and video tint.
ctx.drawRadialGradient(
    gradient([color(0x5e5ce6, 0.55), color(0x2fb8a6, 0.18), color(0x0b0b18, 0)], locations: [0, 0.5, 1]),
    startCenter: CGPoint(x: side * 0.5, y: side * 0.58), startRadius: 0,
    endCenter: CGPoint(x: side * 0.5, y: side * 0.58), endRadius: side * 0.62,
    options: []
)

// MARK: Layout

let gap = side * 0.045
let screenWidth = (side * 0.84 - gap) / 2
let screenHeight = screenWidth * 0.7
let screenBottom = side * 0.42
/// Top of the stand bases; the stands run from here up to the displays.
let standBase = side * 0.315
let leftScreen = CGRect(x: (side - screenWidth * 2 - gap) / 2, y: screenBottom, width: screenWidth, height: screenHeight)
let rightScreen = leftScreen.offsetBy(dx: screenWidth + gap, dy: 0)
let bezel = side * 0.016
let outerRadius = side * 0.032
let innerRadius = outerRadius - bezel * 0.6
let leftPanel = leftScreen.insetBy(dx: bezel, dy: bezel)
let rightPanel = rightScreen.insetBy(dx: bezel, dy: bezel)
/// The one scene both panels are cut from, running on behind the gap.
let scene = leftPanel.union(rightPanel)

// MARK: Stands

for screen in [leftScreen, rightScreen] {
    let neck = CGRect(x: screen.midX - side * 0.028, y: standBase, width: side * 0.056, height: screenBottom - standBase + 4)
    let base = CGRect(x: screen.midX - side * 0.11, y: standBase - side * 0.02, width: side * 0.22, height: side * 0.026)
    for (rect, radius) in [(neck, side * 0.008), (base, side * 0.013)] {
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.clip()
        ctx.drawLinearGradient(
            gradient([color(0xe4e7ee), color(0x9aa0ad), color(0x6c7280)], locations: [0, 0.6, 1]),
            start: CGPoint(x: rect.midX, y: rect.maxY), end: CGPoint(x: rect.midX, y: rect.minY), options: []
        )
        ctx.restoreGState()
    }
}

// MARK: Screens

for screen in [leftScreen, rightScreen] {
    // Drop shadow under each display.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -side * 0.012), blur: side * 0.035, color: color(0x000000, 0.55))
    ctx.addPath(CGPath(roundedRect: screen, cornerWidth: outerRadius, cornerHeight: outerRadius, transform: nil))
    ctx.setFillColor(color(0x08080d))
    ctx.fillPath()
    ctx.restoreGState()
    // A hairline catch light on the bezel's top edge.
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: screen.insetBy(dx: 1.5, dy: 1.5), cornerWidth: outerRadius, cornerHeight: outerRadius, transform: nil))
    ctx.setStrokeColor(color(0xffffff, 0.14))
    ctx.setLineWidth(3)
    ctx.strokePath()
    ctx.restoreGState()
}

/// Fills the area under one wave that runs the full width of the scene.
func wave(baseline: CGFloat, amplitude: CGFloat, cycles: CGFloat, phase: CGFloat, fill: CGColor) {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: scene.minX, y: scene.minY))
    let steps = 240
    for step in 0...steps {
        let t = CGFloat(step) / CGFloat(steps)
        let x = scene.minX + scene.width * t
        let y = scene.minY + scene.height * baseline + scene.height * amplitude * sin(2 * .pi * cycles * t + phase)
        path.addLine(to: CGPoint(x: x, y: y))
    }
    path.addLine(to: CGPoint(x: scene.maxX, y: scene.minY))
    path.closeSubpath()
    ctx.addPath(path)
    ctx.setFillColor(fill)
    ctx.fillPath()
}

for panel in [leftPanel, rightPanel] {
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: panel, cornerWidth: innerRadius, cornerHeight: innerRadius, transform: nil))
    ctx.clip()

    // Sky: violet overhead to a warm horizon.
    ctx.drawLinearGradient(
        gradient([color(0x4b3bd6), color(0xb04bd8), color(0xff6f91), color(0xffb36b)], locations: [0, 0.4, 0.72, 1]),
        start: CGPoint(x: scene.midX, y: scene.maxY), end: CGPoint(x: scene.midX, y: scene.minY + scene.height * 0.3), options: []
    )
    // The sun sits in the right display, so the waves carry the eye across the gap.
    let sun = CGPoint(x: scene.minX + scene.width * 0.7, y: scene.minY + scene.height * 0.5)
    ctx.drawRadialGradient(
        gradient([color(0xfff4d6, 0.9), color(0xffc46b, 0.35), color(0xffc46b, 0)], locations: [0, 0.45, 1]),
        startCenter: sun, startRadius: 0, endCenter: sun, endRadius: scene.height * 0.55, options: []
    )
    ctx.setFillColor(color(0xfff1c9))
    ctx.fillEllipse(in: CGRect(x: sun.x - scene.height * 0.13, y: sun.y - scene.height * 0.13, width: scene.height * 0.26, height: scene.height * 0.26))

    // Waves, back to front, each running straight through the gap.
    wave(baseline: 0.42, amplitude: 0.05, cycles: 1.3, phase: 0.6, fill: color(0x2fb8a6, 0.85))
    wave(baseline: 0.31, amplitude: 0.07, cycles: 1.0, phase: 2.2, fill: color(0x1f6fd1))
    wave(baseline: 0.17, amplitude: 0.06, cycles: 1.6, phase: 4.0, fill: color(0x152a6e))
    ctx.restoreGState()
}

// MARK: Play button on the right display's corner

// Off the gap, so the scene can be seen running across it.
let badgeRadius = side * 0.12
let badgeCenter = CGPoint(x: rightScreen.maxX - badgeRadius * 0.55, y: rightScreen.minY + badgeRadius * 0.35)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -side * 0.01), blur: side * 0.04, color: color(0x000000, 0.5))
ctx.setFillColor(color(0xffffff))
ctx.fillEllipse(in: CGRect(x: badgeCenter.x - badgeRadius, y: badgeCenter.y - badgeRadius, width: badgeRadius * 2, height: badgeRadius * 2))
ctx.restoreGState()

// A rounded triangle, nudged right of centre so it looks centred to the eye.
let triangleHeight = badgeRadius * 0.92
let triangleWidth = triangleHeight * 0.87
let triangle = CGMutablePath()
let tipX = badgeCenter.x + triangleWidth * 0.62
let backX = badgeCenter.x - triangleWidth * 0.38
triangle.move(to: CGPoint(x: backX, y: badgeCenter.y + triangleHeight / 2))
triangle.addLine(to: CGPoint(x: tipX, y: badgeCenter.y))
triangle.addLine(to: CGPoint(x: backX, y: badgeCenter.y - triangleHeight / 2))
triangle.closeSubpath()
ctx.saveGState()
ctx.addPath(triangle)
ctx.setLineJoin(.round)
ctx.setLineWidth(side * 0.03)
ctx.replacePathWithStrokedPath()
ctx.addPath(triangle)
ctx.clip()
ctx.drawLinearGradient(
    gradient([color(0x6f5cff), color(0x2fb8a6)]),
    start: CGPoint(x: backX, y: badgeCenter.y + triangleHeight / 2),
    end: CGPoint(x: tipX, y: badgeCenter.y - triangleHeight / 2),
    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
)
ctx.restoreGState()

// MARK: Write

let output = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appending(path: "app-icon-source.png")
let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, ctx.makeImage()!, nil)
guard CGImageDestinationFinalize(destination) else {
    FileHandle.standardError.write(Data("cannot write \(output.path)\n".utf8))
    exit(1)
}
print("app-icon-source.png \(Int(side))x\(Int(side))")
