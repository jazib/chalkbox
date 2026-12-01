// Draws the Chalkbox app icon and writes Resources/AppIcon.icns.
//
//   swift scripts/make-icon.swift
//
// The icon is a chalkboard with three chalk-drawn boxes. It is generated, not hand-drawn, so the
// artwork can be changed by editing the numbers below.
import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("build/AppIcon.iconset", isDirectory: true)
let output = root.appendingPathComponent("Resources/AppIcon.icns")

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

/// Draws the icon into a square of `size` pixels. All measurements are on a 1024 canvas.
func draw(size: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let context = NSGraphicsContext.current!.cgContext
    context.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)

    // Board: the standard macOS icon shape, 824pt on a 1024pt canvas.
    let board = CGRect(x: 100, y: 100, width: 824, height: 824)
    let boardPath = NSBezierPath(roundedRect: board, xRadius: 186, yRadius: 186)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.35).cgColor)
    color(0x24332D).setFill()
    boardPath.fill()
    context.restoreGState()
    NSGradient(starting: color(0x3A4F46), ending: color(0x1F2C27))!.draw(in: boardPath, angle: -90)

    // Boxes: one tall on the left, two stacked on the right.
    let inset: CGFloat = 150
    let gap: CGFloat = 44
    let area = board.insetBy(dx: inset, dy: inset)
    let leftWidth = (area.width - gap) * 0.56
    let rightWidth = area.width - gap - leftWidth
    let halfHeight = (area.height - gap) / 2
    let left = CGRect(x: area.minX, y: area.minY, width: leftWidth, height: area.height)
    let topRight = CGRect(x: left.maxX + gap, y: area.minY + halfHeight + gap, width: rightWidth, height: halfHeight)
    let bottomRight = CGRect(x: left.maxX + gap, y: area.minY, width: rightWidth, height: halfHeight)

    let chalk = color(0xF4F1E8)
    let accent = color(0xFFD866)
    for (rect, stroke, fill) in [
        (left, accent, accent.withAlphaComponent(0.22)),
        (topRight, chalk, chalk.withAlphaComponent(0.08)),
        (bottomRight, chalk, chalk.withAlphaComponent(0.08)),
    ] {
        let path = NSBezierPath(roundedRect: rect, xRadius: 30, yRadius: 30)
        fill.setFill()
        path.fill()
        stroke.setStroke()
        path.lineWidth = 26
        path.lineJoinStyle = .round
        path.stroke()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        let png = draw(size: points * scale).representation(using: .png, properties: [:])!
        try png.write(to: iconset.appendingPathComponent(name))
    }
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }
print("Wrote \(output.path)")
