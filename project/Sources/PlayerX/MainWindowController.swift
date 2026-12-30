import AppKit
import UniformTypeIdentifiers

final class MainWindowController: NSWindowController {
    // 数据
    private var images: [MediaItem] = []
    private var videos: [MediaItem] = []
    private var audios: [MediaItem] = []
    private var mode: MediaKind = .image
    private var imageIndex = 0
    private var videoIndex = 0
    private var audioIndex = 0

    // 播放顺序
    private var playbackMode: PlaybackMode = .defaultValue
    /// 当前视频已经播完的遍数 / 按当前模式总共该播几遍（循环两次 = 2）
    private var playsDone = 0
    private var totalPlays = 1

    // 界面
    private let root = RootView()
    private let sidebar = SidebarView()
    private let sidebarSeparator = Hairline(axis: .vertical)
    private let contentContainer = NSView()
    private let imageViewer = ImageViewerView()
    private let videoViewer = VideoPlayerView()
    private let emptyState = EmptyStateView()
    private let toast = FlashLabel()
    private let dragStrip = WindowDragStrip()

    private var sidebarWidth: NSLayoutConstraint!
    private var sidebarVisible = true
    private var isCheckingUpdates = false
    private var isDownloadingUpdate = false
    private let updateDownloader = UpdateDownloader()

