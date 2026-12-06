import AppKit

// MARK: - 开关（自定义配色）

final class PXSwitch: NSView {
    var isOn: Bool = false {
        didSet {
            guard isOn != oldValue else { return }
            needsDisplay = true
        }
    }

    var onToggle: ((Bool) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 36).isActive = true
        heightAnchor.constraint(equalToConstant: 20).isActive = true
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        let track = NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        (isOn ? PXColor.accent : NSColor.white.withAlphaComponent(0.16)).setFill()
        track.fill()

        let knobSize: CGFloat = bounds.height - 4
        let knobX = isOn ? bounds.width - knobSize - 2 : 2
        let knobRect = NSRect(x: knobX, y: 2, width: knobSize, height: knobSize)
        NSColor.white.setFill()
        NSBezierPath(ovalIn: knobRect).fill()
    }

    override func mouseDown(with event: NSEvent) {
        isOn.toggle()
        onToggle?(isOn)
    }
}

// MARK: - 画布

final class ImageCanvas: NSView {
    var image: CGImage? {
        didSet { needsDisplay = true }
    }
    var imageRect: CGRect = .zero {
        didSet { needsDisplay = true }
    }
    var interpolation: CGInterpolationQuality = .high

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        guard let image, imageRect.width > 0, imageRect.height > 0 else { return }

        let drawRect = CGRect(x: imageRect.minX, y: 0, width: imageRect.width, height: imageRect.height)

        context.saveGState()
        context.interpolationQuality = interpolation
        context.setShadow(
            offset: CGSize(width: 0, height: -10),
            blur: 30,
            color: NSColor.black.withAlphaComponent(0.55).cgColor
        )
        // 视图坐标是翻转的，先围绕图片位置翻回来，否则图片会上下颠倒
        context.translateBy(x: 0, y: imageRect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: drawRect)
        context.restoreGState()

        // 细微描边，深色背景上更有边界感
        let border = NSBezierPath(roundedRect: imageRect, xRadius: 2, yRadius: 2)
        NSColor.white.withAlphaComponent(0.08).setStroke()
        border.lineWidth = 1
        border.stroke()
    }
}

// MARK: - 支持 Ctrl + 滚轮 / 双指捏合缩放的滚动视图

final class ZoomScrollView: NSScrollView {
    var onControlScroll: ((CGFloat, NSPoint) -> Void)?
    var onMagnify: ((CGFloat, NSPoint) -> Void)?

    override func scrollWheel(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {
            let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 6
            onControlScroll?(delta, event.locationInWindow)
            return
        }
        super.scrollWheel(with: event)
    }

    override func magnify(with event: NSEvent) {
        onMagnify?(event.magnification, event.locationInWindow)
    }
}

// MARK: - 自绘滚动指示条

final class OverlayScroller: NSView {
    enum Axis { case horizontal, vertical }

    private let axis: Axis
    var visibleFraction: CGFloat = 1 { didSet { needsDisplay = true } }
    var scrollFraction: CGFloat = 0 { didSet { needsDisplay = true } }
    var onScroll: ((CGFloat) -> Void)?

    private var hovered = false
    private var trackingArea: NSTrackingArea?
    private var dragStart: NSPoint = .zero
    private var dragStartFraction: CGFloat = 0

    init(axis: Axis) {
        self.axis = axis
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let thickness = axis == .horizontal ? bounds.height : bounds.width
        let length = axis == .horizontal ? bounds.width : bounds.height
        guard length > 1, thickness > 1 else { return }

        let visible = max(thickness * 1.6, min(length, length * max(visibleFraction, 0.02)))
        let start = min(max(0, scrollFraction * length), max(0, length - visible))
        let rect = axis == .horizontal
            ? NSRect(x: start, y: 0, width: visible, height: thickness)
            : NSRect(x: 0, y: start, width: thickness, height: visible)

        let radius = thickness / 2
        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        NSColor.white.withAlphaComponent(hovered ? 0.55 : 0.34).setFill()
        path.fill()
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let length = axis == .horizontal ? bounds.width : bounds.height
        guard length > 1 else { return }
        let click = (axis == .horizontal ? point.x : point.y) / length
        let visible = max(visibleFraction, 0.02)

        if click < scrollFraction || click > scrollFraction + visible {
            let target = min(max(0, click - visible / 2), max(0, 1 - visible))
            scrollFraction = target
            onScroll?(target)
        }
        dragStart = point
        dragStartFraction = scrollFraction
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let length = axis == .horizontal ? bounds.width : bounds.height
        guard length > 1 else { return }
        let delta = axis == .horizontal ? (point.x - dragStart.x) / length : (point.y - dragStart.y) / length
        let visible = max(visibleFraction, 0.02)
        let target = min(max(0, dragStartFraction + delta), max(0, 1 - visible))
        scrollFraction = target
        onScroll?(target)
    }
}

