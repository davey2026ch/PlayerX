import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windowController: MainWindowController?
    /// 冷启动时系统可能在窗口创建前就送来要打开的文件，先缓存
    private var pendingOpenURLs: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 不做"记住上次状态"的应用：启动时先把系统可能残留的偏好/缓存清干净
        AppPrivacy.wipeEverything()

        let controller = MainWindowController()
        windowController = controller

        buildMenu(for: controller)
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        if !SelfTest.runIfRequested(controller: controller) {
            if let path = ProcessInfo.processInfo.environment["PLAYERX_OPEN"] {
                controller.openExternal([URL(fileURLWithPath: path)])
            } else if !pendingOpenURLs.isEmpty {
                controller.openExternal(pendingOpenURLs)
                pendingOpenURLs.removeAll()
            }
        }

        // 仅用于自动化验收：模拟用户打开文件面板并自动退出
        let env = ProcessInfo.processInfo.environment
        if let seconds = env["PLAYERX_AUTOQUIT"].flatMap(Double.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { NSApp.terminate(nil) }
        }

        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self,
                  let controller = self.windowController,
                  let window = controller.window,
                  window.isKeyWindow else { return event }
            // 正在输入文字时不拦截
            if let responder = window.firstResponder, responder is NSTextView { return event }
            return controller.handleKeyDown(event) ? nil : event
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let controller = windowController else {
            pendingOpenURLs.append(contentsOf: urls)
            return
        }
        controller.openExternal(urls)
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppPrivacy.wipeEverything()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        false
    }

    // MARK: 菜单

    private func buildMenu(for controller: MainWindowController) {
        let mainMenu = NSMenu()

        // 应用菜单
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenuItem.submenu = appMenu

        let aboutItem = NSMenuItem(title: "关于 PlayerX", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        aboutItem.target = NSApp
        appMenu.addItem(aboutItem)

        let updateItem = NSMenuItem(title: "检查更新…", action: #selector(MainWindowController.checkForUpdatesAction), keyEquivalent: "")
        updateItem.target = controller
        appMenu.addItem(updateItem)

        appMenu.addItem(.separator())

        let hideItem = NSMenuItem(title: "隐藏 PlayerX", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        hideItem.target = NSApp
        appMenu.addItem(hideItem)

        let hideOthersItem = NSMenuItem(title: "隐藏其他", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthersItem.keyEquivalentModifierMask = [.command, .option]
        hideOthersItem.target = NSApp
        appMenu.addItem(hideOthersItem)

        let showAllItem = NSMenuItem(title: "显示全部", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        showAllItem.target = NSApp
        appMenu.addItem(showAllItem)
        appMenu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 PlayerX", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quitItem.target = NSApp
        appMenu.addItem(quitItem)

        // 文件菜单
        let fileMenuItem = NSMenuItem()
        mainMenu.addItem(fileMenuItem)
        let fileMenu = NSMenu(title: "文件")
        fileMenuItem.submenu = fileMenu

        let openImage = NSMenuItem(title: "打开图片…", action: #selector(MainWindowController.openImagePanel), keyEquivalent: "o")
        openImage.target = controller
        fileMenu.addItem(openImage)

        let openVideo = NSMenuItem(title: "打开视频…", action: #selector(MainWindowController.openVideoPanel), keyEquivalent: "o")
        openVideo.keyEquivalentModifierMask = [.command, .shift]
        openVideo.target = controller
        fileMenu.addItem(openVideo)

        let openAudio = NSMenuItem(title: "打开音频…", action: #selector(MainWindowController.openAudioPanel), keyEquivalent: "o")
        openAudio.keyEquivalentModifierMask = [.command, .option]
        openAudio.target = controller
        fileMenu.addItem(openAudio)

        fileMenu.addItem(.separator())

        let defaultItem = NSMenuItem(title: "设为默认的图片 / 视频 / 音频打开方式", action: #selector(MainWindowController.setAsDefaultHandler), keyEquivalent: "")
        defaultItem.target = controller
        fileMenu.addItem(defaultItem)

        fileMenu.addItem(.separator())

        let closeItem = NSMenuItem(title: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        closeItem.target = nil
        fileMenu.addItem(closeItem)

        // 播放菜单
        let playMenuItem = NSMenuItem()
        mainMenu.addItem(playMenuItem)
        let playMenu = NSMenu(title: "播放")
        playMenuItem.submenu = playMenu

        let prevItem = NSMenuItem(title: "上一个 / 上一张", action: #selector(MainWindowController.previousItemAction), keyEquivalent: "[")
        prevItem.target = controller
        playMenu.addItem(prevItem)

        let nextItem = NSMenuItem(title: "下一个 / 下一张", action: #selector(MainWindowController.nextItemAction), keyEquivalent: "]")
        nextItem.target = controller
        playMenu.addItem(nextItem)

        playMenu.addItem(.separator())
        let hintItem = NSMenuItem(title: "← → 播放时快退 / 快进 10 秒，暂停时逐帧　↑ ↓ 音量　Ctrl+滚轮 缩放画面", action: nil, keyEquivalent: "")
        hintItem.isEnabled = false
        playMenu.addItem(hintItem)

        // 视图菜单
        let viewMenuItem = NSMenuItem()
        mainMenu.addItem(viewMenuItem)
        let viewMenu = NSMenu(title: "视图")
        viewMenuItem.submenu = viewMenu

        let toggleSidebar = NSMenuItem(title: "显示 / 隐藏列表", action: #selector(MainWindowController.toggleSidebarAction), keyEquivalent: "l")
        toggleSidebar.target = controller
        viewMenu.addItem(toggleSidebar)

        viewMenu.addItem(.separator())

        let fitItem = NSMenuItem(title: "适应窗口", action: #selector(MainWindowController.zoomToFitAction), keyEquivalent: "0")
        fitItem.target = controller
        viewMenu.addItem(fitItem)

        let actualItem = NSMenuItem(title: "实际大小", action: #selector(MainWindowController.zoomActualSizeAction), keyEquivalent: "1")
        actualItem.target = controller
        viewMenu.addItem(actualItem)

        let zoomInItem = NSMenuItem(title: "放大", action: #selector(MainWindowController.zoomInAction), keyEquivalent: "+")
        zoomInItem.target = controller
        viewMenu.addItem(zoomInItem)

        let zoomOutItem = NSMenuItem(title: "缩小", action: #selector(MainWindowController.zoomOutAction), keyEquivalent: "-")
        zoomOutItem.target = controller
        viewMenu.addItem(zoomOutItem)

        viewMenu.addItem(.separator())

        let fullScreenItem = NSMenuItem(title: "进入全屏幕", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fullScreenItem.keyEquivalentModifierMask = [.command, .control]
        fullScreenItem.target = nil
        viewMenu.addItem(fullScreenItem)

        // 窗口菜单
        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "窗口")
        windowMenuItem.submenu = windowMenu

        let minimizeItem = NSMenuItem(title: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        minimizeItem.target = nil
        windowMenu.addItem(minimizeItem)

        let zoomItem = NSMenuItem(title: "缩放", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        zoomItem.target = nil
        windowMenu.addItem(zoomItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }
}
