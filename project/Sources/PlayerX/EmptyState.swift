import AppKit

final class EmptyStateView: NSView {
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "PlayerX")
    private let subtitleLabel = NSTextField(labelWithString: "拖入图片、视频或整个文件夹，自动分成两个列表")
    private let openImageButton = PillButton(title: "打开图片…", style: .primary, height: 32, fontSize: 12.5)
    private let openVideoButton = PillButton(title: "打开视频…", style: .secondary, height: 32, fontSize: 12.5)
    private let hintLabel = NSTextField(labelWithString: "JPG · PNG · GIF · HEIC · WebP · MP4 · MOV　支持多层文件夹")
    private let defaultButton = PillButton(title: "设为默认打开方式", style: .ghost, height: 24, fontSize: 11)

    var onOpenImage: (() -> Void)?
    var onOpenVideo: (() -> Void)?
    var onSetDefault: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = PXColor.stage.cgColor

        iconView.image = NSApp.applicationIconImage
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        titleLabel.font = PXFont.semibold(21)
        titleLabel.textColor = PXColor.textPrimary
        titleLabel.alignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        subtitleLabel.font = PXFont.regular(12.5)
        subtitleLabel.textColor = PXColor.textSecondary
        subtitleLabel.alignment = .center
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(subtitleLabel)

        openImageButton.target = self
        openImageButton.action = #selector(openImageTapped)
        openVideoButton.target = self
        openVideoButton.action = #selector(openVideoTapped)

        let buttons = NSStackView(views: [openImageButton, openVideoButton])
        buttons.orientation = .horizontal
        buttons.spacing = 10
        buttons.translatesAutoresizingMaskIntoConstraints = false
        addSubview(buttons)

        hintLabel.font = PXFont.regular(10.5)
        hintLabel.textColor = PXColor.textTertiary
        hintLabel.alignment = .center
        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hintLabel)

        defaultButton.target = self
        defaultButton.action = #selector(setDefaultTapped)
        addSubview(defaultButton)

        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.bottomAnchor.constraint(equalTo: titleLabel.topAnchor, constant: -22),
            iconView.widthAnchor.constraint(equalToConstant: 88),
            iconView.heightAnchor.constraint(equalToConstant: 88),

            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -52),

            subtitleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 10),

            buttons.centerXAnchor.constraint(equalTo: centerXAnchor),
            buttons.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 22),

            hintLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            hintLabel.topAnchor.constraint(equalTo: buttons.bottomAnchor, constant: 18),

            defaultButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            defaultButton.topAnchor.constraint(equalTo: hintLabel.bottomAnchor, constant: 14)
        ])
    }

    func configure(mode: MediaKind) {
        switch mode {
        case .image:
            titleLabel.stringValue = "还没有图片"
        case .video:
            titleLabel.stringValue = "还没有视频"
        }
    }

    @objc private func openImageTapped() { onOpenImage?() }
    @objc private func openVideoTapped() { onOpenVideo?() }
    @objc private func setDefaultTapped() { onSetDefault?() }
}