// MARK: - 看图视图

final class ImageViewerView: NSView {
    // 状态
    private var item: MediaItem?
    private var imageSize: CGSize = .zero
    private var zoom: CGFloat = 1
    private var fitMode = true
    private var isLayingOut = false
    private var hasAnimatedImage = false

    // 组件
    private let scrollView = ZoomScrollView()
    private let canvas = ImageCanvas()
    private let bar = NSView()
    private let prevButton: CircleButton
    private let nextButton: CircleButton
    private let fitButton = PillButton(title: "适应", style: .toggle)
    private let actualSizeButton = PillButton(title: "1:1", style: .toggle)
    private let minusButton: CircleButton
    private let plusButton: CircleButton
    private let zoomSlider = PXSlider()
    private let zoomLabel = NSTextField(labelWithString: "100%")
    private let sizeLabel = NSTextField(labelWithString: "")
    private let sidebarButton = CircleButton(symbol: "sidebar.right", tooltip: "隐藏列表（⌘L）", diameter: 26, target: nil, action: nil)
    private let loopSwitch = PXSwitch()
    private let loopLabel = NSTextField(labelWithString: "循环播放")
    private let loopStack = NSStackView()
    private let hScroller = OverlayScroller(axis: .horizontal)
    private let vScroller = OverlayScroller(axis: .vertical)
    private let errorLabel = NSTextField(labelWithString: "无法显示这张图片")
    private let toast = FlashLabel()
    private let gifPlayer = AnimatedImagePlayer()

    var onRequestStep: ((Int) -> Void)?
    var onToggleSidebar: (() -> Void)?

    private let minZoom: CGFloat = 0.02
    private let maxZoom: CGFloat = 16

    // MARK: 初始化

    override init(frame frameRect: NSRect) {
        prevButton = CircleButton(symbol: "chevron.left", tooltip: "上一张（←）", target: nil, action: nil)
        nextButton = CircleButton(symbol: "chevron.right", tooltip: "下一张（→）", target: nil, action: nil)
        minusButton = CircleButton(symbol: "minus", tooltip: "缩小（⌘-）", diameter: 24, target: nil, action: nil)
        plusButton = CircleButton(symbol: "plus", tooltip: "放大（⌘+）", diameter: 24, target: nil, action: nil)
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = PXColor.stage.cgColor

        // 滚动视图
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.autohidesScrollers = false
        scrollView.scrollerKnobStyle = .light
        scrollView.scrollerStyle = .legacy
        scrollView.drawsBackground = true
        scrollView.backgroundColor = PXColor.stage
        scrollView.borderType = .noBorder
        scrollView.appearance = NSAppearance(named: .darkAqua)
        scrollView.documentView = canvas
        scrollView.allowsMagnification = false
        addSubview(scrollView)

        canvas.frame = CGRect(origin: .zero, size: CGSize(width: 1, height: 1))

        scrollView.onControlScroll = { [weak self] delta, windowPoint in
            guard let self, self.imageSize.width > 0 else { return }
            let pointInClip = self.scrollView.contentView.convert(windowPoint, from: nil)
            let factor = self.zoomFactor(forScrollDelta: delta)
            self.fitMode = false
            self.applyZoom(self.zoom * factor, anchorInClip: pointInClip)
        }

        scrollView.onMagnify = { [weak self] magnification, windowPoint in
            guard let self, self.imageSize.width > 0 else { return }
            let pointInClip = self.scrollView.contentView.convert(windowPoint, from: nil)
            self.fitMode = false
            self.applyZoom(self.zoom * (1 + magnification), anchorInClip: pointInClip)
        }

        for scroller in [hScroller, vScroller] {
            addSubview(scroller)
            scroller.isHidden = true
        }
        hScroller.onScroll = { [weak self] fraction in self?.scrollTo(fraction: fraction, horizontal: true) }
        vScroller.onScroll = { [weak self] fraction in self?.scrollTo(fraction: fraction, horizontal: false) }

        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(clipViewBoundsChanged),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )

