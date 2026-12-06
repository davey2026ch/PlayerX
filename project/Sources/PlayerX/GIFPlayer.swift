import AppKit
import ImageIO

// MARK: - GIF 解码

struct GIFFrame {
    let image: CGImage
    let delay: Double
}

struct AnimatedImage {
    let frames: [GIFFrame]
    let loopCount: Int
}

enum GIFDecoder {
    static func decode(url: URL) -> AnimatedImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 1 else { return nil }

        var frames: [GIFFrame] = []
        frames.reserveCapacity(count)

        for index in 0..<count {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            var delay = 0.1
            if let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
               let gifProperties = properties[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
                if let unclamped = gifProperties[kCGImagePropertyGIFUnclampedDelayTime] as? Double, unclamped > 0 {
                    delay = unclamped
                } else if let clamped = gifProperties[kCGImagePropertyGIFDelayTime] as? Double, clamped > 0 {
                    delay = clamped
                }
            }
            if delay < 0.011 { delay = 0.1 }
            frames.append(GIFFrame(image: cgImage, delay: delay))
        }

        guard !frames.isEmpty else { return nil }

        var loopCount = 0
        if let properties = CGImageSourceCopyProperties(source, nil) as? [CFString: Any],
           let gifProperties = properties[kCGImagePropertyGIFDictionary] as? [CFString: Any],
           let loops = gifProperties[kCGImagePropertyGIFLoopCount] as? Int {
            loopCount = loops
        }
        return AnimatedImage(frames: frames, loopCount: loopCount)
    }
}

// MARK: - GIF 播放器（可控循环）

final class AnimatedImagePlayer {
    private(set) var animated: AnimatedImage?
    private(set) var frameIndex = 0
    private var timer: Timer?
    private var stopped = true

    /// 是否循环播放；关闭时播放到最后一帧停止
    var loop = true {
        didSet {
            if loop {
                if stopped, animated != nil {
                    frameIndex = 0
                    stopped = false
                    emitCurrentFrame()
                    scheduleNext()
                }
            }
        }
    }

    var onFrame: ((CGImage?) -> Void)?

    var isPlaying: Bool { !stopped }

    func load(_ image: AnimatedImage?) {
        stop()
        animated = image
        frameIndex = 0
        guard let image, !image.frames.isEmpty else {
            onFrame?(nil as CGImage?)
            return
        }
        emitCurrentFrame()
        stopped = false
        scheduleNext()
    }

    func stop() {
        stopped = true
        timer?.invalidate()
        timer = nil
    }

    func restart() {
        guard let animated, !animated.frames.isEmpty else { return }
        stop()
        frameIndex = 0
        emitCurrentFrame()
        stopped = false
        scheduleNext()
    }

    private func emitCurrentFrame() {
        guard let animated, animated.frames.indices.contains(frameIndex) else { return }
        onFrame?(animated.frames[frameIndex].image)
    }

    private func scheduleNext() {
        timer?.invalidate()
        guard let animated, !stopped, animated.frames.indices.contains(frameIndex) else { return }
        let delay = animated.frames[frameIndex].delay
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            self?.advance()
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func advance() {
        guard !stopped, let animated else { return }
        var next = frameIndex + 1
        if next >= animated.frames.count {
            if loop {
                next = 0
            } else {
                stopped = true
                return
            }
        }
        frameIndex = next
        emitCurrentFrame()
        scheduleNext()
    }
}
