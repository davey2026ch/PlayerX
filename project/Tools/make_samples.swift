// 生成测试素材：图片 / 动图 / 视频（无需 ffmpeg）
import AppKit
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "./samples")
let fm = FileManager.default

func ensure(_ url: URL) {
    try? fm.createDirectory(at: url, withIntermediateDirectories: true)
}

func write(_ image: CGImage, to url: URL, type: UTType, quality: Double = 0.9) {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else { return }
    let props: [CFString: Any] = type == .jpeg ? [kCGImageDestinationLossyCompressionQuality: quality] : [:]
    CGImageDestinationAddImage(dest, image, props as CFDictionary)
    CGImageDestinationFinalize(dest)
}

func makeCanvas(width: Int, height: Int) -> CGContext? {
    CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )
}

func drawScene(in ctx: CGContext, size: CGSize, index: Int, total: Int, palette: [CGColor], title: String) {
    let rect = CGRect(origin: .zero, size: size)
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: palette as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size.height), end: CGPoint(x: size.width, y: 0), options: [])

    // 网格，方便观察缩放
    ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.18))
    ctx.setLineWidth(max(1, size.width / 900))
    let step = max(40, size.width / 16)
    var x: CGFloat = 0
    while x <= size.width { ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x, y: size.height)); x += step }
    var y: CGFloat = 0
    while y <= size.height { ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: size.width, y: y)); y += step }
    ctx.strokePath()

    // 同心圆 + 序号，便于看清方向
    let radius = min(size.width, size.height) * 0.32
    let center = CGPoint(x: size.width / 2, y: size.height / 2)
    for i in 0..<3 {
        let r = radius * (1 - CGFloat(i) * 0.28)
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.5 - CGFloat(i) * 0.12))
        ctx.setLineWidth(max(2, size.width / 300))
        ctx.strokeEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
    }

    // 右下角三角形定位标记
    ctx.setFillColor(CGColor(gray: 1, alpha: 0.9))
    ctx.move(to: CGPoint(x: size.width * 0.82, y: size.height * 0.12))
    ctx.addLine(to: CGPoint(x: size.width * 0.94, y: size.height * 0.12))
    ctx.addLine(to: CGPoint(x: size.width * 0.88, y: size.height * 0.26))
    ctx.closePath()
    ctx.fillPath()

    let fontSize = min(size.width, size.height) * 0.12
    let font = NSFont.systemFont(ofSize: fontSize, weight: .bold)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: title, attributes: attrs))
    let bounds = CTLineGetBoundsWithOptions(line, [])
    ctx.textPosition = CGPoint(x: center.x - bounds.width / 2, y: center.y - bounds.height / 2)
    CTLineDraw(line, ctx)

    let small = NSAttributedString(string: "\(index + 1) / \(total)", attributes: [
        .font: NSFont.systemFont(ofSize: fontSize * 0.42, weight: .medium),
        .foregroundColor: NSColor.white.withAlphaComponent(0.85)
    ])
    let smallLine = CTLineCreateWithAttributedString(small)
    let smallBounds = CTLineGetBoundsWithOptions(smallLine, [])
    ctx.textPosition = CGPoint(x: center.x - smallBounds.width / 2, y: center.y + bounds.height / 2 + fontSize * 0.2)
    CTLineDraw(smallLine, ctx)
}

func staticImage(width: Int, height: Int, index: Int, total: Int, colors: [NSColor], title: String) -> CGImage? {
    guard let ctx = makeCanvas(width: width, height: height) else { return nil }
    let size = CGSize(width: width, height: height)
    ctx.setFillColor(CGColor(gray: 0.08, alpha: 1))
    ctx.fill(CGRect(origin: .zero, size: size))
    drawScene(in: ctx, size: size, index: index, total: total, palette: colors.map { $0.cgColor }, title: title)
    return ctx.makeImage()
}

