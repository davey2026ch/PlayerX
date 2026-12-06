// 生成 PlayerX 应用图标（.icns）
import AppKit

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.icns"
let outputURL = URL(fileURLWithPath: outputPath)
let iconsetURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("PlayerX.iconset")
try? FileManager.default.removeItem(at: iconsetURL)
try! FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func drawIcon(size: CGFloat) -> NSBitmapImageRep {
    let pixels = Int(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else { return rep }

    let inset = size * 0.075
    let body = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let radius = size * 0.225
    let bodyPath = CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // 阴影
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.012), blur: size * 0.05,
                  color: NSColor.black.withAlphaComponent(0.28).cgColor)
    ctx.addPath(bodyPath)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // 渐变主体
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    let colors = [
        NSColor(srgbRed: 0.36, green: 0.42, blue: 1.00, alpha: 1).cgColor,
        NSColor(srgbRed: 0.57, green: 0.30, blue: 0.98, alpha: 1).cgColor
    ] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: body.minX, y: body.maxY),
        end: CGPoint(x: body.maxX, y: body.minY),
        options: []
    )

    // 顶部高光
    let highlight = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [NSColor.white.withAlphaComponent(0.22).cgColor, NSColor.white.withAlphaComponent(0).cgColor] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawLinearGradient(
        highlight,
        start: CGPoint(x: body.midX, y: body.maxY),
        end: CGPoint(x: body.midX, y: body.midY),
        options: []
    )

    // 照片边框（暗示看图）
    let frameRect = CGRect(
        x: size * 0.225,
        y: size * 0.245,
        width: size * 0.55,
        height: size * 0.51
    )
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.42).cgColor)
    ctx.setLineWidth(size * 0.017)
    ctx.addPath(CGPath(roundedRect: frameRect, cornerWidth: size * 0.06, cornerHeight: size * 0.06, transform: nil))
    ctx.strokePath()

    // 播放三角
    let triangle = CGMutablePath()
    triangle.move(to: CGPoint(x: size * 0.435, y: size * 0.355))
    triangle.addLine(to: CGPoint(x: size * 0.435, y: size * 0.645))
    triangle.addLine(to: CGPoint(x: size * 0.625, y: size * 0.500))
    triangle.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.008), blur: size * 0.03,
                  color: NSColor.black.withAlphaComponent(0.25).cgColor)
    ctx.addPath(triangle)
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let variants: [(String, CGFloat)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, size) in variants {
    let rep = drawIcon(size: size)
    guard let data = rep.representation(using: .png, properties: [:]) else { continue }
    try? data.write(to: iconsetURL.appendingPathComponent(name))
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetURL.path, "-o", outputURL.path]
try? process.run()
process.waitUntilExit()
// 构建产物不留临时目录
try? FileManager.default.removeItem(at: iconsetURL)
print("icon written: \(outputURL.path) status=\(process.terminationStatus)")
