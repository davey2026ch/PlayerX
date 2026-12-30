import AppKit
import AVFoundation

// MARK: - 播放按钮

final class PlayButton: HoverButton {
    var isPlaying = false {
        didSet {
            guard isPlaying != oldValue else { return }
            updateSymbol()
            needsDisplay = true
        }
    }

    init(target: AnyObject?, action: Selector?) {
        super.init(frame: .zero)
        self.target = target
        self.action = action
        widthAnchor.constraint(equalToConstant: 38).isActive = true
        // 用 1:1 比例而不是固定高度：任何布局拉扯下都保持正圆
        heightAnchor.constraint(equalTo: widthAnchor).isActive = true
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .vertical)
        updateSymbol()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func updateSymbol() {
        let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        image = NSImage(systemSymbolName: isPlaying ? "pause.fill" : "play.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        contentTintColor = .white
    }

    override func draw(_ dirtyRect: NSRect) {
        // 取短边做内接圆，避免视图被拉成椭圆时按钮跟着变形
        let side = min(bounds.width, bounds.height)
        let circleRect = NSRect(
            x: bounds.midX - side / 2,
            y: bounds.midY - side / 2,
            width: side,
            height: side
        ).insetBy(dx: 0.5, dy: 0.5)
        PXColor.accent.setFill()
        NSBezierPath(ovalIn: circleRect).fill()
        super.draw(dirtyRect)
    }
}

// MARK: - 播放顺序模式

enum PlaybackMode: Int, CaseIterable {
    /// 单一循环：一直循环播放当前视频，不切换到下一个
    case loopSingle
    /// 循环两次：每个视频播放两遍，然后顺序播放下一个
    case loopTwice
    /// 播完直接顺序放下一个
    case sequential
    /// 播完随机放下一个
    case shuffle

    static let defaultValue: PlaybackMode = .sequential

    /// 每个视频总共播放几遍（单一循环由播放器单独处理，这里按 1 计）
    var totalPlays: Int {
        self == .loopTwice ? 2 : 1
    }

    var title: String {
        switch self {
        case .loopSingle: return "单一循环"
        case .loopTwice: return "循环两次"
        case .sequential: return "顺序播放"
        case .shuffle: return "随机播放"
        }
    }

    var tooltip: String {
        switch self {
        case .loopSingle: return "单一循环：一直循环播放当前视频，不会切换到下一个"
        case .loopTwice: return "循环两次：每个视频播放两遍，然后顺序播放下一个"
        case .sequential: return "顺序播放：当前视频播完自动播放下一个"
        case .shuffle: return "随机播放：当前视频播完随机播放下一个"
        }
    }

    var symbolName: String {
        switch self {
        case .loopSingle: return "repeat.1"
        case .shuffle: return "shuffle"
        case .loopTwice, .sequential: return "repeat"
        }
    }

    /// 图标右侧的数字标记（没有就是空）
    var badge: String {
        self == .loopTwice ? "2" : ""
    }
}

// MARK: - 播放顺序图标组（5 个图标）

final class RepeatModeControl: NSView {
    var mode: PlaybackMode = .defaultValue {
        didSet {
            guard mode != oldValue else { return }
            needsDisplay = true
            toolTip = mode.tooltip
        }
    }

    var onChange: ((PlaybackMode) -> Void)?

    private let segmentWidth: CGFloat = 28
    private var hoveredIndex: Int?
    private var trackingArea: NSTrackingArea?

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        focusRingType = .none
        widthAnchor.constraint(equalToConstant: segmentWidth * CGFloat(PlaybackMode.allCases.count)).isActive = true
        heightAnchor.constraint(equalToConstant: 24).isActive = true
        toolTip = mode.tooltip
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 鼠标

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func mouseEntered(with event: NSEvent) {
        updateHover(with: event)
    }

    override func mouseMoved(with event: NSEvent) {
        updateHover(with: event)
    }

    override func mouseExited(with event: NSEvent) {
        hoveredIndex = nil
        needsDisplay = true
        toolTip = mode.tooltip
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let raw = Int(floor(point.x / segmentWidth))
        let index = min(max(raw, 0), PlaybackMode.allCases.count - 1)
        let target = PlaybackMode.allCases[index]
        guard target != mode else { return }
        mode = target
        onChange?(target)
    }

    private func updateHover(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let raw = Int(floor(point.x / segmentWidth))
        let index = (0..<PlaybackMode.allCases.count).contains(raw) ? raw : nil
        if hoveredIndex != index {
            hoveredIndex = index
            needsDisplay = true
        }
        toolTip = index.map { PlaybackMode.allCases[$0].tooltip } ?? mode.tooltip
    }

    // MARK: 绘制

    override func draw(_ dirtyRect: NSRect) {
        let group = NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 0.5), xRadius: 7, yRadius: 7)
        NSColor.white.withAlphaComponent(0.05).setFill()
        group.fill()

        for (index, item) in PlaybackMode.allCases.enumerated() {
            let slot = NSRect(
                x: CGFloat(index) * segmentWidth,
                y: 0,
                width: segmentWidth,
                height: bounds.height
            )
            let inner = slot.insetBy(dx: 1.5, dy: 2)
            let selected = item == mode
            let hovered = hoveredIndex == index

            if selected {
                PXColor.accent.withAlphaComponent(0.92).setFill()
                NSBezierPath(roundedRect: inner, xRadius: 5, yRadius: 5).fill()
            } else if hovered {
                NSColor.white.withAlphaComponent(0.07).setFill()
                NSBezierPath(roundedRect: inner, xRadius: 5, yRadius: 5).fill()
            }

            let tint: NSColor = selected ? .white : (hovered ? PXColor.textPrimary : PXColor.textSecondary)
            drawGlyph(for: item, in: inner, tint: tint)
        }
    }

    private func drawGlyph(for item: PlaybackMode, in rect: NSRect, tint: NSColor) {
        guard let base = NSImage(systemSymbolName: item.symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)) else { return }
        let image = base.tinted(with: tint)

        let digit = item.badge
        let digitAttributes: [NSAttributedString.Key: Any] = [
            .font: PXFont.mono(9, weight: .semibold),
            .foregroundColor: tint
        ]
        let digitSize = digit.isEmpty ? .zero : (digit as NSString).size(withAttributes: digitAttributes)
        let gap: CGFloat = 2
        let totalWidth = image.size.width + (digit.isEmpty ? 0 : gap + digitSize.width)

        var x = rect.midX - totalWidth / 2
        image.draw(in: NSRect(
            x: x,
            y: rect.midY - image.size.height / 2,
            width: image.size.width,
            height: image.size.height
        ))
        x += image.size.width + gap
        if !digit.isEmpty {
            (digit as NSString).draw(
                at: NSPoint(x: x, y: rect.midY - digitSize.height / 2 + 0.5),
                withAttributes: digitAttributes
            )
        }
    }
}

