import AppKit

// MARK: - 配色 / 字体

enum PXColor {
    static let stage = NSColor(srgbRed: 0.043, green: 0.047, blue: 0.055, alpha: 1)
    static let panel = NSColor(srgbRed: 0.082, green: 0.086, blue: 0.098, alpha: 1)
    static let panelRaised = NSColor(srgbRed: 0.121, green: 0.125, blue: 0.141, alpha: 1)
    static let windowBase = NSColor(srgbRed: 0.063, green: 0.067, blue: 0.078, alpha: 1)

    static let stroke = NSColor.white.withAlphaComponent(0.07)
    static let strokeStrong = NSColor.white.withAlphaComponent(0.13)

    static let textPrimary = NSColor.white.withAlphaComponent(0.95)
    static let textSecondary = NSColor.white.withAlphaComponent(0.56)
    static let textTertiary = NSColor.white.withAlphaComponent(0.32)

    static let accent = NSColor(srgbRed: 0.44, green: 0.42, blue: 1.0, alpha: 1)
    static let accentDim = NSColor(srgbRed: 0.47, green: 0.45, blue: 1.0, alpha: 0.24)
    static let hover = NSColor.white.withAlphaComponent(0.07)
    static let pressed = NSColor.white.withAlphaComponent(0.12)
    static let selection = NSColor.white.withAlphaComponent(0.10)

    /// 选中项：浅紫底 + 白色文字
    static let selectionAccent = NSColor(srgbRed: 0.44, green: 0.42, blue: 1.0, alpha: 0.26)
}

enum PXFont {
    static func regular(_ size: CGFloat) -> NSFont { .systemFont(ofSize: size, weight: .regular) }
    static func medium(_ size: CGFloat) -> NSFont { .systemFont(ofSize: size, weight: .medium) }
    static func semibold(_ size: CGFloat) -> NSFont { .systemFont(ofSize: size, weight: .semibold) }
    static func mono(_ size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        .monospacedDigitSystemFont(ofSize: size, weight: weight)
    }
}

// MARK: - 细分隔线

final class Hairline: NSView {
    enum Axis { case horizontal, vertical }

    private let axis: Axis

    init(axis: Axis = .horizontal, color: NSColor = PXColor.stroke) {
        self.axis = axis
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = color.cgColor
        translatesAutoresizingMaskIntoConstraints = false
        if axis == .horizontal {
            heightAnchor.constraint(equalToConstant: 1).isActive = true
        } else {
            widthAnchor.constraint(equalToConstant: 1).isActive = true
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize {
        axis == .horizontal ? NSSize(width: NSView.noIntrinsicMetric, height: 1)
                            : NSSize(width: 1, height: NSView.noIntrinsicMetric)
    }
}

// MARK: - 悬停基类

class HoverButton: NSButton {
    private var trackingArea: NSTrackingArea?
    private(set) var isHovered = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        translatesAutoresizingMaskIntoConstraints = false
        focusRingType = .none
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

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
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
    }

    override var isHighlighted: Bool {
        didSet { needsDisplay = true }
    }
}

// MARK: - 胶囊按钮

final class PillButton: HoverButton {
    enum Style {
        case primary      // 强调色实心
        case secondary    // 半透明白底
        case ghost        // 只有文字
        case toggle       // 选中态用强调色淡底
    }

    var style: Style = .secondary {
        didSet { needsDisplay = true; invalidateIntrinsicContentSize() }
    }

    var isActive = false {
        didSet { needsDisplay = true }
    }

    private let contentInsets = NSSize(width: 12, height: 0)
    private let buttonHeight: CGFloat
    private let textSize: CGFloat