        let doubleClick = NSClickGestureRecognizer(target: self, action: #selector(handleDoubleClick(_:)))
        doubleClick.numberOfClicksRequired = 2
        scrollView.contentView.addGestureRecognizer(doubleClick)

        // 底部工具栏
        bar.wantsLayer = true
        bar.layer?.backgroundColor = PXColor.panel.cgColor
        bar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bar)

        let topLine = Hairline()
        bar.addSubview(topLine)

        prevButton.target = self
        prevButton.action = #selector(goPrevious)
        nextButton.target = self
        nextButton.action = #selector(goNext)

        fitButton.target = self
        fitButton.action = #selector(zoomToFit)
        actualSizeButton.target = self
        actualSizeButton.action = #selector(zoomToActualSize)

        minusButton.target = self
        minusButton.action = #selector(zoomOut)
        plusButton.target = self
        plusButton.action = #selector(zoomIn)

        zoomSlider.onChanged = { [weak self] value in
            guard let self else { return }
            let target = self.minZoom * pow(self.maxZoom / self.minZoom, CGFloat(value))
            self.fitMode = false
            self.applyZoom(target, anchorInClip: nil)
        }

        zoomLabel.font = PXFont.mono(11)
        zoomLabel.textColor = PXColor.textSecondary
        zoomLabel.alignment = .right
        zoomLabel.translatesAutoresizingMaskIntoConstraints = false
        zoomLabel.widthAnchor.constraint(equalToConstant: 44).isActive = true

        sizeLabel.font = PXFont.mono(11)
        sizeLabel.textColor = PXColor.textTertiary
        sizeLabel.translatesAutoresizingMaskIntoConstraints = false

        loopLabel.font = PXFont.regular(11)
        loopLabel.textColor = PXColor.textSecondary
        loopSwitch.isOn = true
        loopSwitch.onToggle = { [weak self] on in self?.loopToggled(on) }

        loopStack.orientation = .horizontal
        loopStack.spacing = 7
        loopStack.alignment = .centerY
        loopStack.translatesAutoresizingMaskIntoConstraints = false
        loopStack.addArrangedSubview(loopLabel)
        loopStack.addArrangedSubview(loopSwitch)
        loopStack.isHidden = true

        let divider = Hairline(axis: .vertical)
        divider.heightAnchor.constraint(equalToConstant: 16).isActive = true
        divider.widthAnchor.constraint(equalToConstant: 1).isActive = true

        let leftStack = NSStackView(views: [prevButton, nextButton, divider, fitButton, actualSizeButton])
        leftStack.orientation = .horizontal
        leftStack.spacing = 8
        leftStack.alignment = .centerY
        leftStack.setCustomSpacing(12, after: nextButton)
        leftStack.setCustomSpacing(12, after: divider)
        leftStack.translatesAutoresizingMaskIntoConstraints = false

        let zoomStack = NSStackView(views: [minusButton, zoomSlider, plusButton, zoomLabel])
        zoomStack.orientation = .horizontal
        zoomStack.spacing = 9
        zoomStack.alignment = .centerY
        zoomStack.translatesAutoresizingMaskIntoConstraints = false

        bar.addSubview(leftStack)
        bar.addSubview(zoomStack)
        bar.addSubview(loopStack)
        bar.addSubview(sizeLabel)

