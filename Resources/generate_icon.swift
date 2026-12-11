import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output_icns_path>\n", stderr)
    exit(1)
}

let outputPath = URL(fileURLWithPath: CommandLine.arguments[1])

func renderIconPNGData(pixelSize: Int) throws -> Data {
    let s = CGFloat(pixelSize)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        throw NSError(domain: "IconGen", code: 1)
    }

    // Background rounded square (macOS icon squircle approximation)
    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let cornerRadius = s * 0.21
    let bgPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let gradColors = [
        CGColor(red: 0.12, green: 0.56, blue: 0.96, alpha: 1.0),
        CGColor(red: 0.08, green: 0.72, blue: 0.68, alpha: 1.0)
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: gradColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: s * 0.2, y: s * 0.92),
            end: CGPoint(x: s * 0.8, y: s * 0.08),
            options: []
        )
    }
    ctx.restoreGState()

    // Subtle inner highlight border
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.28))
    ctx.setLineWidth(max(1.0, s * 0.015))
    ctx.strokePath()
    ctx.restoreGState()

    // Thermometer body (white outline + fill)
    let centerX = s * 0.43
    let bulbCenterY = s * 0.30
    let bulbRadius = s * 0.115
    let stemWidth = s * 0.11
    let stemTopY = s * 0.74
    let stemBottomY = bulbCenterY + bulbRadius * 0.45

    ctx.saveGState()
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.95))
    let stemRect = CGRect(
        x: centerX - stemWidth / 2.0,
        y: stemBottomY,
        width: stemWidth,
        height: stemTopY - stemBottomY
    )
    let stemPath = CGPath(roundedRect: stemRect, cornerWidth: stemWidth / 2.0, cornerHeight: stemWidth / 2.0, transform: nil)
    ctx.addPath(stemPath)
    ctx.fillPath()

    ctx.addEllipse(in: CGRect(
        x: centerX - bulbRadius,
        y: bulbCenterY - bulbRadius,
        width: bulbRadius * 2.0,
        height: bulbRadius * 2.0
    ))
    ctx.fillPath()

    // Warm mercury column inside thermometer
    ctx.setFillColor(CGColor(red: 0.99, green: 0.40, blue: 0.28, alpha: 1.0))
    let innerBulbR = bulbRadius * 0.62
    ctx.addEllipse(in: CGRect(
        x: centerX - innerBulbR,
        y: bulbCenterY - innerBulbR,
        width: innerBulbR * 2.0,
        height: innerBulbR * 2.0
    ))
    ctx.fillPath()

    let innerStemW = stemWidth * 0.46
    let innerStemRect = CGRect(
        x: centerX - innerStemW / 2.0,
        y: bulbCenterY,
        width: innerStemW,
        height: s * 0.31
    )
    let innerStemPath = CGPath(roundedRect: innerStemRect, cornerWidth: innerStemW / 2.0, cornerHeight: innerStemW / 2.0, transform: nil)
    ctx.addPath(innerStemPath)
    ctx.fillPath()

    // Droplet on the right representing humidity
    let dropX = s * 0.67
    let dropBottomY = s * 0.32
    let dropTopY = s * 0.56
    let dropR = s * 0.085
    let dropPath = CGMutablePath()
    dropPath.move(to: CGPoint(x: dropX, y: dropTopY))
    dropPath.addCurve(
        to: CGPoint(x: dropX + dropR, y: dropBottomY + dropR * 0.7),
        control1: CGPoint(x: dropX + dropR * 0.35, y: dropTopY - s * 0.07),
        control2: CGPoint(x: dropX + dropR, y: dropBottomY + dropR * 1.45)
    )
    dropPath.addArc(
        center: CGPoint(x: dropX, y: dropBottomY + dropR * 0.7),
        radius: dropR,
        startAngle: 0,
        endAngle: .pi,
        clockwise: true
    )
    dropPath.addCurve(
        to: CGPoint(x: dropX, y: dropTopY),
        control1: CGPoint(x: dropX - dropR, y: dropBottomY + dropR * 1.45),
        control2: CGPoint(x: dropX - dropR * 0.35, y: dropTopY - s * 0.07)
    )
    dropPath.closeSubpath()

    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.92))
    ctx.addPath(dropPath)
    ctx.fillPath()
    ctx.restoreGState()

    guard let cgImage = ctx.makeImage() else {
        throw NSError(domain: "IconGen", code: 2)
    }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 3)
    }
    return pngData
}

func appendUInt32BE(_ data: inout Data, _ value: UInt32) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

// Standard macOS ICNS PNG chunk types
let chunks: [(String, Int)] = [
    ("icp4", 16),
    ("ic11", 32),
    ("icp5", 32),
    ("ic12", 64),
    ("icp6", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024)
]

var pngCache: [Int: Data] = [:]
var body = Data()

for (tag, size) in chunks {
    let png: Data
    if let cached = pngCache[size] {
        png = cached
    } else {
        png = try renderIconPNGData(pixelSize: size)
        pngCache[size] = png
    }
    body.append(contentsOf: tag.utf8)
    appendUInt32BE(&body, UInt32(8 + png.count))
    body.append(png)
}

var icnsData = Data()
icnsData.append(contentsOf: "icns".utf8)
appendUInt32BE(&icnsData, UInt32(8 + body.count))
icnsData.append(body)

try FileManager.default.createDirectory(at: outputPath.deletingLastPathComponent(), withIntermediateDirectories: true)
try icnsData.write(to: outputPath)