    init(title: String, style: Style = .secondary, height: CGFloat = 26, fontSize: CGFloat = 11.5, target: AnyObject? = nil, action: Selector? = nil) {
        buttonHeight = height
        textSize = fontSize
        super.init(frame: .zero)
        self.title = title
        self.style = style
        self.target = target
        self.action = action
        self.toolTip = title
        heightAnchor.constraint(equalToConstant: height).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var textFont: NSFont { PXFont.medium(textSize) }

    private var textColor: NSColor {
        switch style {
        case .primary: return .white
        case .secondary, .ghost: return isActive ? .white : PXColor.textPrimary
        case .toggle: return isActive ? .white : PXColor.textSecondary
        }
    }

    override var intrinsicContentSize: NSSize {
        let width = (title as NSString).size(withAttributes: [.font: textFont]).width
        return NSSize(width: ceil(width) + contentInsets.width * 2, height: buttonHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let radius = rect.height / 2
        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

        switch style {
        case .primary:
            PXColor.accent.withAlphaComponent(isHighlighted ? 0.85 : 1).setFill()
            path.fill()
        case .secondary:
            (isHighlighted ? PXColor.pressed : (isHovered ? PXColor.pressed : PXColor.hover)).setFill()
            path.fill()
            PXColor.strokeStrong.setStroke()
            path.lineWidth = 1
            path.stroke()
        case .ghost:
            if isHovered || isHighlighted {
                (isHighlighted ? PXColor.pressed : PXColor.hover).setFill()
                path.fill()
            }
        case .toggle:
            if isActive {
                PXColor.selectionAccent.setFill()
                path.fill()
                PXColor.accent.withAlphaComponent(0.55).setStroke()
                path.lineWidth = 1
                path.stroke()
            } else if isHovered || isHighlighted {
                PXColor.hover.setFill()
                path.fill()
            }
        }

        let attributes: [NSAttributedString.Key: Any] = [
            .font: textFont,
            .foregroundColor: textColor
        ]
        let size = (title as NSString).size(withAttributes: attributes)
        let textRect = NSRect(
            x: (bounds.width - size.width) / 2,
            y: (bounds.height - size.height) / 2 - 0.5,
            width: size.width,
            height: size.height
        )
        (title as NSString).draw(in: textRect, withAttributes: attributes)
    }
}

// MARK: - 圆形图标按钮

final class CircleButton: HoverButton {
    private let diameter: CGFloat
    private var symbolName: String

    init(symbol: String, tooltip: String, diameter: CGFloat = 28, target: AnyObject?, action: Selector?) {
        self.diameter = diameter
        self.symbolName = symbol
        super.init(frame: .zero)
        self.toolTip = tooltip
        self.target = target
        self.action = action
        contentTintColor = PXColor.textPrimary
        widthAnchor.constraint(equalToConstant: diameter).isActive = true
        heightAnchor.constraint(equalToConstant: diameter).isActive = true
        updateSymbol()
    }

    func setSymbol(_ name: String, tooltip: String? = nil) {
        guard name != symbolName else { return }
        symbolName = name
        if let tooltip { self.toolTip = tooltip }
        updateSymbol()
    }

    private func updateSymbol() {
        let configuration = NSImage.SymbolConfiguration(pointSize: diameter * 0.5, weight: .semibold)
        guard let base = NSImage(systemSymbolName: symbolName, accessibilityDescription: toolTip)?
            .withSymbolConfiguration(configuration) else {
            image = nil
            return
        }
        let tinted = base.tinted(with: PXColor.textPrimary)
        tinted.isTemplate = false
        image = tinted
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        if isHovered || isHighlighted {
            // 用短边内接圆：按钮的 frame 比对齐区高一点（AppKit 会给上下留边），直接画 bounds 会成椭圆
            let side = min(bounds.width, bounds.height)
            let circleRect = NSRect(
                x: bounds.midX - side / 2,
                y: bounds.midY - side / 2,
                width: side,
                height: side
            ).insetBy(dx: 0.5, dy: 0.5)
            (isHighlighted ? PXColor.pressed : PXColor.hover).setFill()
            NSBezierPath(ovalIn: circleRect).fill()
        }
        super.draw(dirtyRect)
    }
}

extension NSImage {
    /// 把模板图标染成指定颜色，避免依赖按钮自身的 tint 渲染
    func tinted(with color: NSColor) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        draw(in: NSRect(origin: .zero, size: size))
        color.set()
        NSRect(origin: .zero, size: size).fill(using: .sourceAtop)
        image.unlockFocus()
        return image
    }
}

// MARK: - 自定义滑杆

final class PXSlider: NSView {
    var value: CGFloat = 0 {
        didSet {
            guard !isDragging else { return }
            needsDisplay = true
        }
    }

    var onChanged: ((CGFloat) -> Void)?
    var didEndDragging: (() -> Void)?
    /// 鼠标在滑杆上的位置（0~1）；移出时为 nil
    var onHoverLocation: ((CGFloat?) -> Void)?

