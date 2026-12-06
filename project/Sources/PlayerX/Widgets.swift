import AppKit

// MARK: - 轻量浮动提示（3 秒提示语、倍速 HUD 通用）

final class FlashLabel: NSView {
    private let background = NSView()
    private let textLabel = NSTextField(labelWithString: "")
    private var token = 0

    init(fontSize: CGFloat = 12.5, weight: NSFont.Weight = .medium) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true

        background.wantsLayer = true
        background.layer?.backgroundColor = PXColor.panelRaised.withAlphaComponent(0.96).cgColor
        background.layer?.cornerRadius = 13
        background.layer?.borderWidth = 1
        background.layer?.borderColor = PXColor.strokeStrong.cgColor
        background.translatesAutoresizingMaskIntoConstraints = false
        addSubview(background)

        textLabel.font = .systemFont(ofSize: fontSize, weight: weight)
        textLabel.textColor = PXColor.textPrimary
        textLabel.alignment = .center
        textLabel.lineBreakMode = .byTruncatingTail
        textLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(textLabel)

        NSLayoutConstraint.activate([
            background.leadingAnchor.constraint(equalTo: leadingAnchor),
            background.trailingAnchor.constraint(equalTo: trailingAnchor),
            background.topAnchor.constraint(equalTo: topAnchor),
            background.bottomAnchor.constraint(equalTo: bottomAnchor),
            textLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            textLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            textLabel.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            textLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])

        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.45
        layer?.shadowRadius = 16
        layer?.shadowOffset = CGSize(width: 0, height: -4)

        alphaValue = 0
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(_ text: String, duration: TimeInterval = 2.0) {
        token += 1
        let current = token
        textLabel.stringValue = text
        isHidden = false
        alphaValue = 1

        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self, self.token == current else { return }
            self.hide(animated: false)
        }
    }

    func hide(animated: Bool = true) {
        token += 1
        alphaValue = 0
        isHidden = true
    }
}

// MARK: - 顶部窗口拖动条

/// 铺在窗口顶部的一条透明区域：只有在这里按下鼠标才移动窗口，
/// 内容区拖进度条 / 音量、点画面都不会再把窗口带走。
final class WindowDragStrip: NSView {
    /// 返回 true 的点不拦截（交给下面的真实控件），坐标为窗口坐标
    var shouldPassThrough: ((NSPoint) -> Bool)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var mouseDownCanMoveWindow: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard bounds.contains(local) else { return nil }
        if let shouldPassThrough, shouldPassThrough(convert(local, to: nil)) {
            return nil
        }
        return self
    }

    override func mouseDown(with event: NSEvent) {
        // 双击顶部按 macOS 惯例缩放窗口
        if event.clickCount == 2 {
            window?.zoom(nil)
            return
        }
        window?.performDrag(with: event)
    }
}

// MARK: - 接收文件拖放的根视图

final class RootView: NSView {
    var onDropFiles: (([URL]) -> Void)?
    private var isHighlighted = false
    private var dragWorkItem: DispatchWorkItem?
    private let highlightView = NSView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
        wantsLayer = true

        highlightView.wantsLayer = true
        highlightView.layer?.cornerRadius = 12
        highlightView.layer?.borderWidth = 2
        highlightView.layer?.borderColor = PXColor.accent.withAlphaComponent(0.9).cgColor
        highlightView.layer?.backgroundColor = PXColor.accent.withAlphaComponent(0.08).cgColor
        highlightView.isHidden = true
        addSubview(highlightView)
    }

    override func layout() {
        super.layout()
        highlightView.frame = bounds.insetBy(dx: 4, dy: 4)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func fileURLs(from info: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let objects = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [NSURL] ?? []
        return objects.map { $0 as URL }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let urls = fileURLs(from: sender)
        guard !urls.isEmpty else { return [] }
        setHighlight(true)
        let workItem = DispatchWorkItem { [weak self] in self?.setHighlight(false) }
        dragWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: workItem)
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileURLs(from: sender).isEmpty ? [] : .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        setHighlight(false)
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        !fileURLs(from: sender).isEmpty
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        setHighlight(false)
        let urls = fileURLs(from: sender)
        guard !urls.isEmpty else { return false }
        onDropFiles?(urls)
        return true
    }

    private func setHighlight(_ on: Bool) {
        dragWorkItem?.cancel()
        dragWorkItem = nil
        guard isHighlighted != on else { return }
        isHighlighted = on
        if on {
            addSubview(highlightView, positioned: .above, relativeTo: nil)
            highlightView.frame = bounds.insetBy(dx: 4, dy: 4)
        }
        highlightView.isHidden = !on
    }
}