    // MARK: 初始化

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1240, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "PlayerX"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = PXColor.windowBase
        window.minSize = NSSize(width: 1020, height: 640)
        // 不再整窗拖动：只有顶部那条区域可以移动窗口，避免拖进度条 / 音量时把窗口带走
        window.isMovableByWindowBackground = false
        window.isRestorable = false
        window.tabbingMode = .disallowed
        window.center()
        self.init(window: window)
        buildUI()
    }

    private func buildUI() {
        guard let window else { return }
        window.contentView = root
        root.onDropFiles = { [weak self] urls in self?.handleDrop(urls) }
        root.wantsLayer = true
        root.layer?.backgroundColor = PXColor.windowBase.cgColor

        // 右侧列表
        sidebar.translatesAutoresizingMaskIntoConstraints = false
        sidebar.onModeChange = { [weak self] mode in self?.switchMode(to: mode) }
        sidebar.onSelectRow = { [weak self] row in self?.selectRow(row) }
        sidebar.onDropFiles = { [weak self] urls in self?.handleDrop(urls) }
        sidebar.onRemoveFromList = { [weak self] row in self?.removeRowFromList(row) }
        sidebar.onMoveToTrash = { [weak self] row in self?.trashRow(row) }
        root.addSubview(sidebar)

        root.addSubview(sidebarSeparator)

        // 内容区
        contentContainer.wantsLayer = true
        contentContainer.layer?.backgroundColor = PXColor.stage.cgColor
        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(contentContainer)

        for view in [imageViewer, videoViewer, emptyState] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            contentContainer.addSubview(view)
            NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
                view.topAnchor.constraint(equalTo: contentContainer.topAnchor),
                view.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor)
            ])
        }
        videoViewer.isHidden = true

        emptyState.onOpenImage = { [weak self] in self?.openImagePanel() }
        emptyState.onOpenVideo = { [weak self] in self?.openVideoPanel() }
        emptyState.onOpenAudio = { [weak self] in self?.openAudioPanel() }
        emptyState.onSetDefault = { [weak self] in self?.setAsDefaultHandler() }
        emptyState.onCheckUpdate = { [weak self] in self?.checkForUpdatesAction() }

        imageViewer.onRequestStep = { [weak self] delta in self?.step(delta) }
        videoViewer.onRequestStep = { [weak self] delta in self?.step(delta) }
        imageViewer.onToggleSidebar = { [weak self] in self?.toggleSidebarAction() }
        videoViewer.onToggleSidebar = { [weak self] in self?.toggleSidebarAction() }
        videoViewer.onPlaybackEnded = { [weak self] in self?.handleVideoEnded() }
        videoViewer.onChangePlaybackMode = { [weak self] mode in self?.applyPlaybackMode(mode) }
        videoViewer.setPlaybackMode(playbackMode)

        contentContainer.addSubview(toast)
        NSLayoutConstraint.activate([
            toast.centerXAnchor.constraint(equalTo: contentContainer.centerXAnchor),
            toast.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor, constant: -76),
            toast.widthAnchor.constraint(lessThanOrEqualTo: contentContainer.widthAnchor, constant: -60)
        ])

        sidebarWidth = sidebar.widthAnchor.constraint(equalToConstant: 272)

        NSLayoutConstraint.activate([
            sidebar.topAnchor.constraint(equalTo: root.topAnchor),
            sidebar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            sidebar.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            sidebarWidth,

            sidebarSeparator.trailingAnchor.constraint(equalTo: sidebar.leadingAnchor),
            sidebarSeparator.topAnchor.constraint(equalTo: sidebar.topAnchor),
            sidebarSeparator.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor),

            contentContainer.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: sidebar.leadingAnchor),
            contentContainer.topAnchor.constraint(equalTo: root.topAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])

        // 顶部拖动条：只有按住这一条才移动窗口；列表顶部的「图片 / 视频」分栏要让开，照常点击
        dragStrip.translatesAutoresizingMaskIntoConstraints = false
        dragStrip.shouldPassThrough = { [weak self] pointInWindow in
            guard let self, !self.sidebar.isHidden else { return false }
            return self.sidebar.topControlRectInWindow.contains(pointInWindow)
        }
        root.addSubview(dragStrip)
        NSLayoutConstraint.activate([
            dragStrip.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            dragStrip.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            dragStrip.topAnchor.constraint(equalTo: root.topAnchor),
            dragStrip.heightAnchor.constraint(equalToConstant: 32)
        ])

        updateSidebar()
        renderCurrentItem()
    }

    // MARK: 状态

    private var currentList: [MediaItem] {
        switch mode {
        case .image: return images
        case .video: return videos
        case .audio: return audios
        }
    }

    private var currentIndex: Int {
        get {
            switch mode {
            case .image: return imageIndex
            case .video: return videoIndex
            case .audio: return audioIndex
            }
        }
        set {
            switch mode {
            case .image: imageIndex = newValue
            case .video: videoIndex = newValue
            case .audio: audioIndex = newValue
            }
        }
    }

    // MARK: 打开

    @objc func openImagePanel() { presentPanel(for: .image) }
    @objc func openVideoPanel() { presentPanel(for: .video) }
    @objc func openAudioPanel() { presentPanel(for: .audio) }

    private var debugAutoCancelPanelDelay: TimeInterval?

    /// 自检：打开面板后自动取消，用来验证系统写了什么、关掉有没有清
    func debugOpenPanelAutoCancel(after seconds: TimeInterval) {
        debugAutoCancelPanelDelay = seconds
        presentPanel(for: .video)
    }

    private func presentPanel(for kind: MediaKind) {
        let panel = NSOpenPanel()
        panel.title = kind.openPanelTitle
        panel.prompt = "打开"
        switch kind {
        case .image:
            panel.message = "选择图片，或选择包含图片的文件夹"
            panel.allowedContentTypes = [.image]
        case .video:
            panel.message = "选择视频，或选择包含视频的文件夹"
            panel.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie]
        case .audio:
            panel.message = "选择音频，或选择包含音频的文件夹"
            panel.allowedContentTypes = [.mp3, .wav]
        }
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.resolvesAliases = true

        guard let window else { return }
        if let delay = debugAutoCancelPanelDelay {
            debugAutoCancelPanelDelay = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                panel.cancel(nil)
            }
        }
        panel.beginSheetModal(for: window) { [weak self] response in
            if response == .OK, let self {
                self.openSelection(panel.urls, requested: kind)
            }
            // 面板会把“上次打开的目录”写进偏好，关掉就清掉，不留在磁盘上
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                AppPrivacy.wipeDefaults()
            }
        }
    }

    private func openSelection(_ urls: [URL], requested kind: MediaKind) {
        let items = buildItems(from: urls, only: kind)
        guard !items.isEmpty else {
            toast.show("没有找到可打开的\(kind.displayName)", duration: 2.0)
            return
        }
        install(items, preferredURL: urls.first(where: { !isDirectory($0) }), replace: true)
    }

    /// Finder / 打开方式 传入的路径
    func openExternal(_ urls: [URL]) {
        let items = buildItems(from: urls, only: nil)
        guard !items.isEmpty else {
            toast.show("没有找到可显示的文件", duration: 2.0)
            return
        }
        install(items, preferredURL: urls.first(where: { !isDirectory($0) }), replace: true)
    }

    /// 把用户选中的路径展开成媒体列表：文件夹递归扫描，单个文件带上同目录的同类文件
    private func buildItems(from urls: [URL], only kind: MediaKind?) -> [MediaItem] {
        let files = urls.filter { !isDirectory($0) }
        let folders = urls.filter { isDirectory($0) }

        var items: [MediaItem] = []
        for folder in folders {
            // 选择整个文件夹时，图片与视频都收进来，交给两个列表分别展示
            items.append(contentsOf: MediaScanner.recursiveItems(in: folder))
        }

        if files.count == 1 && folders.isEmpty {
            let file = files[0]
            let targetKind = kind ?? MediaScanner.kind(for: file)
            items = MediaScanner.siblings(of: file, kind: targetKind)
            if !items.contains(where: { $0.url.standardizedFileURL == file.standardizedFileURL }) {
                items.append(MediaItem(url: file, kind: targetKind))
            }
        } else {
            for file in files {
                let fileKind = MediaScanner.kind(for: file)
                if let kind, fileKind != kind { continue }
                items.append(MediaItem(url: file, kind: fileKind))
            }
        }
        return items
    }

    private func handleDrop(_ urls: [URL]) {
        let items = MediaScanner.collectDeep(from: urls)
        guard !items.isEmpty else {
            toast.show("没有找到可显示的文件", duration: 2.0)
            return
        }
        let before = images.count + videos.count + audios.count
        install(items, preferredURL: urls.first(where: { !isDirectory($0) }), replace: false)
        let added = images.count + videos.count + audios.count - before
        let imageCount = items.filter { $0.kind == .image }.count
        let videoCount = items.filter { $0.kind == .video }.count
        let audioCount = items.filter { $0.kind == .audio }.count
        var parts: [String] = []
        if imageCount > 0 { parts.append("\(imageCount) 张图片") }
        if videoCount > 0 { parts.append("\(videoCount) 个视频") }
        if audioCount > 0 { parts.append("\(audioCount) 首音频") }
        let message = added > 0 ? "已添加 " + parts.joined(separator: "、") : "这些文件已经在列表中了"
        toast.show(message, duration: 2.0)
    }

    /// 合并到两个列表
    private func install(_ items: [MediaItem], preferredURL: URL?, replace: Bool) {
        let previousURL: URL? = currentList.indices.contains(currentIndex)
            ? currentList[currentIndex].url.standardizedFileURL
            : nil

        if replace {
            images = []
            videos = []
            audios = []
        }
        var seen = Set(
            images.map { $0.url.standardizedFileURL }
                + videos.map { $0.url.standardizedFileURL }
                + audios.map { $0.url.standardizedFileURL }
        )
        for item in items {
            let key = item.url.standardizedFileURL
            if seen.contains(key) { continue }
            seen.insert(key)
            switch item.kind {
            case .image:
                images.append(item)
            case .video:
                videos.append(item)
            case .audio:
                audios.append(item)
            }
        }

        // 列表始终按文件名排序（同名时再按完整路径），保证顺序稳定可预期
        images = MediaScanner.sortedByName(images)
        videos = MediaScanner.sortedByName(videos)
        audios = MediaScanner.sortedByName(audios)

        var targetMode: MediaKind = mode
        if let preferredURL {
            let kind = MediaScanner.kind(for: preferredURL)
            if kind == .image && !images.isEmpty { targetMode = .image }
            if kind == .video && !videos.isEmpty { targetMode = .video }
            if kind == .audio && !audios.isEmpty { targetMode = .audio }
        }
        if list(for: targetMode).isEmpty {
            if !images.isEmpty {
                targetMode = .image
            } else if !videos.isEmpty {
                targetMode = .video
            } else if !audios.isEmpty {
                targetMode = .audio
            }
        }
        mode = targetMode

        // 优先定位到指定的文件；否则留在原来正在看的那个上（追加文件时不会跳走）
        let anchor = preferredURL?.standardizedFileURL ?? (replace ? nil : previousURL)
        let list = currentList
        if let anchor, let index = list.firstIndex(where: { $0.url.standardizedFileURL == anchor }) {
            currentIndex = index
        } else {
            currentIndex = 0
        }

        if mode.isPlayable { imageViewer.stopPlayback() } else { videoViewer.pause() }
        updateSidebar()
        renderCurrentItem()
    }

    // MARK: 展示

    private func list(for kind: MediaKind) -> [MediaItem] {
        switch kind {
        case .image: return images
        case .video: return videos
        case .audio: return audios
        }
    }

    private func updateSidebar() {
        sidebar.setCounts(images: images.count, videos: videos.count, audios: audios.count)
        sidebar.update(items: currentList, mode: mode, selectedIndex: currentIndex)
    }

    private func renderCurrentItem() {
        let list = currentList

        guard !list.isEmpty else {
            imageViewer.isHidden = true
            videoViewer.isHidden = true
            emptyState.isHidden = false
            emptyState.configure(mode: mode)
            imageViewer.stopPlayback()
            videoViewer.pause()
            return
        }

        if !(0..<list.count).contains(currentIndex) { currentIndex = 0 }
        let item = list[currentIndex]

        emptyState.isHidden = true
        if mode == .image {
            videoViewer.pause()
            videoViewer.isHidden = true
            imageViewer.isHidden = false
            imageViewer.show(item: item)
        } else {
            imageViewer.stopPlayback()
            imageViewer.isHidden = true
            videoViewer.isHidden = false
            resetRepeatState()
            videoViewer.show(item: item)
        }

        sidebar.select(index: currentIndex, scroll: true)
    }

    private func switchMode(to newMode: MediaKind) {
        guard newMode != mode else { return }
        if mode.isPlayable { videoViewer.pause() }
        if mode == .image { imageViewer.stopPlayback() }
        mode = newMode
        updateSidebar()
        renderCurrentItem()
    }

    private func selectRow(_ row: Int) {
        let list = currentList
        guard list.indices.contains(row) else { return }
        currentIndex = row
        renderCurrentItem()
        updateSidebar()
    }

    // MARK: 上一张 / 下一张

    func step(_ delta: Int) {
        let list = currentList
        guard !list.isEmpty else { return }
        var next = currentIndex + delta
        var wrapped = false
        if next >= list.count {
            next = 0
            wrapped = true
        } else if next < 0 {
            next = list.count - 1
            wrapped = true
        }
        currentIndex = next
        renderCurrentItem()
        updateSidebar()
        if wrapped {
            let message: String
            switch mode {
            case .image:
                message = delta > 0 ? "已经是最后一张，已回到第一张" : "已经是第一张，已回到最后一张"
            case .video:
                message = delta > 0 ? "已经是最后一个视频，已回到第一个视频" : "已经是第一个视频，已回到最后一个视频"
            case .audio:
                message = delta > 0 ? "已经是最后一首，已回到第一首" : "已经是第一首，已回到最后一首"
            }
            toast.show(message, duration: 3.0)
        }
    }

    // MARK: 播放顺序

    private func resetRepeatState() {
        totalPlays = playbackMode.totalPlays
        playsDone = 0
    }

    private func applyPlaybackMode(_ newMode: PlaybackMode) {
        playbackMode = newMode
        videoViewer.setPlaybackMode(newMode)
        // 切换后立即按新模式计算当前视频还要重播几次
        resetRepeatState()
        videoViewer.showHUD(newMode.tooltip, duration: 2.6)
    }

    /// 一个视频播到结尾：单一循环原地重播，循环两次播完两遍再走，其余直接走
    private func handleVideoEnded() {
        guard mode.isPlayable, !currentList.isEmpty else { return }

        if playbackMode == .loopSingle {
            videoViewer.replay()
            return
        }

        playsDone += 1
        if playsDone < totalPlays {
            videoViewer.replay(hud: "第 \(playsDone + 1) / \(totalPlays) 遍")
            return
        }
        advanceAfterVideoEnd()
    }

    private func advanceAfterVideoEnd() {
        let count = currentList.count
        guard count > 0 else { return }

        var next = currentIndex
        if playbackMode == .shuffle, count > 1 {
            repeat {
                next = Int.random(in: 0..<count)
            } while next == currentIndex
        } else {
            next = (currentIndex + 1) % count
        }

        // 列表里只有一个视频（或随机到同一个）时直接从头重播，不重新加载
        if next == currentIndex {
            resetRepeatState()
            videoViewer.replay()
            return
        }

        currentIndex = next
        renderCurrentItem()
        updateSidebar()
    }

    // MARK: 移除 / 移到垃圾篓（右键列表）

    /// 只从列表里去掉，磁盘文件不动
    private func removeRowFromList(_ row: Int) {
        let list = currentList
        guard list.indices.contains(row) else { return }
        let item = list[row]
        removeItemFromList(at: row)
        toast.show("已从列表移除：\(item.name)", duration: 2.0)
    }

    /// 文件交给系统废纸篓（可恢复），成功后再从列表里去掉
    private func trashRow(_ row: Int) {
        let list = currentList
        guard list.indices.contains(row) else { return }
        let item = list[row]
        let wasCurrent = row == currentIndex
        if wasCurrent { stopPlaybackForRemoval() }

        NSWorkspace.shared.recycle([item.url]) { [weak self] recycled, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    self.toast.show("移到垃圾篓失败：\(error.localizedDescription)", duration: 3.2)
                    if wasCurrent { self.renderCurrentItem() }
                    return
                }
                guard !recycled.isEmpty else {
                    self.toast.show("移到垃圾篓失败：文件可能已被移动或删除", duration: 3.2)
                    if wasCurrent { self.renderCurrentItem() }
                    return
                }
                self.removeItemFromList(at: row)
                self.toast.show("已移到垃圾篓：\(item.name)", duration: 2.2)
            }
        }
    }

    private func stopPlaybackForRemoval() {
        if mode.isPlayable {
            videoViewer.stop()
        } else {
            imageViewer.stopPlayback()
        }
    }

    /// 从内存列表移除并修正当前项；当前项没被移除时不重新加载媒体（避免视频重头播）
    private func removeItemFromList(at index: Int) {
        let list = currentList
        guard list.indices.contains(index) else { return }

        switch mode {
        case .image: images.remove(at: index)
        case .video: videos.remove(at: index)
        case .audio: audios.remove(at: index)
        }

        let remaining = currentList
        if remaining.isEmpty {
            currentIndex = 0
            renderCurrentItem()
            updateSidebar()
            return
        }

        if index < currentIndex {
            currentIndex -= 1
            updateSidebar()
        } else if index == currentIndex {
            currentIndex = min(index, remaining.count - 1)
            renderCurrentItem()
            updateSidebar()
        } else {
            updateSidebar()
        }
    }

    // MARK: 工具栏动作

    @objc func toggleSidebarAction() {
        setSidebar(visible: !sidebarVisible)
    }

    private func setSidebar(visible: Bool) {
        guard visible != sidebarVisible else { return }
        sidebarVisible = visible
        if visible {
            sidebar.isHidden = false
            sidebarSeparator.isHidden = false
            sidebar.select(index: currentIndex, scroll: true)
        }
        sidebarWidth.constant = visible ? 272 : 0
        imageViewer.setSidebarVisible(visible)
        videoViewer.setSidebarVisible(visible)

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.22
            context.allowsImplicitAnimation = true
            root.layoutSubtreeIfNeeded()
        }, completionHandler: { [weak self] in
            guard let self, !self.sidebarVisible else { return }
            self.sidebar.isHidden = true
            self.sidebarSeparator.isHidden = true
        })
    }

    // MARK: 检查更新

    @objc func checkForUpdatesAction() {
        guard !isCheckingUpdates else { return }
        isCheckingUpdates = true
        emptyState.setChecking(true)
        toast.show("正在检查更新…", duration: 2.0)

        UpdateChecker.check { [weak self] result in
            guard let self else { return }
            self.isCheckingUpdates = false
            self.emptyState.setChecking(false)

            switch result {
            case .upToDate(let current):
                self.toast.show("已是最新版本 \(current)", duration: 2.4)
            case .available(let release):
                self.presentUpdate(release)
            case .failure(let message):
                self.toast.show(message, duration: 3.2)
            }
        }
    }

    private func presentUpdate(_ release: UpdateRelease) {
        let alert = NSAlert()
        alert.messageText = "发现新版本 \(release.version)"
        alert.informativeText = "当前版本 \(AppVersion.current)。点「立即更新」会自动下载并安装，完成后重新打开。"

        let body = NSTextField(wrappingLabelWithString: updateSummary(release.notes))
        body.font = NSFont.systemFont(ofSize: 11.5)
        body.textColor = .secondaryLabelColor
        body.preferredMaxLayoutWidth = 460
        let bodyHeight = body.sizeThatFits(NSSize(width: 460, height: CGFloat.greatestFiniteMagnitude)).height
        body.frame = NSRect(x: 0, y: 0, width: 460, height: ceil(bodyHeight) + 2)
        alert.accessoryView = body

        alert.addButton(withTitle: "立即更新")
        alert.addButton(withTitle: "稍后")

        let start: () -> Void = { [weak self] in self?.startUpdate(release) }

        if let window {
            alert.beginSheetModal(for: window) { response in
                if response == .alertFirstButtonReturn { start() }
            }
        } else if alert.runModal() == .alertFirstButtonReturn {
            start()
        }
    }

    /// 自动下载 → 校验 → 替换自身 → 重启
    private func startUpdate(_ release: UpdateRelease) {
        guard !isDownloadingUpdate else { return }

        let target = Bundle.main.bundlePath
        let parent = (target as NSString).deletingLastPathComponent
        let writable = FileManager.default.isWritableFile(atPath: parent)
        guard writable, !target.hasPrefix("/Volumes/") else {
            offerManualDownload(release, reason: "PlayerX 目前不在可写入的位置运行，无法自己替换。")
            return
        }

        isDownloadingUpdate = true
        toast.show("正在下载 \(release.version)…", duration: 600)

        updateDownloader.download(from: release.downloadURL, progress: { [weak self] ratio in
            self?.toast.show("正在下载 \(release.version)　\(Int(ratio * 100))%", duration: 600)
        }, completion: { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let dmg):
                self.installUpdate(dmg: dmg, release: release, target: target, parent: parent)
            case .failure(let error):
                self.isDownloadingUpdate = false
                self.toast.show(error.message, duration: 3.5)
            }
        })
    }

    private func installUpdate(dmg: URL, release: UpdateRelease, target: String, parent: String) {
        toast.show("正在校验 \(release.version)…", duration: 600)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }

            func fail(_ message: String) {
                _ = Self.run("/usr/bin/hdiutil", ["detach", mountPath, "-force", "-quiet"])
                try? FileManager.default.removeItem(atPath: mountPath)
                try? FileManager.default.removeItem(at: dmg)
                DispatchQueue.main.async {
                    self.isDownloadingUpdate = false
                    self.toast.show(message, duration: 4.0)
                }
            }

            let mountURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("PlayerXMount-\(UUID().uuidString)", isDirectory: true)
            let mountPath = mountURL.path
            try? FileManager.default.createDirectory(at: mountURL, withIntermediateDirectories: true)

            guard Self.run("/usr/bin/hdiutil", ["attach", dmg.path, "-nobrowse", "-readonly", "-mountpoint", mountPath]) == 0 else {
                return fail("无法打开下载的安装包")
            }

            let source = mountPath + "/PlayerX.app"
            guard FileManager.default.fileExists(atPath: source) else {
                return fail("安装包里没有找到 PlayerX")
            }
            guard Self.run("/usr/bin/codesign", ["--verify", "--strict", source]) == 0 else {
                return fail("安装包签名校验未通过")
            }
            guard Self.bundleVersion(atPath: source) == release.version else {
                return fail("安装包版本与下载信息不一致")
            }

            let token = UUID().uuidString.prefix(8)
            let staging = parent + "/.PlayerX-update-\(token).app"
            let backup = parent + "/.PlayerX-backup-\(token).app"
            try? FileManager.default.removeItem(atPath: staging)

            guard Self.run("/usr/bin/ditto", [source, staging]) == 0 else {
                try? FileManager.default.removeItem(atPath: staging)
                return fail("复制新版本失败")
            }

            // 同一卷内 rename，失败可回滚
            try? FileManager.default.removeItem(atPath: backup)
            guard Self.run("/bin/mv", [target, backup]) == 0 else {
                try? FileManager.default.removeItem(atPath: staging)
                return fail("替换旧版本失败，应用未改动")
            }
            guard Self.run("/bin/mv", [staging, target]) == 0 else {
                _ = Self.run("/bin/mv", [backup, target])
                try? FileManager.default.removeItem(atPath: staging)
                return fail("替换新版本失败，已回滚")
            }

            _ = Self.run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", target])
            _ = Self.run("/usr/bin/hdiutil", ["detach", mountPath, "-force", "-quiet"])
            try? FileManager.default.removeItem(atPath: mountPath)
            try? FileManager.default.removeItem(at: dmg)
            try? FileManager.default.removeItem(atPath: backup)

            DispatchQueue.main.async {
                self.updateRelaunch(target: target, version: release.version)
            }
        }
    }

    /// 退出后由一个小脚本重新打开应用，避免刚替换完就启动不了
    private func updateRelaunch(target: String, version: String) {
        let scriptURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("PlayerX-relaunch-\(UUID().uuidString).sh")
        let script = """
        #!/bin/sh
        while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.2; done
        /usr/bin/open "$2"
        /bin/rm -f "$0"
        """
        do {
            try script.write(to: scriptURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
        } catch {
            toast.show("已更新到 \(version)，请手动重新打开", duration: 4.0)
            return
        }

        toast.show("已更新到 \(version)，正在重新打开…", duration: 3.0)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "nohup /bin/sh \(Self.shellQuote(scriptURL.path)) \(getpid()) \(Self.shellQuote(target)) >/dev/null 2>&1 &"]
        do {
            try process.run()
        } catch {
            toast.show("已更新到 \(version)，请手动重新打开", duration: 4.0)
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            NSApp.terminate(nil)
        }
    }

    private func offerManualDownload(_ release: UpdateRelease, reason: String) {
        let alert = NSAlert()
        alert.messageText = "无法自动更新"
        alert.informativeText = reason + "\n\n把 PlayerX 放进「应用程序」文件夹后就能自动更新，也可以现在下载安装包手动替换。\n\n当前位置：\n\(Bundle.main.bundlePath)"
        alert.addButton(withTitle: "前往下载")
        alert.addButton(withTitle: "取消")
        let openPage: () -> Void = { NSWorkspace.shared.open(release.downloadURL) }
        if let window {
            alert.beginSheetModal(for: window) { response in
                if response == .alertFirstButtonReturn { openPage() }
            }
        } else if alert.runModal() == .alertFirstButtonReturn {
            openPage()
        }
    }

    // MARK: 更新辅助

    @discardableResult
    private static func run(_ path: String, _ arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return -1
        }
        process.waitUntilExit()
        return process.terminationStatus
    }

    private static func bundleVersion(atPath path: String) -> String? {
        let plistPath = path + "/Contents/Info.plist"
        guard
            let data = FileManager.default.contents(atPath: plistPath),
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        return plist["CFBundleShortVersionString"] as? String
    }

    private static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// 把 Release 正文压成适合弹窗阅读的几行：去掉 Markdown 符号、下载信息与安装说明
    private func updateSummary(_ notes: String) -> String {
        var lines: [String] = []

        for raw in notes.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false) {
            var line = String(raw).trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            // 安装 / 系统要求往后的内容属于下载说明，弹窗里不重复
            if line.hasPrefix("### 安装") || line.hasPrefix("### 系统要求") || line.hasPrefix("## 安装") { break }
            // 下载地址由「前往下载」按钮负责
            if line.hasPrefix("**下载**") || line.lowercased().hasPrefix("download") { continue }

            if line.hasPrefix("#") {
                line = line.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
                if !lines.isEmpty { lines.append("") }
                lines.append(line)
                continue
            }

            line = line
                .replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "`", with: "")
            while let first = line.first, first == "-" || first == "*" || first == " " {
                line.removeFirst()
            }
            line = line.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            lines.append(line)
        }

        while let first = lines.first, first.isEmpty { lines.removeFirst() }
        while let last = lines.last, last.isEmpty { lines.removeLast() }

        guard !lines.isEmpty else { return "有新版本可用，可以从下载页获取。" }
        let kept = Array(lines.prefix(12))
        let truncated = lines.count > kept.count
        var text = kept.joined(separator: "\n")
        if text.count > 500 {
            text = String(text.prefix(500)) + "…"
        } else if truncated {
            text += "\n…"
        }
        return text + "\n\n完整说明见 Gitee 发布页"
    }

    // MARK: 默认打开方式

    @objc func setAsDefaultHandler() {
        guard let window else { return }

        if !DefaultHandler.isInstalledInApplications {
            let alert = NSAlert()
            alert.messageText = "建议先把 PlayerX 放进「应用程序」文件夹"
            alert.informativeText = "当前运行位置：\n\(Bundle.main.bundlePath)\n\n应用被移动后，已建立的默认关联可能失效。仍要继续吗？"
            alert.addButton(withTitle: "继续设置")
            alert.addButton(withTitle: "取消")
            if alert.runModal() != .alertFirstButtonReturn { return }
        }

        var result = DefaultHandler.apply()
        guard let window = self.window else { return }

        // 系统接口不返回错误，延迟回读确认真实结果
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            DefaultHandler.verify(&result)
            let alert = NSAlert()
            if result.mismatched.isEmpty {
                alert.messageText = "已设为默认打开方式"
                alert.informativeText = "以后双击图片、视频或音频会用 PlayerX 打开。\n\n" + DefaultHandler.summaryLine()
            } else {
                alert.messageText = "已设置 \(result.confirmed.count) 个格式，\(result.mismatched.count) 个被系统保留"
                alert.informativeText = "这些格式仍由其他程序打开：\n"
                    + result.mismatched.map { "\($0.type) → \($0.handler)" }.joined(separator: "\n")
                    + "\n\n可以在 Finder 里右键文件 →「显示简介」→「打开方式」中手动改为 PlayerX。"
            }
            alert.addButton(withTitle: "好")
            alert.beginSheetModal(for: window)
        }
    }

    // MARK: 菜单动作

    @objc func zoomToFitAction() {
        if mode == .image, !imageViewer.isHidden {
            imageViewer.zoomToFit()
        } else if mode.isPlayable, !videoViewer.isHidden {
            videoViewer.resetVideoZoom()
        }
    }

    @objc func zoomActualSizeAction() {
        guard mode == .image, !imageViewer.isHidden else { return }
        imageViewer.zoomToActualSize()
    }

    @objc func zoomInAction() {
        if mode == .image, !imageViewer.isHidden {
            imageViewer.zoomIn()
        } else if mode.isPlayable, !videoViewer.isHidden {
            videoViewer.zoomVideo(by: 1.25)
        }
    }

    @objc func zoomOutAction() {
        if mode == .image, !imageViewer.isHidden {
            imageViewer.zoomOut()
        } else if mode.isPlayable, !videoViewer.isHidden {
            videoViewer.zoomVideo(by: 1 / 1.25)
        }
    }

    @objc func togglePlaybackAction() {
        if mode.isPlayable {
            videoViewer.togglePlay()
        } else {
            step(1)
        }
    }

    @objc func nextItemAction() { step(1) }
    @objc func previousItemAction() { step(-1) }

    // MARK: 键盘

    func handleKeyDown(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) || flags.contains(.control) || flags.contains(.option) { return false }

        switch event.keyCode {
        case 123: // ← 视频：暂停时逐帧后退，播放时快退 10 秒；音频：快退 10 秒；图片：上一张
            if mode == .video {
                if videoViewer.isPlaying {
                    videoViewer.seek(by: -10)
                } else {
                    videoViewer.stepFrame(by: -1)
                }
            } else if mode == .audio {
                videoViewer.seek(by: -10)
            } else {
                step(-1)
            }
            return true
        case 124: // → 视频：暂停时逐帧前进，播放时快进 10 秒；音频：快进 10 秒；图片：下一张
            if mode == .video {
                if videoViewer.isPlaying {
                    videoViewer.seek(by: 10)
                } else {
                    videoViewer.stepFrame(by: 1)
                }
            } else if mode == .audio {
                videoViewer.seek(by: 10)
            } else {
                step(1)
            }
            return true
        case 125: // ↓ 音量减
            if mode.isPlayable { videoViewer.adjustVolume(by: -VideoPlayerView.volumeStep) }
            return true
        case 126: // ↑ 音量加
            if mode.isPlayable { videoViewer.adjustVolume(by: VideoPlayerView.volumeStep) }
            return true
        case 49: // space
            if mode.isPlayable {
                videoViewer.togglePlay()
            } else {
                step(1)
            }
            return true
        default:
            return false
        }
    }

    // MARK: 自检钩子

    var debugImageCount: Int { images.count }

    func debugResize(width: CGFloat, height: CGFloat) {
        window?.setContentSize(NSSize(width: width, height: height))
    }

    func debugOpen(_ urls: [URL]) {
        let items = MediaScanner.collectDeep(from: urls)
        guard !items.isEmpty else {
            print("SELFTEST open: no items")
            return
        }
        install(items, preferredURL: urls.first(where: { !isDirectory($0) }), replace: true)
    }

    var debugSummary: String {
        "mode=\(mode.displayName) images=\(images.count) videos=\(videos.count) audios=\(audios.count) index=\(currentIndex) sidebarVisible=\(sidebarVisible) current=\(currentList.indices.contains(currentIndex) ? currentList[currentIndex].name : "-")"
    }

    func debugSelect(index: Int) {
        guard currentList.indices.contains(index) else { return }
        currentIndex = index
        renderCurrentItem()
        updateSidebar()
    }

    func debugSelectExtension(_ ext: String) {
        guard let index = currentList.firstIndex(where: { $0.url.pathExtension.lowercased() == ext }) else {
            print("SELFTEST: no item with extension \(ext)")
            return
        }
        debugSelect(index: index)
    }

    func debugSetMode(_ mode: MediaKind) { switchMode(to: mode) }
    func debugToggleSidebar() { setSidebar(visible: !sidebarVisible) }
    var debugImageViewer: ImageViewerView { imageViewer }
    var debugVideoViewer: VideoPlayerView { videoViewer }

    var debugRepeatState: String {
        "mode=\(playbackMode.title) totalPlays=\(totalPlays) playsDone=\(playsDone) index=\(currentIndex) name=\(currentList.indices.contains(currentIndex) ? currentList[currentIndex].name : "-")"
    }

    var debugListOrder: String {
        let names = currentList.map { $0.name }
        return "mode=\(mode.displayName) order=[\(names.joined(separator: ", "))]"
    }

    var debugSidebarSelection: String { sidebar.debugSelectionInfo }

    /// 自检：右键第 row 行，读出菜单项标题
    func debugContextMenu(row: Int) -> String { sidebar.debugRightClickMenu(row: row) }
    /// 自检：右键第 row 行后点第 index 个菜单项
    func debugPerformContextMenu(row: Int, index: Int) -> Bool {
        sidebar.debugPerformContextMenu(row: row, index: index)
    }

    /// 自检：报告几个关键位置究竟被哪个视图接住（顶部拖动条 / 分栏 / 视频 / 进度条 / 红绿灯）
    func debugHitTestReport() -> String {
        guard let window, let root = window.contentView, let frame = root.superview else { return "-" }
        func describe(_ point: NSPoint) -> String {
            let inFrame = root.convert(point, to: frame)
            guard let hit = frame.hitTest(inFrame) else { return "nil" }
            return "\(type(of: hit))"
        }
        let top = root.bounds.maxY
        let maxX = root.bounds.maxX
        let points: [(String, NSPoint)] = [
            ("顶部中间", NSPoint(x: root.bounds.midX, y: top - 16)),
            ("红绿灯", NSPoint(x: 16, y: top - 16)),
            ("顶部靠左", NSPoint(x: 120, y: top - 16)),
            ("分栏按钮", NSPoint(x: maxX - 136, y: top - 29)),
            ("分栏上方", NSPoint(x: maxX - 136, y: top - 6)),
            ("画面中间", NSPoint(x: root.bounds.midX, y: root.bounds.midY)),
            ("进度条", NSPoint(x: root.bounds.midX, y: 28)),
            ("列表行", NSPoint(x: maxX - 136, y: root.bounds.midY))
        ]
        let movable = window.isMovableByWindowBackground ? "整窗可拖" : "仅顶部可拖"
        return "[\(movable)] " + points.map { "\($0.0)=\(describe($0.1))" }.joined(separator: " | ")
    }

    func debugChangePlaybackMode(_ mode: PlaybackMode) { applyPlaybackMode(mode) }

    // MARK: 辅助

    private func isDirectory(_ url: URL) -> Bool {
        var flag: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &flag) && flag.boolValue
    }
}
