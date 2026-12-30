import AppKit

// MARK: - 列表行

final class SidebarRowView: NSTableRowView {
    /// 是否为「正在播放 / 正在查看」的那一行。
    /// 高亮只跟着播放项走，不跟着表格自身的选中状态走，避免出现多行同时高亮。
    var isCurrent = false {
        didSet {
            guard isCurrent != oldValue else { return }
            needsDisplay = true
        }
    }

    private var trackingArea: NSTrackingArea?
    private var isHovered = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        focusRingType = .none
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func drawBackground(in dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 5, dy: 1.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7)
        if isCurrent {
            PXColor.selectionAccent.setFill()
            path.fill()
            PXColor.accent.withAlphaComponent(0.5).setStroke()
            path.lineWidth = 1
            path.stroke()
        } else if isHovered {
            PXColor.hover.setFill()
            path.fill()
        }
    }

    override func drawSelection(in dirtyRect: NSRect) {
        // 选中态由 drawBackground 统一绘制
    }

    override func drawSeparator(in dirtyRect: NSRect) {}

    override var focusRingMaskBounds: NSRect { .zero }

    override func drawFocusRingMask() {}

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
}

// MARK: - 列表表格

/// 列表只是播放队列的展示：方向键留给窗口级快捷键（视频快进 / 图片翻页），
/// 由表格自己处理会造成选中行和播放项不一致，出现「两行都亮着」。
final class PlaylistTableView: NSTableView {
    /// 右键某一行时由列表栏提供菜单（row 为鼠标所在行）
    var menuForRow: ((Int) -> NSMenu?)?

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123, 124, 125, 126: // ← → ↑ ↓
            return
        default:
            super.keyDown(with: event)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        let row = self.row(at: point)
        guard row >= 0, let menu = menuForRow?(row) else { return nil }
        return menu
    }
}

// MARK: - 列表单元格

final class SidebarCell: NSTableCellView {
    private let nameLabel = NSTextField(labelWithString: "")
    private let indexLabel = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)

        nameLabel.font = PXFont.regular(12.5)
        nameLabel.lineBreakMode = .byTruncatingMiddle
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(nameLabel)

        indexLabel.font = PXFont.mono(10)
        indexLabel.alignment = .right
        indexLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(indexLabel)

        NSLayoutConstraint.activate([
            nameLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            nameLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: indexLabel.leadingAnchor, constant: -8),

            indexLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            indexLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            indexLabel.widthAnchor.constraint(equalToConstant: 22)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(item: MediaItem, index: Int, isCurrent: Bool) {
        nameLabel.stringValue = item.name
        nameLabel.font = isCurrent ? PXFont.medium(12.5) : PXFont.regular(12.5)
        nameLabel.textColor = isCurrent ? PXColor.textPrimary : NSColor.white.withAlphaComponent(0.78)
        indexLabel.stringValue = "\(index + 1)"
        indexLabel.textColor = isCurrent ? NSColor.white.withAlphaComponent(0.6) : PXColor.textTertiary
    }
}

// MARK: - 右侧列表栏