// MARK: - 帧预览浮层

/// 鼠标悬停进度条时弹出的小窗：上面是画面帧，下面是该时间点
final class FramePreviewView: NSView {
    static let imageSize = NSSize(width: 176, height: 99)
    static let labelHeight: CGFloat = 22
    static let preferredSize = NSSize(width: imageSize.width, height: imageSize.height + labelHeight)

    var image: CGImage? {
        didSet { needsDisplay = true }
    }

    var timeText: String = "" {
        didSet { needsDisplay = true }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.5
        layer?.shadowRadius = 10
        layer?.shadowOffset = CGSize(width: 0, height: -3)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 只做展示，不拦截鼠标（否则悬停会被打断）
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let rounded = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7)
        NSColor.black.withAlphaComponent(0.94).setFill()
        rounded.fill()

        let imageRect = NSRect(x: 1, y: Self.labelHeight, width: bounds.width - 2, height: bounds.height - Self.labelHeight - 1)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: imageRect, xRadius: 6, yRadius: 6).addClip()
        NSColor.white.withAlphaComponent(0.04).setFill()
        imageRect.fill()
        if let image {
            let context = NSGraphicsContext.current?.cgContext
            context?.interpolationQuality = .high
            let imageW = CGFloat(image.width)
            let imageH = CGFloat(image.height)
            guard imageW > 0, imageH > 0 else { return }
            let scale = max(imageRect.width / imageW, imageRect.height / imageH)
            let drawSize = NSSize(width: imageW * scale, height: imageH * scale)
            let drawRect = NSRect(
                x: imageRect.midX - drawSize.width / 2,
                y: imageRect.midY - drawSize.height / 2,
                width: drawSize.width,
                height: drawSize.height
            )
            context?.draw(image, in: drawRect)
        } else {
            let placeholder = "预览加载中…"
            let attributes: [NSAttributedString.Key: Any] = [
                .font: PXFont.regular(10),
                .foregroundColor: PXColor.textTertiary
            ]
            let size = (placeholder as NSString).size(withAttributes: attributes)
            (placeholder as NSString).draw(
                at: NSPoint(x: imageRect.midX - size.width / 2, y: imageRect.midY - size.height / 2),
                withAttributes: attributes
            )
        }
        NSGraphicsContext.restoreGraphicsState()

        let attributes: [NSAttributedString.Key: Any] = [
            .font: PXFont.mono(10.5, weight: .medium),
            .foregroundColor: PXColor.textPrimary
        ]
        let textSize = (timeText as NSString).size(withAttributes: attributes)
        (timeText as NSString).draw(
            at: NSPoint(x: bounds.midX - textSize.width / 2, y: (Self.labelHeight - textSize.height) / 2 + 1),
            withAttributes: attributes
        )

        PXColor.strokeStrong.setStroke()
        rounded.lineWidth = 1
        rounded.stroke()
    }
}

// MARK: - 音频封面（播放 MP3 / WAV 时画面中央的图标）

final class AudioArtworkView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 只做展示，不拦截鼠标：点在封面上等同于点在画面区
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let side = min(bounds.width, bounds.height)
        guard side > 0 else { return }

        // 外圈柔光
        let outer = NSRect(
            x: bounds.midX - side / 2,
            y: bounds.midY - side / 2,
            width: side,
            height: side
        ).insetBy(dx: 1, dy: 1)
        PXColor.accent.withAlphaComponent(0.10).setFill()
        NSBezierPath(ovalIn: outer).fill()
        let ring = NSBezierPath(ovalIn: outer)
        PXColor.accent.withAlphaComponent(0.45).setStroke()
        ring.lineWidth = 1
        ring.stroke()

        // 内圈圆盘
        let inner = outer.insetBy(dx: side * 0.17, dy: side * 0.17)
        PXColor.accent.withAlphaComponent(0.20).setFill()
        NSBezierPath(ovalIn: inner).fill()

        // 音符
        let configuration = NSImage.SymbolConfiguration(pointSize: side * 0.34, weight: .medium)
        guard let note = NSImage(systemSymbolName: "music.note", accessibilityDescription: "音频")?
            .withSymbolConfiguration(configuration)?
            .tinted(with: .white) else { return }
        let noteSize = note.size
        note.draw(in: NSRect(
            x: bounds.midX - noteSize.width / 2,
            y: bounds.midY - noteSize.height / 2,
            width: noteSize.width,
            height: noteSize.height
        ))
    }
}

// MARK: - 视频播放视图

final class VideoPlayerView: NSView {
    private let player = AVPlayer()
    private let playerLayer = AVPlayerLayer()
    private let videoContainer = NSView()
    private let bar = NSView()
    private let playButton: PlayButton
    private let prevButton: CircleButton
    private let nextButton: CircleButton
    private let progress = PXSlider()
    private let timeLabel = NSTextField(labelWithString: "00:00 / 00:00")
    private let speedButton = PillButton(title: "1.0×", style: .toggle)
    private let repeatControl = RepeatModeControl()
    private let volumeButton = CircleButton(symbol: "speaker.wave.3.fill", tooltip: "音量", diameter: 24, target: nil, action: nil)
    private let volumeSlider = PXSlider()
    private let sidebarButton = CircleButton(symbol: "sidebar.right", tooltip: "隐藏列表（⌘L）", diameter: 26, target: nil, action: nil)
    /// 暂停时才出现的截图按钮
    private let screenshotButton = CircleButton(symbol: "camera.fill", tooltip: "截取当前画面（存到 下载/PlayerX）", diameter: 26, target: nil, action: nil)
    private let titleLabel = NSTextField(labelWithString: "")
    private let audioArtwork = AudioArtworkView()
    private let audioCaption = NSTextField(labelWithString: "")
    private let hud = FlashLabel(fontSize: 20)
    private let hint = NSTextField(labelWithString: "空格 播放 / 暂停　←→ 快退快进 10 秒（暂停时逐帧）　↑↓ 音量　Ctrl+滚轮 缩放画面")
    /// 悬停进度条时浮出的帧预览
    private let preview = FramePreviewView()

    private var timeObserver: Any?
    private var statusObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var duration: Double = 0
    private var currentRate: Float = 1.0
    private var currentItem: MediaItem?

    /// 单帧时长（逐帧步进用），默认按 30fps 兜底
    private var frameDuration: Double = 1.0 / 30.0
    private var frameDurationTask: Task<Void, Never>?
    /// 连按逐帧时以上一次的目标为基准（player.currentTime() 在 seek 完成前不会更新）
    private var frameStepTarget: CMTime?