    private var isDragging = false
    private var trackingArea: NSTrackingArea?
    private var isHovered = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 20).isActive = true
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: 130, height: 20) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
        reportHover(with: event)
    }

    override func mouseMoved(with event: NSEvent) {
        reportHover(with: event)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
        onHoverLocation?(nil)
    }

    private func reportHover(with event: NSEvent) {
        guard let onHoverLocation else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.width > 0 else { return }
        onHoverLocation(min(max(point.x / bounds.width, 0), 1))
    }

    override func draw(_ dirtyRect: NSRect) {
        let clamped = min(max(value, 0), 1)
        let active = isHovered || isDragging
        let trackHeight: CGFloat = active ? 4 : 3
        let trackRect = NSRect(
            x: 0,
            y: (bounds.height - trackHeight) / 2,
            width: bounds.width,
            height: trackHeight
        )
        let track = NSBezierPath(roundedRect: trackRect, xRadius: trackHeight / 2, yRadius: trackHeight / 2)
        NSColor.white.withAlphaComponent(0.14).setFill()
        track.fill()

        let filledWidth = max(0, clamped * bounds.width)
        if filledWidth > 0.5 {
            let fillRect = NSRect(x: 0, y: trackRect.minY, width: filledWidth, height: trackHeight)
            let fill = NSBezierPath(roundedRect: fillRect, xRadius: trackHeight / 2, yRadius: trackHeight / 2)
            PXColor.accent.setFill()
            fill.fill()
        }

        let knobRadius: CGFloat = active ? 6 : 5
        let knobCenter = NSPoint(
            x: min(max(filledWidth, knobRadius), bounds.width - knobRadius),
            y: bounds.midY
        )
        let knobRect = NSRect(
            x: knobCenter.x - knobRadius,
            y: knobCenter.y - knobRadius,
            width: knobRadius * 2,
            height: knobRadius * 2
        )

        let context = NSGraphicsContext.current?.cgContext
        context?.saveGState()
        context?.setShadow(offset: CGSize(width: 0, height: -1), blur: 4, color: NSColor.black.withAlphaComponent(0.5).cgColor)
        NSColor.white.setFill()
        NSBezierPath(ovalIn: knobRect).fill()
        context?.restoreGState()

        if isDragging {
            PXColor.accent.withAlphaComponent(0.35).setStroke()
            let ring = NSBezierPath(ovalIn: knobRect.insetBy(dx: -3, dy: -3))
            ring.lineWidth = 2
            ring.stroke()
        }
    }

    override func mouseDown(with event: NSEvent) {
        isDragging = true
        updateValue(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        updateValue(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        isDragging = false
        needsDisplay = true
        didEndDragging?()
    }

    private func updateValue(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.width > 0 else { return }
        let newValue = min(max(point.x / bounds.width, 0), 1)
        value = newValue
        needsDisplay = true
        onHoverLocation?(newValue)
        onChanged?(newValue)
    }
}

// MARK: - 分页标签

final class TabButton: HoverButton {
    var isSelected = false {
        didSet { needsDisplay = true }
    }

    var counts: Int = 0 {
        didSet { needsDisplay = true }
    }

    private let baseTitle: String

    init(title: String, target: AnyObject?, action: Selector?) {
        baseTitle = title
        super.init(frame: .zero)
        self.title = title
        self.target = target
        self.action = action
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0, dy: 0)
        let radius: CGFloat = 7
        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

        if isSelected {
            PXColor.accent.withAlphaComponent(0.92).setFill()
            path.fill()
        } else if isHovered || isHighlighted {
            PXColor.hover.setFill()
            path.fill()
        }

        let text = counts > 0 ? "\(baseTitle) \(counts)" : baseTitle
        let attributes: [NSAttributedString.Key: Any] = [
            .font: PXFont.medium(11.5),
            .foregroundColor: isSelected ? NSColor.white : PXColor.textSecondary
        ]
        let size = (text as NSString).size(withAttributes: attributes)
        text.draw(
            in: NSRect(
                x: (bounds.width - size.width) / 2,
                y: (bounds.height - size.height) / 2 - 0.5,
                width: size.width,
                height: size.height
            ),
            withAttributes: attributes
        )
    }
}