        sidebarButton.target = self
        sidebarButton.action = #selector(toggleSidebarTapped)
        bar.addSubview(sidebarButton)

        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor),
            bar.heightAnchor.constraint(equalToConstant: 56),

            topLine.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            topLine.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            topLine.topAnchor.constraint(equalTo: bar.topAnchor),

            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bar.topAnchor),

            leftStack.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 16),
            leftStack.centerYAnchor.constraint(equalTo: bar.centerYAnchor),

            zoomStack.centerXAnchor.constraint(equalTo: bar.centerXAnchor),
            zoomStack.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            zoomStack.leadingAnchor.constraint(greaterThanOrEqualTo: leftStack.trailingAnchor, constant: 16),

            sidebarButton.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -12),
            sidebarButton.centerYAnchor.constraint(equalTo: bar.centerYAnchor),

            sizeLabel.trailingAnchor.constraint(equalTo: sidebarButton.leadingAnchor, constant: -12),
            sizeLabel.centerYAnchor.constraint(equalTo: bar.centerYAnchor),

            loopStack.trailingAnchor.constraint(equalTo: sizeLabel.leadingAnchor, constant: -16),
            loopStack.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            loopStack.leadingAnchor.constraint(greaterThanOrEqualTo: zoomStack.trailingAnchor, constant: 14)
        ])

        let sliderWidth = zoomSlider.widthAnchor.constraint(equalToConstant: 128)
        sliderWidth.priority = .defaultHigh
        sliderWidth.isActive = true

        // 错误提示
        errorLabel.font = PXFont.regular(12.5)
        errorLabel.textColor = PXColor.textSecondary
        errorLabel.alignment = .center
        errorLabel.isHidden = true
        errorLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(errorLabel)
        NSLayoutConstraint.activate([
            errorLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            errorLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor)
        ])

        // 提示语
        addSubview(toast)
        NSLayoutConstraint.activate([
            toast.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            toast.bottomAnchor.constraint(equalTo: bar.topAnchor, constant: -20),
            toast.widthAnchor.constraint(lessThanOrEqualTo: scrollView.widthAnchor, constant: -60)
        ])

        gifPlayer.onFrame = { [weak self] image in
            guard let self, let image else { return }
            self.canvas.image = image
        }
        gifPlayer.loop = true
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: 对外接口

    func show(item: MediaItem) {
        self.item = item
        errorLabel.isHidden = true
        toast.hide(animated: false)
        gifPlayer.stop()
        hasAnimatedImage = false
        fitMode = true

        if let animated = GIFDecoder.decode(url: item.url) {
            hasAnimatedImage = true
            if let first = animated.frames.first {
                imageSize = CGSize(width: first.image.width, height: first.image.height)
            }
            gifPlayer.loop = loopSwitch.isOn
            gifPlayer.load(animated)
        } else if let cgImage = ImageDecoder.stillImage(url: item.url) {
            imageSize = CGSize(width: cgImage.width, height: cgImage.height)
            canvas.image = cgImage
        } else {
            imageSize = .zero
            canvas.image = nil
            errorLabel.isHidden = false
        }

        loopStack.isHidden = !hasAnimatedImage
        sizeLabel.stringValue = imageSize.width > 0
            ? "\(Int(imageSize.width)) × \(Int(imageSize.height))"
            : ""

        zoom = fitZoom()
        updateCanvas()
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        updateZoomUI()

        // 视图布局稳定后再校正一次适应比例
        DispatchQueue.main.async { [weak self] in
            guard let self, self.fitMode else { return }
            self.layoutSubtreeIfNeeded()
            self.zoom = self.fitZoom()
            self.updateCanvas()
            self.scrollView.contentView.scroll(to: .zero)
            self.scrollView.reflectScrolledClipView(self.scrollView.contentView)
            self.updateZoomUI()
        }
    }

    func stopPlayback() {
        gifPlayer.stop()
    }

    func showToast(_ text: String, duration: TimeInterval) {
        toast.show(text, duration: duration)
    }

    func setSidebarHidden(_ hidden: Bool) {
        needsLayout = true
    }

    // MARK: 布局与缩放

    override func layout() {
        super.layout()
        guard imageSize.width > 0, imageSize.height > 0, !isLayingOut else { return }
        let clip = scrollView.contentView
        guard clip.bounds.width > 20, clip.bounds.height > 20 else { return }

        isLayingOut = true
        let oldSize = canvas.frame.size
        let oldOrigin = clip.bounds.origin
        let centerRatioX = oldSize.width > 1 ? (oldOrigin.x + clip.bounds.width / 2) / oldSize.width : 0.5
        let centerRatioY = oldSize.height > 1 ? (oldOrigin.y + clip.bounds.height / 2) / oldSize.height : 0.5

        if fitMode {
            zoom = fitZoom()
        }
        updateCanvas()

        if !fitMode, oldSize.width > 1 {
            let newOrigin = CGPoint(
                x: centerRatioX * canvas.frame.width - clip.bounds.width / 2,
                y: centerRatioY * canvas.frame.height - clip.bounds.height / 2
            )
            scrollView.contentView.scroll(to: clampOrigin(newOrigin))
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
        updateZoomUI()
        isLayingOut = false
    }

    @objc private func clipViewBoundsChanged() {
        updateScrollers()
    }

    private var clipSize: CGSize { scrollView.contentView.bounds.size }

    private func fitZoom() -> CGFloat {
        guard imageSize.width > 0, imageSize.height > 0 else { return 1 }
        let available = clipSize
        guard available.width > 20, available.height > 20 else { return 1 }
        let horizontal = (available.width - 44) / imageSize.width
        let vertical = (available.height - 44) / imageSize.height
        let scale = min(horizontal, vertical)
        return max(minZoom, min(scale, 1))
    }

    private func updateCanvas() {
        // 适应模式下每次都按当前可视区域重算，避免窗口/列表变化后留白或溢出
        if fitMode, imageSize.width > 0 {
            let target = fitZoom()
            if target > 0, abs(target - zoom) > 0.0005 {
                zoom = target
            }
        }
        guard imageSize.width > 0 else {
            canvas.frame = CGRect(origin: .zero, size: clipSize)
            canvas.imageRect = .zero
            return
        }
        let scaled = CGSize(
            width: max(1, (imageSize.width * zoom).rounded()),
            height: max(1, (imageSize.height * zoom).rounded())
        )
        let canvasSize = CGSize(
            width: max(scaled.width, clipSize.width),
            height: max(scaled.height, clipSize.height)
        )
        canvas.frame = CGRect(origin: .zero, size: canvasSize)
        canvas.imageRect = CGRect(
            x: ((canvasSize.width - scaled.width) / 2).rounded(),
            y: ((canvasSize.height - scaled.height) / 2).rounded(),
            width: scaled.width,
            height: scaled.height
        )
        canvas.interpolation = zoom > 1 ? .none : .high
        updateScrollers()
    }

    // MARK: 自绘滚动条

    private func updateScrollers() {
        let clip = clipSize
        let canvasSize = canvas.frame.size
        guard clip.width > 1, clip.height > 1, canvasSize.width > 1 else {
            hScroller.isHidden = true
            vScroller.isHidden = true
            return
        }

        let needH = canvasSize.width > clip.width + 0.5
        let needV = canvasSize.height > clip.height + 0.5
        hScroller.isHidden = !needH
        vScroller.isHidden = !needV

        let origin = scrollView.contentView.bounds.origin
        let barHeight: CGFloat = 56
        let inset: CGFloat = 10
        let thickness: CGFloat = 5

        if needH {
            hScroller.frame = CGRect(
                x: inset,
                y: barHeight + 9,
                width: max(0, bounds.width - inset * 2),
                height: thickness
            )
            hScroller.visibleFraction = clip.width / canvasSize.width
            hScroller.scrollFraction = origin.x / canvasSize.width
        }
        if needV {
            vScroller.frame = CGRect(
                x: bounds.width - inset - thickness,
                y: inset,
                width: thickness,
                height: max(0, bounds.height - barHeight - inset - 10)
            )
            vScroller.visibleFraction = clip.height / canvasSize.height
            vScroller.scrollFraction = origin.y / canvasSize.height
        }
    }

    private func scrollTo(fraction: CGFloat, horizontal: Bool) {
        let canvasSize = canvas.frame.size
        let clip = clipSize
        var origin = scrollView.contentView.bounds.origin
        if horizontal {
            let maxX = max(0, canvasSize.width - clip.width)
            origin.x = min(max(0, fraction * canvasSize.width), maxX)
        } else {
            let maxY = max(0, canvasSize.height - clip.height)
            origin.y = min(max(0, fraction * canvasSize.height), maxY)
        }
        scrollView.contentView.scroll(to: origin)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        updateScrollers()
    }

    private func zoomFactor(forScrollDelta delta: CGFloat) -> CGFloat {
        let clamped = max(-30, min(30, delta))
        return exp(clamped * 0.012)
    }

    private func applyZoom(_ newZoom: CGFloat, anchorInClip: CGPoint?) {
        guard imageSize.width > 0 else { return }
        let clamped = min(max(newZoom, minZoom), maxZoom)
        guard abs(clamped - zoom) > 0.0001 else { return }

        let clip = scrollView.contentView
        let oldImageRect = canvas.imageRect
        let anchor = anchorInClip ?? CGPoint(x: clip.bounds.midX, y: clip.bounds.midY)
        let documentPoint = CGPoint(x: clip.bounds.origin.x + anchor.x, y: clip.bounds.origin.y + anchor.y)

        let fx = oldImageRect.width > 0 ? (documentPoint.x - oldImageRect.minX) / oldImageRect.width : 0.5
        let fy = oldImageRect.height > 0 ? (documentPoint.y - oldImageRect.minY) / oldImageRect.height : 0.5

        zoom = clamped
        updateCanvas()

        let newRect = canvas.imageRect
        let target = CGPoint(
            x: newRect.minX + fx * newRect.width - anchor.x,
            y: newRect.minY + fy * newRect.height - anchor.y
        )
        clip.scroll(to: clampOrigin(target))
        scrollView.reflectScrolledClipView(clip)
        updateZoomUI()
    }

    private func clampOrigin(_ origin: CGPoint) -> CGPoint {
        let maxX = max(0, canvas.frame.width - clipSize.width)
        let maxY = max(0, canvas.frame.height - clipSize.height)
        return CGPoint(x: min(max(0, origin.x), maxX), y: min(max(0, origin.y), maxY))
    }

    private func updateZoomUI() {
        zoomLabel.stringValue = "\(Int((zoom * 100).rounded()))%"
        let t = (log(zoom) - log(minZoom)) / (log(maxZoom) - log(minZoom))
        zoomSlider.value = CGFloat(min(max(t, 0), 1))
        fitButton.isActive = fitMode
        actualSizeButton.isActive = (!fitMode && abs(zoom - 1) < 0.001)
    }

    // MARK: 动作

    func setSidebarVisible(_ visible: Bool) {
        sidebarButton.setSymbol(
            visible ? "sidebar.right" : "sidebar.left",
            tooltip: visible ? "隐藏列表（⌘L）" : "显示列表（⌘L）"
        )
    }

    @objc private func toggleSidebarTapped() { onToggleSidebar?() }

    @objc private func goPrevious() { onRequestStep?(-1) }
    @objc private func goNext() { onRequestStep?(1) }

    @objc func zoomToFit() {
        fitMode = true
        zoom = fitZoom()
        isLayingOut = true
        updateCanvas()
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        isLayingOut = false
        updateZoomUI()
    }

    @objc func zoomToActualSize() {
        fitMode = false
        applyZoom(1, anchorInClip: nil)
    }

    @objc func zoomIn() { zoomStep(1.25) }
    @objc func zoomOut() { zoomStep(1 / 1.25) }

    private func zoomStep(_ factor: CGFloat) {
        fitMode = false
        applyZoom(zoom * factor, anchorInClip: nil)
    }

    private func loopToggled(_ on: Bool) {
        gifPlayer.loop = on
        if on, !gifPlayer.isPlaying {
            gifPlayer.restart()
        }
    }

    @objc private func handleDoubleClick(_ recognizer: NSClickGestureRecognizer) {
        guard imageSize.width > 0 else { return }
        if fitMode {
            fitMode = false
            applyZoom(1, anchorInClip: nil)
        } else {
            zoomToFit()
        }
    }

    // MARK: 自检钩子

    func debugSimulateControlScroll(delta: CGFloat) {
        guard imageSize.width > 0 else { return }
        let pointInClip = NSPoint(x: scrollView.contentView.bounds.midX, y: scrollView.contentView.bounds.midY)
        fitMode = false
        applyZoom(zoom * zoomFactor(forScrollDelta: delta), anchorInClip: pointInClip)
    }

    func debugSetLoop(_ enabled: Bool) {
        loopSwitch.isOn = enabled
        loopToggled(enabled)
    }

    var debugInfo: String {
        let overflowX = canvas.frame.width > clipSize.width + 1
        let overflowY = canvas.frame.height > clipSize.height + 1
        return "zoom=\(String(format: "%.3f", zoom)) fit=\(fitMode) adaptive=\(hasAnimatedImage) image=\(Int(imageSize.width))x\(Int(imageSize.height)) canvas=\(Int(canvas.frame.width))x\(Int(canvas.frame.height)) clip=\(Int(clipSize.width))x\(Int(clipSize.height)) overflowX=\(overflowX) overflowY=\(overflowY) scrollers=\(scrollView.hasHorizontalScroller)/\(scrollView.hasVerticalScroller) gifPlaying=\(gifPlayer.isPlaying) gifFrame=\(gifPlayer.frameIndex) gifLoop=\(gifPlayer.loop) loopSwitchOn=\(loopSwitch.isOn)"
    }
}