func makeAnimatedGIF(at url: URL, width: Int, height: Int) {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, 18, nil) else { return }
    let fileProps: [CFString: Any] = [
        kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
    ]
    CGImageDestinationSetProperties(dest, fileProps as CFDictionary)
    let frameProps: [CFString: Any] = [
        kCGImagePropertyGIFDictionary: [
            kCGImagePropertyGIFDelayTime: 0.08,
            kCGImagePropertyGIFUnclampedDelayTime: 0.08
        ]
    ]
    for i in 0..<18 {
        let t = CGFloat(i) / 18
        guard let ctx = makeCanvas(width: width, height: height) else { continue }
        let size = CGSize(width: width, height: height)
        let hue = 0.55 + 0.25 * t
        let top = NSColor(hue: hue, saturation: 0.7, brightness: 0.85, alpha: 1).cgColor
        let bottom = NSColor(hue: hue + 0.12, saturation: 0.8, brightness: 0.45, alpha: 1).cgColor
        drawScene(in: ctx, size: size, index: i, total: 18, palette: [bottom, top], title: "GIF")
        // 转动的指针
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let angle = t * .pi * 2
        let r = min(size.width, size.height) * 0.36
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.95))
        ctx.setLineWidth(max(3, size.width / 160))
        ctx.setLineCap(.round)
        ctx.move(to: center)
        ctx.addLine(to: CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r))
        ctx.strokePath()
        if let image = ctx.makeImage() {
            CGImageDestinationAddImage(dest, image, frameProps as CFDictionary)
        }
    }
    CGImageDestinationFinalize(dest)
}

func makeVideo(at url: URL, width: Int, height: Int, seconds: Double, hue: Double, title: String) {
    try? fm.removeItem(at: url)
    guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return }
    let settings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height
    ]
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
    input.expectsMediaDataInRealTime = false
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: input,
        sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ]
    )
    guard writer.canAdd(input) else { return }
    writer.add(input)
    guard writer.startWriting() else { return }
    writer.startSession(atSourceTime: .zero)

    let fps = 30
    let totalFrames = Int(seconds * Double(fps))
    let queue = DispatchQueue(label: "video")
    let semaphore = DispatchSemaphore(value: 0)

    input.requestMediaDataWhenReady(on: queue) {
        var frame = 0
        while frame < totalFrames {
            if !input.isReadyForMoreMediaData { usleep(2000); continue }
            guard let pool = adaptor.pixelBufferPool else { break }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let pixelBuffer = buffer else { break }
            CVPixelBufferLockBaseAddress(pixelBuffer, [])
            if let base = CVPixelBufferGetBaseAddress(pixelBuffer),
               let ctx = CGContext(
                   data: base,
                   width: width,
                   height: height,
                   bitsPerComponent: 8,
                   bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
                   space: CGColorSpaceCreateDeviceRGB(),
                   bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
               ) {
                let t = CGFloat(frame) / CGFloat(max(1, totalFrames - 1))
                let size = CGSize(width: width, height: height)
                let top = NSColor(hue: hue + 0.05 * Double(t), saturation: 0.65, brightness: 0.8, alpha: 1).cgColor
                let bottom = NSColor(hue: hue + 0.18, saturation: 0.85, brightness: 0.25, alpha: 1).cgColor
                drawScene(in: ctx, size: size, index: frame, total: totalFrames, palette: [bottom, top], title: title)

                // 进度条
                ctx.setFillColor(CGColor(gray: 0, alpha: 0.35))
                ctx.fill(CGRect(x: 0, y: 0, width: size.width, height: 22))
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.9))
                ctx.fill(CGRect(x: 0, y: 0, width: size.width * t, height: 22))

                // 移动的小球
                let bx = size.width * (0.1 + 0.8 * t)
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.95))
                ctx.fillEllipse(in: CGRect(x: bx - 16, y: size.height * 0.22 - 16, width: 32, height: 32))
            }
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
            let time = CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps))
            adaptor.append(pixelBuffer, withPresentationTime: time)
            frame += 1
        }
        input.markAsFinished()
        writer.finishWriting { semaphore.signal() }
    }
    semaphore.wait()
}

// MARK: 生成