    private var previewGenerator: AVAssetImageGenerator?
    private var previewCache: [Int: CGImage] = [:]
    private var previewCacheOrder: [Int] = []
    private var currentPreviewBucket: Int?
    private var previewThrottleWorkItem: DispatchWorkItem?
    private var previewFraction: CGFloat = 0
    /// 缩略图同一时刻只解一张，新的请求排队、最新的覆盖旧的
    private var isGeneratingThumbnail = false
    private var queuedThumbnailBucket: Int?
    /// 换片时递增，用来丢弃上一部片子残留的解码结果
    private var previewGeneration = 0

    private var volume: Float = 1.0
    private var lastAudibleVolume: Float = 1.0
    private var isMuted = false

    /// 画面缩放：1.0 为默认的适应窗口；Ctrl + 滚轮 / ⌘+ / ⌘- 调整，⌘0 复位
    private var videoZoom: CGFloat = 1.0
    private var videoZoomOffset: CGPoint = .zero
    static let minVideoZoom: CGFloat = 0.5
    static let maxVideoZoom: CGFloat = 5.0
    /// 按一次 ↑ / ↓ 音量变化的步长
    static let volumeStep: Float = 0.05

    var onRequestStep: ((Int) -> Void)?
    var onToggleSidebar: (() -> Void)?
    /// 单个视频播放到结尾
    var onPlaybackEnded: (() -> Void)?
    /// 用户切换了播放顺序
    var onChangePlaybackMode: ((PlaybackMode) -> Void)?

    var playbackMode: PlaybackMode { repeatControl.mode }

    /// 是否正在播放（暂停 / 缓冲 / 播完都算“非播放”）
    var isPlaying: Bool { player.timeControlStatus == .playing }
    var hasItem: Bool { player.currentItem != nil }