final class SidebarView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    private let tabsContainer = NSView()
    private let imageTab: TabButton
    private let videoTab: TabButton
    private let audioTab: TabButton
    private let tableScroll = NSScrollView()
    private let tableView = PlaylistTableView()
    private let emptyLabel = NSTextField(wrappingLabelWithString: "还没有内容\n把文件或文件夹拖进来")
    private let footerLabel = NSTextField(labelWithString: "")

    private var items: [MediaItem] = []
    private var suppressSelectionCallback = false
    private var currentMode: MediaKind = .image
    private var currentRow = 0

    var onModeChange: ((MediaKind) -> Void)?
    var onSelectRow: ((Int) -> Void)?
    var onDropFiles: (([URL]) -> Void)?
    /// 右键菜单：从列表移除（不动文件）
    var onRemoveFromList: ((Int) -> Void)?
    /// 右键菜单：移到废纸篓（文件进系统回收站）
    var onMoveToTrash: ((Int) -> Void)?

    override init(frame frameRect: NSRect) {
        imageTab = TabButton(title: "图片", target: nil, action: nil)
        videoTab = TabButton(title: "视频", target: nil, action: nil)
        audioTab = TabButton(title: "音频", target: nil, action: nil)
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = PXColor.panel.cgColor

        tabsContainer.wantsLayer = true
        tabsContainer.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.05).cgColor
        tabsContainer.layer?.cornerRadius = 9
        tabsContainer.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tabsContainer)

        imageTab.target = self
        imageTab.action = #selector(selectImageTab)
        imageTab.isSelected = true
        videoTab.target = self
        videoTab.action = #selector(selectVideoTab)
        audioTab.target = self
        audioTab.action = #selector(selectAudioTab)
        for tab in [imageTab, videoTab, audioTab] {
            tab.translatesAutoresizingMaskIntoConstraints = false
            tabsContainer.addSubview(tab)
            tab.topAnchor.constraint(equalTo: tabsContainer.topAnchor, constant: 3).isActive = true
            tab.bottomAnchor.constraint(equalTo: tabsContainer.bottomAnchor, constant: -3).isActive = true
        }
        NSLayoutConstraint.activate([
            imageTab.leadingAnchor.constraint(equalTo: tabsContainer.leadingAnchor, constant: 3),
            videoTab.leadingAnchor.constraint(equalTo: imageTab.trailingAnchor),
            audioTab.leadingAnchor.constraint(equalTo: videoTab.trailingAnchor),
            audioTab.trailingAnchor.constraint(equalTo: tabsContainer.trailingAnchor, constant: -3),
            imageTab.widthAnchor.constraint(equalTo: videoTab.widthAnchor),
            videoTab.widthAnchor.constraint(equalTo: audioTab.widthAnchor)
        ])

        tableView.style = .plain
        tableView.headerView = nil
        tableView.rowHeight = 32
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.backgroundColor = .clear
        tableView.selectionHighlightStyle = .none
        tableView.allowsEmptySelection = true
        tableView.allowsMultipleSelection = false
        tableView.focusRingType = .none
        tableView.dataSource = self
        tableView.delegate = self
        tableView.registerForDraggedTypes([.fileURL])
        tableView.menuForRow = { [weak self] row in self?.menu(forRow: row) }

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("main"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)

        tableScroll.documentView = tableView
        tableScroll.hasVerticalScroller = true
        tableScroll.autohidesScrollers = true
        tableScroll.scrollerStyle = .overlay
        tableScroll.drawsBackground = false
        tableScroll.borderType = .noBorder
        tableScroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tableScroll)

        emptyLabel.font = PXFont.regular(11.5)
        emptyLabel.textColor = PXColor.textTertiary
        emptyLabel.alignment = .center
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(emptyLabel)

        footerLabel.font = PXFont.mono(10)
        footerLabel.textColor = PXColor.textTertiary
        footerLabel.alignment = .center
        footerLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(footerLabel)

        NSLayoutConstraint.activate([
            tabsContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            tabsContainer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            tabsContainer.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            tabsContainer.heightAnchor.constraint(equalToConstant: 30),

            tableScroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            tableScroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            tableScroll.topAnchor.constraint(equalTo: tabsContainer.bottomAnchor, constant: 8),
            tableScroll.bottomAnchor.constraint(equalTo: footerLabel.topAnchor, constant: -6),

            emptyLabel.centerXAnchor.constraint(equalTo: tableScroll.centerXAnchor),
            emptyLabel.topAnchor.constraint(equalTo: tableScroll.topAnchor, constant: 56),
            emptyLabel.widthAnchor.constraint(lessThanOrEqualTo: tableScroll.widthAnchor, constant: -24),

            footerLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            footerLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            footerLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])
    }

    // MARK: 对外接口

    func setCounts(images: Int, videos: Int, audios: Int) {
        imageTab.counts = images
        videoTab.counts = videos
        audioTab.counts = audios
    }

    /// 顶部的「图片 / 视频」分栏在窗口坐标系里的范围（窗口拖动条要绕开，否则点不动分栏）
    var topControlRectInWindow: NSRect {
        guard window != nil else { return .zero }
        return tabsContainer.convert(tabsContainer.bounds, to: nil)
    }

    func update(items: [MediaItem], mode: MediaKind, selectedIndex: Int) {
        let needsReload = items != self.items || mode != currentMode
        self.items = items
        self.currentMode = mode
        currentRow = selectedIndex

        imageTab.isSelected = (mode == .image)
        videoTab.isSelected = (mode == .video)
        audioTab.isSelected = (mode == .audio)

        if needsReload {
            tableView.reloadData()
        }
        emptyLabel.stringValue = "还没有\(mode.displayName)\n把文件或文件夹拖进来"
        emptyLabel.isHidden = !items.isEmpty
        footerLabel.stringValue = items.isEmpty ? "" : "\(items.count) 个文件"
        footerLabel.isHidden = items.isEmpty
        select(index: selectedIndex, scroll: true)
    }

    func select(index: Int, scroll: Bool) {
        guard items.indices.contains(index) else {
            suppressSelectionCallback = true
            tableView.deselectAll(nil)
            suppressSelectionCallback = false
            currentRow = -1
            refreshVisibleRows()
            return
        }

        currentRow = index
        let previous = tableView.selectedRow
        suppressSelectionCallback = true
        if previous != index {
            tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        }
        suppressSelectionCallback = false
        if scroll {
            tableView.scrollRowToVisible(index)
        }
        // 高亮由 currentRow 决定，重绘所有可见行确保不会留下旧高亮
        refreshVisibleRows()
    }

    private func refreshVisibleRows() {
        guard !items.isEmpty else { return }
        let visible = tableView.rows(in: tableView.visibleRect)
        guard visible.length > 0 else { return }
        let range = visible.location..<(visible.location + visible.length)
        // 先直接修正已有行视图，再按需重建，确保高亮始终只有一行
        for row in range {
            (tableView.rowView(atRow: row, makeIfNecessary: false) as? SidebarRowView)?.isCurrent = (row == currentRow)
        }
        tableView.reloadData(
            forRowIndexes: IndexSet(integersIn: range),
            columnIndexes: IndexSet(integer: 0)
        )
    }

    // MARK: 右键菜单

    private func menu(forRow row: Int) -> NSMenu? {
        guard items.indices.contains(row) else { return nil }

        let menu = NSMenu()
        // 第一行是不可点的文件名，避免右键目标含糊
        let header = NSMenuItem(title: items[row].name, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        let removeItem = NSMenuItem(title: "移除列表", action: #selector(menuRemoveFromList(_:)), keyEquivalent: "")
        removeItem.target = self
        removeItem.representedObject = row
        menu.addItem(removeItem)

        let trashItem = NSMenuItem(title: "移到垃圾篓", action: #selector(menuMoveToTrash(_:)), keyEquivalent: "")
        trashItem.target = self
        trashItem.representedObject = row
        menu.addItem(trashItem)

        return menu
    }

    @objc private func menuRemoveFromList(_ sender: NSMenuItem) {
        guard let row = sender.representedObject as? Int else { return }
        onRemoveFromList?(row)
    }

    @objc private func menuMoveToTrash(_ sender: NSMenuItem) {
        guard let row = sender.representedObject as? Int else { return }
        onMoveToTrash?(row)
    }

    // MARK: 动作

    @objc private func selectImageTab() {
        guard currentMode != .image else { return }
        currentMode = .image
        imageTab.isSelected = true
        videoTab.isSelected = false
        audioTab.isSelected = false
        onModeChange?(.image)
    }

    @objc private func selectVideoTab() {
        guard currentMode != .video else { return }
        currentMode = .video
        imageTab.isSelected = false
        videoTab.isSelected = true
        audioTab.isSelected = false
        onModeChange?(.video)
    }

    @objc private func selectAudioTab() {
        guard currentMode != .audio else { return }
        currentMode = .audio
        imageTab.isSelected = false
        videoTab.isSelected = false
        audioTab.isSelected = true
        onModeChange?(.audio)
    }

    // MARK: 表格

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard items.indices.contains(row) else { return nil }
        let identifier = NSUserInterfaceItemIdentifier("SidebarCell")
        let cell: SidebarCell
        if let reused = tableView.makeView(withIdentifier: identifier, owner: self) as? SidebarCell {
            cell = reused
        } else {
            cell = SidebarCell(frame: .zero)
            cell.identifier = identifier
        }
        cell.configure(item: items[row], index: row, isCurrent: row == currentRow)
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let rowView = SidebarRowView()
        rowView.isCurrent = (row == currentRow)
        return rowView
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = tableView.selectedRow
        guard !suppressSelectionCallback else { return }
        guard row >= 0, row != currentRow else { return }
        currentRow = row
        refreshVisibleRows()
        onSelectRow?(row)
    }

    // MARK: 自检钩子（右键菜单）

    /// 构造一次真实的右键点击，走 PlaylistTableView.menu(for:)，返回菜单项标题
    func debugRightClickMenu(row: Int) -> String {
        guard let menu = debugMenu(forRow: row) else { return "nil" }
        return menu.items.map { $0.isSeparatorItem ? "---" : $0.title }.joined(separator: " | ")
    }

    /// 点菜单里的第 index 项（分隔线也占位）
    func debugPerformContextMenu(row: Int, index: Int) -> Bool {
        guard let menu = debugMenu(forRow: row), menu.items.indices.contains(index) else { return false }
        let item = menu.items[index]
        guard !item.isSeparatorItem, item.target != nil else { return false }
        menu.performActionForItem(at: index)
        return true
    }

    private func debugMenu(forRow row: Int) -> NSMenu? {
        guard items.indices.contains(row), tableView.numberOfRows > row else { return nil }
        let rowRect = tableView.rect(ofRow: row)
        let point = NSPoint(x: rowRect.midX, y: rowRect.midY)
        let inWindow = tableView.convert(point, to: nil)
        guard let event = NSEvent.mouseEvent(
            with: .rightMouseDown,
            location: inWindow,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window?.windowNumber ?? 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        ) else { return nil }
        return tableView.menu(for: event)
    }

    /// 自检用：确认表格里只有一行被算作「当前项」
    var debugSelectionInfo: String {        var highlighted = 0
        for row in 0..<tableView.numberOfRows {
            if let rowView = tableView.rowView(atRow: row, makeIfNecessary: false) as? SidebarRowView,
               rowView.isCurrent {
                highlighted += 1
            }
        }
        let rows = Array(tableView.selectedRowIndexes).map(String.init).joined(separator: ",")
        return "currentRow=\(currentRow) selectedRows=[\(rows)] selectedCount=\(tableView.selectedRowIndexes.count) highlightedRows=\(highlighted)"
    }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation dropOperation: NSTableView.DropOperation) -> NSDragOperation {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        return urls.isEmpty ? [] : .copy
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        guard let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL], !urls.isEmpty else { return false }
        onDropFiles?(urls)
        return true
    }
}