ensure(root)
let photos = root.appendingPathComponent("photos")
let nested = photos.appendingPathComponent("2024/旅行")
let deep = nested.appendingPathComponent("day-2")
let animations = photos.appendingPathComponent("动图")
let videos = root.appendingPathComponent("videos")
let mixed = root.appendingPathComponent("mixed")
let mixedSub = mixed.appendingPathComponent("sub/更深一层")
for folder in [photos, nested, deep, animations, videos, mixed, mixedSub] { ensure(folder) }

let paletteA = [NSColor(calibratedRed: 0.95, green: 0.42, blue: 0.28, alpha: 1), NSColor(calibratedRed: 0.55, green: 0.13, blue: 0.45, alpha: 1)]
let paletteB = [NSColor(calibratedRed: 0.10, green: 0.55, blue: 0.85, alpha: 1), NSColor(calibratedRed: 0.05, green: 0.15, blue: 0.42, alpha: 1)]
let paletteC = [NSColor(calibratedRed: 0.18, green: 0.68, blue: 0.45, alpha: 1), NSColor(calibratedRed: 0.06, green: 0.26, blue: 0.24, alpha: 1)]
let paletteD = [NSColor(calibratedRed: 0.98, green: 0.75, blue: 0.25, alpha: 1), NSColor(calibratedRed: 0.72, green: 0.22, blue: 0.10, alpha: 1)]

var index = 0
let total = 6
func emitJPG(_ url: URL, _ w: Int, _ h: Int, _ colors: [NSColor], _ title: String) {
    if let image = staticImage(width: w, height: h, index: index, total: total, colors: colors, title: title) {
        write(image, to: url, type: .jpeg, quality: 0.92)
    }
    index += 1
}

emitJPG(photos.appendingPathComponent("01-日落.jpg"), 4000, 3000, paletteA, "01")
emitJPG(photos.appendingPathComponent("02-海面.jpg"), 2400, 1600, paletteB, "02")
if let image = staticImage(width: 1600, height: 1000, index: index, total: total, colors: paletteC, title: "PNG") {
    write(image, to: photos.appendingPathComponent("03-竖构图.png"), type: .png)
}
index += 1
// 透明背景 PNG
if let ctx = makeCanvas(width: 900, height: 900) {
    ctx.clear(CGRect(x: 0, y: 0, width: 900, height: 900))
    ctx.setFillColor(NSColor.systemTeal.withAlphaComponent(0.85).cgColor)
    ctx.fillEllipse(in: CGRect(x: 150, y: 150, width: 600, height: 600))
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.9).cgColor)
    ctx.fill(CGRect(x: 330, y: 330, width: 240, height: 240))
    if let image = ctx.makeImage() {
        write(image, to: photos.appendingPathComponent("04-透明.png"), type: .png)
    }
}
index += 1
emitJPG(nested.appendingPathComponent("05-子文件夹.jpg"), 2000, 1400, paletteD, "05")
emitJPG(deep.appendingPathComponent("06-更深一层.jpg"), 3200, 2000, paletteB, "06")

makeAnimatedGIF(at: animations.appendingPathComponent("旋转指针.gif"), width: 640, height: 640)

makeVideo(at: videos.appendingPathComponent("clip-a.mp4"), width: 960, height: 540, seconds: 4, hue: 0.58, title: "A")
makeVideo(at: videos.appendingPathComponent("clip-b.mp4"), width: 1280, height: 720, seconds: 7, hue: 0.03, title: "B")
makeVideo(at: mixed.appendingPathComponent("video-1.mp4"), width: 960, height: 540, seconds: 5, hue: 0.75, title: "M1")
makeVideo(at: mixedSub.appendingPathComponent("video-2.mp4"), width: 960, height: 540, seconds: 3, hue: 0.35, title: "M2")

emitJPG(mixed.appendingPathComponent("pic-1.jpg"), 1800, 1200, paletteA, "P1")
emitJPG(mixedSub.appendingPathComponent("pic-2.jpg"), 1600, 1200, paletteC, "P2")

print("素材已生成：\(root.path)")