    private static let rates: [Float] = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0, 4.0]

    // MARK: 初始化

    override init(frame frameRect: NSRect) {
        playButton = PlayButton(target: nil, action: nil)
        prevButton = CircleButton(symbol: "backward.end.fill", tooltip: "上一个视频", target: nil, action: nil)
        nextButton = CircleButton(symbol: "forward.end.fill", tooltip: "下一个视频", target: nil, action: nil)
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = PXColor.stage.cgColor

        videoContainer.wantsLayer = true
        videoContainer.layer?.backgroundColor = NSColor.black.cgColor
        videoContainer.layer?.masksToBounds = true
        videoContainer.translatesAutoresizingMaskIntoConstraints = false
        addSubview(videoContainer)

        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspect
        playerLayer.backgroundColor = NSColor.black.cgColor
        videoContainer.layer?.addSublayer(playerLayer)
        // 画面区不接手任何鼠标手势：点画面不会暂停/继续，只有播放按钮与空格键负责切换

        bar.wantsLayer = true
        bar.layer?.backgroundColor = PXColor.panel.cgColor
        bar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bar)

        let topLine = Hairline()
        bar.addSubview(topLine)

        playButton.target = self
        playButton.action = #selector(togglePlayAction)
        prevButton.target = self
        prevButton.action = #selector(goPrevious)
        nextButton.target = self
        nextButton.action = #selector(goNext)

        progress.onChanged = { [weak self] value in
            guard let self, self.duration > 0 else { return }
            self.frameStepTarget = nil
            let target = value * CGFloat(self.duration)
            self.player.seek(
                to: CMTime(seconds: Double(target), preferredTimescale: 600),
                toleranceBefore: CMTime(seconds: 0.1, preferredTimescale: 600),
                toleranceAfter: CMTime(seconds: 0.1, preferredTimescale: 600)
            )
            self.updateTimeLabel(currentTime: Double(target))
        }

        // 鼠标悬停 / 拖动进度条时，浮出对应时间点的画面帧
        progress.onHoverLocation = { [weak self] fraction in
            guard let self else { return }
            if let fraction, self.currentItem?.kind == .video {
                self.showPreview(at: fraction)
            } else {
                self.hidePreview()
            }
        }

        timeLabel.font = PXFont.mono(11)
        timeLabel.textColor = PXColor.textSecondary
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        timeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        titleLabel.font = PXFont.regular(11)
        titleLabel.textColor = PXColor.textTertiary
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        speedButton.target = self
        speedButton.action = #selector(showSpeedMenu)

        repeatControl.onChange = { [weak self] mode in
            self?.onChangePlaybackMode?(mode)
        }

        volumeButton.target = self
        volumeButton.action = #selector(toggleMute)
        volumeButton.toolTip = "静音（点击切换）"

        volumeSlider.value = CGFloat(volume)
        volumeSlider.toolTip = "音量 100%"
        volumeSlider.onChanged = { [weak self] value in
            self?.applyVolume(Float(value), fromSlider: true)
        }
        volumeSlider.widthAnchor.constraint(equalToConstant: 56).isActive = true
        volumeSlider.setContentHuggingPriority(.required, for: .horizontal)
        volumeSlider.setContentCompressionResistancePriority(.required, for: .horizontal)

        player.volume = volume

        sidebarButton.target = self
        sidebarButton.action = #selector(toggleSidebarTapped)
        bar.addSubview(sidebarButton)

        screenshotButton.target = self
        screenshotButton.action = #selector(captureFrameTapped)
        screenshotButton.isHidden = true

        let controls = NSStackView(views: [
            prevButton, playButton, nextButton, timeLabel, progress,
            repeatControl, volumeButton, volumeSlider, speedButton, screenshotButton, sidebarButton
        ])
        controls.orientation = .horizontal
        controls.distribution = .fill
        controls.spacing = 9
        controls.alignment = .centerY
        controls.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(controls)
        controls.setCustomSpacing(14, after: nextButton)
        controls.setCustomSpacing(12, after: progress)
        controls.setCustomSpacing(10, after: repeatControl)
        controls.setCustomSpacing(4, after: volumeButton)
        controls.setCustomSpacing(10, after: volumeSlider)
        controls.setCustomSpacing(10, after: speedButton)
        progress.setContentHuggingPriority(NSLayoutConstraint.Priority(1), for: .horizontal)
        progress.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        videoContainer.addSubview(titleLabel)

        audioArtwork.isHidden = true
        videoContainer.addSubview(audioArtwork)
        audioCaption.font = PXFont.regular(12)
        audioCaption.textColor = PXColor.textSecondary
        audioCaption.alignment = .center
        audioCaption.translatesAutoresizingMaskIntoConstraints = false
        audioCaption.isHidden = true
        videoContainer.addSubview(audioCaption)

        NSLayoutConstraint.activate([
            videoContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
            videoContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
            videoContainer.topAnchor.constraint(equalTo: topAnchor),
            videoContainer.bottomAnchor.constraint(equalTo: bar.topAnchor),

            bar.leadingAnchor.constraint(equalTo: leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor),
            bar.heightAnchor.constraint(equalToConstant: 56),

            topLine.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            topLine.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            topLine.topAnchor.constraint(equalTo: bar.topAnchor),

            controls.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 16),
            controls.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -16),
            controls.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            progress.widthAnchor.constraint(greaterThanOrEqualToConstant: 110),

            titleLabel.leadingAnchor.constraint(equalTo: videoContainer.leadingAnchor, constant: 18),
            titleLabel.bottomAnchor.constraint(equalTo: videoContainer.bottomAnchor, constant: -14),

            audioArtwork.centerXAnchor.constraint(equalTo: videoContainer.centerXAnchor),
            audioArtwork.centerYAnchor.constraint(equalTo: videoContainer.centerYAnchor, constant: -8),
            audioArtwork.widthAnchor.constraint(equalToConstant: 112),
            audioArtwork.heightAnchor.constraint(equalToConstant: 112),
            audioCaption.centerXAnchor.constraint(equalTo: videoContainer.centerXAnchor),
            audioCaption.topAnchor.constraint(equalTo: audioArtwork.bottomAnchor, constant: 14)
        ])

        addSubview(hud)
        NSLayoutConstraint.activate([
            hud.centerXAnchor.constraint(equalTo: videoContainer.centerXAnchor),
            hud.centerYAnchor.constraint(equalTo: videoContainer.centerYAnchor, constant: -78)
        ])

        hint.font = PXFont.regular(11)
        hint.textColor = PXColor.textTertiary
        hint.alignment = .center
        hint.translatesAutoresizingMaskIntoConstraints = false
        videoContainer.addSubview(hint)
        NSLayoutConstraint.activate([
            hint.centerXAnchor.constraint(equalTo: videoContainer.centerXAnchor),
            hint.bottomAnchor.constraint(equalTo: videoContainer.bottomAnchor, constant: -46)
        ])

        // 帧预览浮层：手动摆放，不参与自动布局
        preview.frame = NSRect(origin: .zero, size: FramePreviewView.preferredSize)
        preview.isHidden = true
        addSubview(preview)

        addTimeObserver()
        observeStatus()
    }

    override func layout() {
        super.layout()
        applyVideoZoomGeometry()
        if !preview.isHidden { positionPreview(at: previewFraction) }
    }

    override func scrollWheel(with event: NSEvent) {
        let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 6
        if handleVideoZoomScroll(delta: delta, modifiers: event.modifierFlags, locationInWindow: event.locationInWindow) {
            return
        }
        super.scrollWheel(with: event)
    }

    // MARK: 画面缩放（Ctrl + 滚轮）

    /// 返回 true 表示这次滚轮事件已用于缩放画面
    @discardableResult
    private func handleVideoZoomScroll(delta: CGFloat, modifiers: NSEvent.ModifierFlags, locationInWindow: NSPoint) -> Bool {
        guard modifiers.contains(.control), currentItem?.kind == .video, hasItem, abs(delta) > 0.0001 else { return false }
        let point = videoContainer.convert(locationInWindow, from: nil)
        guard videoContainer.bounds.contains(point) else { return false }
        let clampedDelta = max(-30, min(30, delta))
        let factor = exp(clampedDelta * 0.012)
        return applyVideoZoom(videoZoom * factor, anchor: point, showHUD: true)
    }

    /// 以 anchor（画面区坐标）为中心缩放到 newZoom；anchor 为 nil 时以画面中心缩放
    @discardableResult
    private func applyVideoZoom(_ newZoom: CGFloat, anchor: NSPoint?, showHUD: Bool) -> Bool {
        guard currentItem?.kind == .video, hasItem else { return false }
        let size = videoContainer.bounds.size
        guard size.width > 0, size.height > 0 else { return false }
        let clamped = min(max(newZoom, Self.minVideoZoom), Self.maxVideoZoom)
        guard abs(clamped - videoZoom) > 0.0005 else { return false }

        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let focus = anchor ?? center
        let ratio = clamped / videoZoom
        if clamped <= 1.0001 {
            videoZoomOffset = .zero
        } else {
            let relX = focus.x - center.x
            let relY = focus.y - center.y
            videoZoomOffset = CGPoint(
                x: relX * (1 - ratio) + ratio * videoZoomOffset.x,
                y: relY * (1 - ratio) + ratio * videoZoomOffset.y
            )
        }
        videoZoom = clamped
        applyVideoZoomGeometry()
        if showHUD {
            hud.show("画面缩放 \(Int((clamped * 100).rounded()))%", duration: 0.8)
        }
        return true
    }

    /// 用 layer 的缩放变换显示画面：视频本身仍按比例居中，整体再放大 / 缩小并裁剪在画面区内
    private func applyVideoZoomGeometry() {
        let size = videoContainer.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        playerLayer.bounds = CGRect(origin: .zero, size: size)
        playerLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        if videoZoom <= 1.0001 {
            videoZoomOffset = .zero
        } else {
            // 放大后画面必须始终盖满画面区，不允许拖出黑边
            let maxOffsetX = size.width * (videoZoom - 1) / 2
            let maxOffsetY = size.height * (videoZoom - 1) / 2
            videoZoomOffset.x = min(max(videoZoomOffset.x, -maxOffsetX), maxOffsetX)
            videoZoomOffset.y = min(max(videoZoomOffset.y, -maxOffsetY), maxOffsetY)
        }
        playerLayer.position = CGPoint(x: center.x + videoZoomOffset.x, y: center.y + videoZoomOffset.y)
        playerLayer.transform = CATransform3DMakeScale(videoZoom, videoZoom, 1)
        CATransaction.commit()
    }

    /// 恢复画面到适应窗口（100%）
    func resetVideoZoom() {
        guard hasItem, currentItem?.kind == .video else { return }
        videoZoom = 1.0
        videoZoomOffset = .zero
        applyVideoZoomGeometry()
        hud.show("画面缩放 100%", duration: 0.9)
    }

    func zoomVideo(by factor: CGFloat) {
        guard hasItem, currentItem?.kind == .video else { return }
        applyVideoZoom(videoZoom * factor, anchor: nil, showHUD: true)
    }

    // MARK: 对外接口

    func show(item: MediaItem) {
        currentItem = item
        frameStepTarget = nil
        titleLabel.stringValue = item.name
        duration = 0
        progress.value = 0
        timeLabel.stringValue = "00:00 / 00:00"

        // 换片时画面缩放回到默认
        videoZoom = 1.0
        videoZoomOffset = .zero
        let isAudio = item.kind == .audio
        audioArtwork.isHidden = !isAudio
        audioCaption.isHidden = !isAudio
        audioCaption.stringValue = isAudio ? "\(item.kindText) 音频" : ""
        applyVideoZoomGeometry()

        let playerItem = AVPlayerItem(url: item.url)
        player.replaceCurrentItem(with: playerItem)
        player.actionAtItemEnd = .pause
        currentRate = 1.0
        player.defaultRate = 1.0
        updateSpeedButton()
        hint.isHidden = false
        hud.hide(animated: false)
        watchEnd(of: playerItem)
        preparePreview(for: item)
        if isAudio {
            frameDurationTask?.cancel()
        } else {
            loadFrameDuration(for: item.url)
        }
        updateScreenshotButton()

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.player.play()
        }
    }

    func togglePlay() {
        guard player.currentItem != nil else { return }
        if player.timeControlStatus == .playing {
            player.pause()
            frameStepTarget = nil
            playButton.isPlaying = false
            updateScreenshotButton()
            return
        }
        frameStepTarget = nil
        if let itemDuration = player.currentItem?.duration.seconds,
           itemDuration.isFinite,
           player.currentTime().seconds >= itemDuration - 0.05 {
            player.seek(to: .zero)
        }
        player.play()
        playButton.isPlaying = true
        updateScreenshotButton()
    }

    func pause() {
        player.pause()
        playButton.isPlaying = false
        updateScreenshotButton()
    }

    func stop() {
        player.pause()
        frameStepTarget = nil
        player.replaceCurrentItem(with: nil)
        currentItem = nil
        previewGenerator?.cancelAllCGImageGeneration()
        previewGenerator = nil
        previewGeneration += 1
        isGeneratingThumbnail = false
        queuedThumbnailBucket = nil
        previewCache.removeAll()
        previewCacheOrder.removeAll()
        currentPreviewBucket = nil
        preview.image = nil
        hidePreview()
        updateScreenshotButton()
    }

    /// 从头重播当前视频（循环模式 / 单个视频顺序播放时使用）
    func replay(hud text: String? = nil) {
        guard player.currentItem != nil else { return }
        frameStepTarget = nil
        progress.value = 0
        updateTimeLabel(currentTime: 0)
        hud.hide(animated: false)
        player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            guard let self else { return }
            self.player.play()
        }
        if let text { hud.show(text, duration: 1.4) }
    }

    func seek(by seconds: Double) {
        guard player.currentItem != nil else { return }
        frameStepTarget = nil
        let now = player.currentTime().seconds
        guard now.isFinite else { return }
        var target = now + seconds
        if duration > 0 { target = min(max(0, target), duration) }
        target = max(0, target)
        player.seek(
            to: CMTime(seconds: target, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
        updateTimeLabel(currentTime: target)
        progress.value = duration > 0 ? CGFloat(target / duration) : 0
        hud.show(seconds > 0 ? "快进 \(Int(abs(seconds))) 秒" : "快退 \(Int(abs(seconds))) 秒", duration: 0.8)
    }

    /// 逐帧前进 / 后退（暂停时使用）
    func stepFrame(by direction: Int) {
        guard player.currentItem != nil, direction != 0 else { return }
        player.pause()

        let now = player.currentTime()
        guard now.seconds.isFinite else { return }

        // 连按的时候，上一次的 seek 可能还没完成，此时用上一次的目标作为基准，
        // 否则每次都会从同一个旧时间算起，连按 5 次也只走 1 帧。
        let step = CMTime(seconds: frameDuration, preferredTimescale: 60000)
        let base: CMTime
        if let pending = frameStepTarget, abs(pending.seconds - now.seconds) <= max(frameDuration * 2, 0.12) {
            base = pending
        } else {
            base = now
        }

        var target = direction > 0 ? CMTimeAdd(base, step) : CMTimeSubtract(base, step)
        if target.seconds < 0 { target = .zero }
        if duration > 0 {
            let end = CMTime(seconds: duration, preferredTimescale: 60000)
            if CMTimeCompare(target, end) > 0 { target = end }
        }
        frameStepTarget = target

        // 先按目标时间更新界面，seek 完成后再以真实落点校正
        updateTimeLabel(currentTime: target.seconds)
        if duration > 0 {
            progress.value = CGFloat(min(max(target.seconds / duration, 0), 1))
        }

        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            guard let self else { return }
            let landed = self.player.currentTime().seconds
            guard landed.isFinite else { return }
            if self.frameStepTarget == nil || self.frameStepTarget == target {
                self.frameStepTarget = CMTime(seconds: landed, preferredTimescale: 60000)
            }
            self.updateTimeLabel(currentTime: landed)
            if self.duration > 0 {
                self.progress.value = CGFloat(min(max(landed / self.duration, 0), 1))
            }
        }
    }

    /// 单帧时长（秒），自检与逐帧步进使用
    var currentFrameDuration: Double { frameDuration }

    private func loadFrameDuration(for url: URL) {
        frameDuration = 1.0 / 30.0
        frameDurationTask?.cancel()
        let asset = AVURLAsset(url: url)
        frameDurationTask = Task { [weak self] in
            var step: Double = 0
            if let track = try? await asset.loadTracks(withMediaType: .video).first {
                if let minDuration = try? await track.load(.minFrameDuration),
                   minDuration.isNumeric, minDuration.seconds > 0.0005 {
                    step = minDuration.seconds
                } else if let rate = try? await track.load(.nominalFrameRate), rate > 0.01 {
                    step = 1.0 / Double(rate)
                }
            }
            guard step > 0 else { return }
            await MainActor.run { [weak self] in
                self?.frameDuration = min(max(step, 1.0 / 240.0), 1.0)
            }
        }
    }

    func changeRate(by direction: Int) {
        guard player.currentItem != nil else { return }
        let index = Self.rates.firstIndex(of: currentRate) ?? 3
        let newIndex = min(max(0, index + direction), Self.rates.count - 1)
        guard newIndex != index else {
            hud.show(direction > 0 ? "已是最快 \(formattedRate(Self.rates[newIndex]))" : "已是最慢 \(formattedRate(Self.rates[newIndex]))", duration: 0.9)
            return
        }
        currentRate = Self.rates[newIndex]
        player.defaultRate = currentRate
        if player.timeControlStatus == .playing {
            player.rate = currentRate
        }
        updateSpeedButton()
        hud.show("倍速 \(formattedRate(currentRate))", duration: 0.9)
    }

    func setRate(_ rate: Float) {
        currentRate = rate
        player.defaultRate = rate
        if player.timeControlStatus == .playing {
            player.rate = rate
        }
        updateSpeedButton()
        hud.show("倍速 \(formattedRate(rate))", duration: 0.9)
    }

    func setPlaybackMode(_ mode: PlaybackMode) {
        repeatControl.mode = mode
    }

    func showHUD(_ text: String, duration: TimeInterval = 1.4) {
        hud.show(text, duration: duration)
    }

    // MARK: 截取当前画面

    private static let screenshotFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMddHHmmss"
        return formatter
    }()

    private var lastSavedScreenshot: URL?

    /// 只有暂停 / 播完时才露出截图按钮
    private func updateScreenshotButton() {
        let shouldShow = player.currentItem != nil
            && player.timeControlStatus == .paused
            && currentItem?.kind == .video
        screenshotButton.isHidden = !shouldShow
    }

    @objc private func captureFrameTapped() {
        captureCurrentFrame()
    }

    private func captureCurrentFrame() {
        guard currentItem?.kind == .video else {
            hud.show("音频文件没有画面可截取", duration: 2.0)
            return
        }
        guard let item = player.currentItem else { return }
        let time = player.currentTime()
        hud.show("正在截取画面…", duration: 1.2)

        let generator = AVAssetImageGenerator(asset: item.asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero

        Task { [weak self] in
            let image = try? await generator.image(at: time).image
            await MainActor.run { [weak self] in
                guard let self else { return }
                guard let image else {
                    self.hud.show("截取失败：这一帧读不出来", duration: 2.4)
                    return
                }
                self.saveScreenshot(image)
            }
        }
    }

    /// 存到 下载/PlayerX/yyyyMMddHHmmss.png（文件夹不存在就建，同名再点加 -2）
    private func saveScreenshot(_ image: CGImage) {
        let fileManager = FileManager.default
        guard let downloads = fileManager.urls(for: .downloadsDirectory, in: .userDomainMask).first else {
            hud.show("截取失败：找不到「下载」文件夹", duration: 2.6)
            return
        }
        let folder = downloads.appendingPathComponent("PlayerX", isDirectory: true)
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            hud.show("截取失败：无法创建 PlayerX 文件夹", duration: 2.6)
            return
        }

        let stamp = Self.screenshotFormatter.string(from: Date())
        var url = folder.appendingPathComponent("\(stamp).png")
        var duplicate = 2
        while fileManager.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(stamp)-\(duplicate).png")
            duplicate += 1
        }

        let rep = NSBitmapImageRep(cgImage: image)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            hud.show("截取失败：无法生成 PNG", duration: 2.6)
            return
        }

        do {
            try data.write(to: url, options: .atomic)
            lastSavedScreenshot = url
            hud.show("已保存到 下载/PlayerX/\(url.lastPathComponent)", duration: 3.0)
        } catch {
            hud.show("截取失败：\(error.localizedDescription)", duration: 2.8)
        }
    }

    var debugScreenshotButtonInfo: String {
        "hidden=\(screenshotButton.isHidden) size=\(screenshotButton.frame.size) last=\(lastSavedScreenshot?.lastPathComponent ?? "-")"
    }

    func debugCaptureScreenshot() { captureCurrentFrame() }

    // MARK: 进度条帧预览

    private func preparePreview(for item: MediaItem) {
        previewGenerator?.cancelAllCGImageGeneration()
        previewThrottleWorkItem?.cancel()
        previewThrottleWorkItem = nil
        previewGeneration += 1
        isGeneratingThumbnail = false
        queuedThumbnailBucket = nil
        previewCache.removeAll()
        previewCacheOrder.removeAll()
        currentPreviewBucket = nil
        preview.image = nil
        hidePreview()

        // 音频没有画面帧，进度条不需要预览
        guard item.kind == .video else {
            previewGenerator = nil
            return
        }

        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: item.url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 360, height: 360)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.06, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.06, preferredTimescale: 600)
        previewGenerator = generator
    }

    private func showPreview(at fraction: CGFloat) {
        guard hasItem, currentItem?.kind == .video, duration > 0 else { return }
        previewFraction = min(max(fraction, 0), 1)
        let seconds = min(max(Double(previewFraction) * duration, 0), max(duration - 0.02, 0))
        preview.timeText = "\(formatTime(seconds)) / \(formatTime(duration))"
        preview.isHidden = false
        positionPreview(at: previewFraction)
        requestThumbnail(at: seconds)
    }

    private func hidePreview() {
        previewThrottleWorkItem?.cancel()
        previewThrottleWorkItem = nil
        queuedThumbnailBucket = nil
        currentPreviewBucket = nil
        preview.isHidden = true
    }

    private func positionPreview(at fraction: CGFloat) {
        let sliderFrame = progress.convert(progress.bounds, to: self)
        let size = preview.frame.size
        guard sliderFrame.width > 0, bounds.width > size.width + 12 else { return }
        let centerX = sliderFrame.minX + min(max(fraction, 0), 1) * sliderFrame.width
        let x = min(max(centerX - size.width / 2, 6), bounds.width - size.width - 6)
        var y = bar.frame.maxY + 10
        if y + size.height > bounds.height - 6 {
            y = max(bar.frame.maxY + 6, bounds.height - size.height - 6)
        }
        preview.frame = NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    private func requestThumbnail(at seconds: Double) {
        let bucket = Int((seconds * 5).rounded(.down))
        currentPreviewBucket = bucket
        if let cached = previewCache[bucket] {
            previewThrottleWorkItem?.cancel()
            previewThrottleWorkItem = nil
            preview.image = cached
            return
        }

        // 拖动时鼠标事件很密，节流后再解码；旧图先留着，等新的解出来再替换，避免闪烁
        previewThrottleWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.generateThumbnail(bucket: bucket)
        }
        previewThrottleWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: work)
    }

    @MainActor
    private func generateThumbnail(bucket: Int) {
        guard let generator = previewGenerator, duration > 0 else { return }
        // 已经在解上一张：记下最新需要的位置，等这一张解完再补，避免多个解码同时排队
        if isGeneratingThumbnail {
            queuedThumbnailBucket = bucket
            return
        }
        isGeneratingThumbnail = true
        let generation = previewGeneration
        let seconds = min((Double(bucket) + 0.5) / 5.0, max(duration - 0.02, 0))
        let time = CMTime(seconds: seconds, preferredTimescale: 600)
        Task { [weak self] in
            let result = try? await generator.image(at: time)
            guard let self else { return }
            guard generation == self.previewGeneration else { return }
            self.isGeneratingThumbnail = false
            if let result {
                self.storeThumbnail(result.image, bucket: bucket)
                if self.currentPreviewBucket == bucket, !self.preview.isHidden {
                    self.preview.image = result.image
                }
            }
            if let next = self.queuedThumbnailBucket {
                self.queuedThumbnailBucket = nil
                if self.currentPreviewBucket == next {
                    self.generateThumbnail(bucket: next)
                }
            }
        }
    }

    private func storeThumbnail(_ image: CGImage, bucket: Int) {
        if previewCache[bucket] == nil {
            previewCacheOrder.append(bucket)
        }
        previewCache[bucket] = image
        while previewCacheOrder.count > 160 {
            let oldest = previewCacheOrder.removeFirst()
            previewCache.removeValue(forKey: oldest)
        }
    }

    // MARK: 音量

    /// 键盘 ↑ / ↓ 调音量（每次 5%）；静音状态下按 ↑ 会先恢复到上次听到的音量
    func adjustVolume(by delta: Float) {
        guard hasItem else { return }
        var base = isMuted ? lastAudibleVolume : volume
        if isMuted && base <= 0.001 { base = 0 }
        let target = min(max(base + delta, 0), 1)
        applyVolume(target, fromSlider: true)
    }

    private func applyVolume(_ newValue: Float, fromSlider: Bool) {
        volume = min(max(newValue, 0), 1)
        if volume > 0.001 {
            isMuted = false
            lastAudibleVolume = volume
        } else {
            isMuted = true
        }
        player.volume = isMuted ? 0 : volume
        if fromSlider {
            volumeSlider.value = CGFloat(volume)
            volumeSlider.toolTip = "音量 \(Int((volume * 100).rounded()))%"
            hud.show(isMuted ? "已静音" : "音量 \(Int((volume * 100).rounded()))%", duration: 0.7)
        }
        updateVolumeIcon()
    }

    private func updateVolumeIcon() {
        let effective = isMuted ? 0 : volume
        let symbol: String
        if effective < 0.001 {
            symbol = "speaker.slash.fill"
        } else if effective < 0.34 {
            symbol = "speaker.wave.1.fill"
        } else if effective < 0.67 {
            symbol = "speaker.wave.2.fill"
        } else {
            symbol = "speaker.wave.3.fill"
        }
        volumeButton.setSymbol(symbol, tooltip: effective < 0.001 ? "取消静音" : "静音（点击切换）")
        volumeButton.toolTip = effective < 0.001 ? "取消静音" : "静音（点击切换）"
    }

    @objc private func toggleMute() {
        if isMuted || volume < 0.001 {
            let restored = lastAudibleVolume > 0.001 ? lastAudibleVolume : 1.0
            isMuted = false
            volume = restored
            player.volume = restored
            volumeSlider.value = CGFloat(restored)
            volumeSlider.toolTip = "音量 \(Int((restored * 100).rounded()))%"
            hud.show("音量 \(Int((restored * 100).rounded()))%", duration: 0.8)
        } else {
            lastAudibleVolume = volume
            isMuted = true
            player.volume = 0
            volumeSlider.value = 0
            volumeSlider.toolTip = "音量 0%"
            hud.show("已静音", duration: 0.8)
        }
        updateVolumeIcon()
    }

    // MARK: 内部

    private func formattedRate(_ rate: Float) -> String {
        let value = Double(rate)
        if abs(value.rounded() - value) < 0.001 {
            return String(format: "%.0f×", value)
        }
        return String(format: "%.2f×", value)
    }

    private func updateSpeedButton() {
        let display = String(format: "%.2f", currentRate)
            .replacingOccurrences(of: "0$", with: "", options: .regularExpression)
        speedButton.title = display.hasSuffix(".") ? display + "0×" : display + "×"
    }

    private func updateTimeLabel(currentTime: Double) {
        let total = duration > 0 ? formatTime(duration) : "--:--"
        timeLabel.stringValue = "\(formatTime(currentTime)) / \(total)"
    }

    private func addTimeObserver() {
        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self else { return }
            let seconds = time.seconds
            guard seconds.isFinite else { return }
            self.refreshDurationIfNeeded()
            if !self.isScrubbing {
                self.updateTimeLabel(currentTime: seconds)
                if self.duration > 0 {
                    self.progress.value = CGFloat(min(max(seconds / self.duration, 0), 1))
                }
            }
        }
    }

    private var isScrubbing: Bool {
        guard let event = NSApp.currentEvent else { return false }
        return event.type == .leftMouseDown || event.type == .leftMouseDragged
    }

    private func refreshDurationIfNeeded() {
        guard let itemDuration = player.currentItem?.duration else { return }
        let seconds = itemDuration.seconds
        guard seconds.isFinite, seconds > 0 else { return }
        if abs(seconds - duration) > 0.01 {
            duration = seconds
            updateTimeLabel(currentTime: player.currentTime().seconds)
        }
    }

    private func observeStatus() {
        statusObservation = player.observe(\.timeControlStatus, options: [.new, .initial]) { [weak self] player, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                let playing = player.timeControlStatus == .playing
                self.playButton.isPlaying = playing
                self.updateScreenshotButton()
                if playing {
                    if !self.hint.isHidden { self.hint.isHidden = true }
                    // 启动瞬间 rate 可能还没生效，这里补一次，确保倍速确实生效
                    if abs(player.rate - self.currentRate) > 0.001 {
                        player.rate = self.currentRate
                    }
                }
            }
        }
    }

    private func watchEnd(of item: AVPlayerItem) {
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.hidePreview()
            self.onPlaybackEnded?()
        }
    }

    // MARK: 动作

    @objc private func togglePlayAction() { togglePlay() }
    func setSidebarVisible(_ visible: Bool) {
        sidebarButton.setSymbol(
            visible ? "sidebar.right" : "sidebar.left",
            tooltip: visible ? "隐藏列表（⌘L）" : "显示列表（⌘L）"
        )
    }

    @objc private func toggleSidebarTapped() { onToggleSidebar?() }

    @objc private func goPrevious() { onRequestStep?(-1) }
    @objc private func goNext() { onRequestStep?(1) }

    @objc private func showSpeedMenu() {
        let menu = NSMenu()
        for rate in Self.rates {
            let item = NSMenuItem(title: formattedRate(rate), action: #selector(selectRate(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = rate
            item.state = abs(rate - currentRate) < 0.001 ? .on : .off
            menu.addItem(item)
        }
        let origin = NSPoint(x: 0, y: speedButton.bounds.height + 6)
        menu.popUp(positioning: nil, at: origin, in: speedButton)
    }

    @objc private func selectRate(_ sender: NSMenuItem) {
        guard let rate = sender.representedObject as? Float else { return }
        setRate(rate)
    }

    // MARK: 自检钩子

    var debugPlayButtonInfo: String {
        let side = min(playButton.bounds.width, playButton.bounds.height)
        return "frame=\(playButton.frame.size) circle=\(side)x\(side)"
    }

    var debugInfo: String {
        let current = player.currentTime().seconds
        return "status=\(player.timeControlStatus.rawValue) rate=\(String(format: "%.2f", player.rate)) defaultRate=\(String(format: "%.2f", player.defaultRate)) duration=\(String(format: "%.2f", duration)) current=\(String(format: "%.2f", current.isFinite ? current : -1)) hasItem=\(player.currentItem != nil) kind=\(currentItem?.kind.displayName ?? "-") mode=\(repeatControl.mode.title) volume=\(String(format: "%.2f", player.volume)) muted=\(isMuted) zoom=\(String(format: "%.3f", videoZoom))"
    }

    func debugChangeRate(_ delta: Int) { changeRate(by: delta) }
    func debugSeek(_ seconds: Double) { seek(by: seconds) }
    func debugStepFrame(_ direction: Int) { stepFrame(by: direction) }
    func debugSetVolume(_ value: Float) { applyVolume(value, fromSlider: true) }
    func debugToggleMute() { toggleMute() }
    func debugAdjustVolume(_ delta: Float) { adjustVolume(by: delta) }

    /// 自检：模拟 Ctrl + 滚轮（不按 Ctrl 时应被忽略），返回这次事件有没有被用于缩放
    func debugScrollWheelZoom(delta: CGFloat, control: Bool, anchorFraction: CGPoint = CGPoint(x: 0.5, y: 0.5)) -> Bool {
        let size = videoContainer.bounds.size
        let point = NSPoint(x: size.width * anchorFraction.x, y: size.height * anchorFraction.y)
        let inWindow = videoContainer.convert(point, to: nil)
        let modifiers: NSEvent.ModifierFlags = control ? [.control] : []
        return handleVideoZoomScroll(delta: delta, modifiers: modifiers, locationInWindow: inWindow)
    }

    /// 自检：光标不在画面区（比如在工具栏上）时 Ctrl + 滚轮不应缩放
    func debugScrollWheelZoomOutside(delta: CGFloat) -> Bool {
        let point = NSPoint(x: -20, y: -20)
        let inWindow = videoContainer.convert(point, to: nil)
        return handleVideoZoomScroll(delta: delta, modifiers: [.control], locationInWindow: inWindow)
    }

    var debugZoomInfo: String {
        let layerFrame = playerLayer.frame
        return "zoom=\(String(format: "%.3f", videoZoom)) offset=(\(Int(videoZoomOffset.x)),\(Int(videoZoomOffset.y))) layerFrame=(\(Int(layerFrame.minX)),\(Int(layerFrame.minY)),\(Int(layerFrame.width))x\(Int(layerFrame.height))) stage=\(Int(videoContainer.bounds.width))x\(Int(videoContainer.bounds.height)) audio=\(!audioArtwork.isHidden) audioCaption=\(audioCaption.stringValue)"
    }
    func debugSetPlaybackMode(_ mode: PlaybackMode) { repeatControl.mode = mode; onChangePlaybackMode?(mode) }
    /// 模拟用鼠标点击第 index 个播放顺序图标，验证命中区域
    func debugClickRepeatSegment(_ index: Int) {
        let x = CGFloat(index) * repeatControl.bounds.width / CGFloat(PlaybackMode.allCases.count)
            + repeatControl.bounds.width / CGFloat(PlaybackMode.allCases.count) / 2
        let inWindow = repeatControl.convert(NSPoint(x: x, y: repeatControl.bounds.midY), to: nil)
        guard let event = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: inWindow,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window?.windowNumber ?? 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        ) else { return }
        repeatControl.mouseDown(with: event)
    }
    /// 跳到接近结尾，用来验证播完后的行为
    func debugSeekNearEnd(offset: Double = 0.35) {
        guard duration > offset else { return }
        player.seek(
            to: CMTime(seconds: duration - offset, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
    }

    // MARK: 自检钩子（帧预览 / 画面区层级）

    /// 自检：向画面区中心真实派发一次左键单击（走窗口事件分发），返回点击前后的播放状态。
    /// 期望 after 与 before 相同——点画面不应切换播放。
    func debugClickStageCenter() -> String {
        let before = isPlaying
        let gestures = videoContainer.gestureRecognizers.count
        guard let window else { return "no-window gestures=\(gestures) before=\(before)" }
        let keyBefore = window.isKeyWindow
        let location = videoContainer.convert(
            NSPoint(x: videoContainer.bounds.midX, y: videoContainer.bounds.midY),
            to: nil
        )
        let hitName: String
        if let content = window.contentView,
           let hit = content.hitTest(content.convert(location, from: nil)) {
            hitName = String(describing: type(of: hit))
        } else {
            hitName = "nil"
        }
        guard let down = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: location,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        ), let up = NSEvent.mouseEvent(
            with: .leftMouseUp,
            location: location,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime + 0.04,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 1,
            clickCount: 1,
            pressure: 0
        ) else { return "no-event gestures=\(gestures) before=\(before)" }

        window.sendEvent(down)
        window.sendEvent(up)
        return "hit=\(hitName) gestures=\(gestures) keyBefore=\(keyBefore) keyAfter=\(window.isKeyWindow) before=\(before) after=\(isPlaying)"
    }

    /// 自检：点一次播放按钮（走按钮自己的 target/action），返回点击前后按钮与播放器的状态
    func debugClickPlayButton() -> String {
        let before = playButton.isPlaying
        playButton.performClick(nil)
        return "before=\(before) afterButton=\(playButton.isPlaying) status=\(player.timeControlStatus.rawValue) rate=\(String(format: "%.2f", player.rate))"
    }

    /// 模拟鼠标停在进度条的某个比例位置（0~1），nil 表示移开
    func debugHoverProgress(_ fraction: CGFloat?) {
        if let fraction {
            showPreview(at: fraction)
        } else {
            hidePreview()
        }
    }

    var debugPreviewInfo: String {
        let frame = preview.frame
        return "hidden=\(preview.isHidden) hasImage=\(preview.image != nil) time=\(preview.timeText) bucket=\(currentPreviewBucket.map(String.init) ?? "-") frame=(\(Int(frame.minX)),\(Int(frame.minY)),\(Int(frame.width))x\(Int(frame.height))) cache=\(previewCache.count)"
    }

    /// 画面区里是否只有文字（没有任何按钮 / 图标）
    var debugStageSubviews: String {
        let names = videoContainer.subviews.map { String(describing: type(of: $0)) }
        let buttons = videoContainer.subviews.filter { $0 is NSButton }.count
        return "subviews=[\(names.joined(separator: ","))] buttons=\(buttons)"
    }

    /// 进度条在窗口里的可点击位置（自检用来验证真鼠标悬停）
    var debugProgressFrameInWindow: NSRect {
        progress.convert(progress.bounds, to: nil)
    }

    /// 自检：构造鼠标事件走一遍「进度条 → 预览」的真实回调链
    func debugSimulateSliderHover(_ fraction: CGFloat?) {
        if let fraction {
            let location = progress.convert(
                NSPoint(x: fraction * progress.bounds.width, y: progress.bounds.midY),
                to: nil
            )
            guard let event = NSEvent.mouseEvent(
                with: .mouseMoved,
                location: location,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window?.windowNumber ?? 0,
                context: nil,
                eventNumber: 0,
                clickCount: 0,
                pressure: 0
            ) else { return }
            progress.mouseMoved(with: event)
        } else {
            let location = progress.convert(NSPoint(x: -10, y: progress.bounds.midY), to: nil)
            guard let event = NSEvent.enterExitEvent(
                with: .mouseExited,
                location: location,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window?.windowNumber ?? 0,
                context: nil,
                eventNumber: 0,
                trackingNumber: 0,
                userData: nil
            ) else { return }
            progress.mouseExited(with: event)
        }
    }

    var debugCurrentTime: Double {
        let value = player.currentTime().seconds
        return value.isFinite ? value : -1
    }
}
