import AppKit

/// 仅用于自动化验收：设置环境变量后按脚本驱动界面并截图，正常使用时完全不参与。
final class SelfTest {
    private let controller: MainWindowController
    private let outDir: URL
    private let photosDir: URL
    private let mixedDir: URL
    private let videosDir: URL
    private let audioDir: URL?
    private let longVideo: URL?
    private var markTime: Double = 0
    private var fixtureDir: URL?
    private var fixtureFiles: [URL] = []
    private var queue: [(name: String, delay: TimeInterval, block: () -> Void)] = []

    init(controller: MainWindowController, photos: URL, mixed: URL, videos: URL, audio: URL?, long: URL?, out: URL) {
        self.controller = controller
        self.photosDir = photos
        self.mixedDir = mixed
        self.videosDir = videos
        self.audioDir = audio
        self.longVideo = long
        self.outDir = out
    }

    static func runIfRequested(controller: MainWindowController) -> Bool {
        let env = ProcessInfo.processInfo.environment
        guard let photos = env["PLAYERX_SELFTEST_PHOTOS"], let mixed = env["PLAYERX_SELFTEST_MIXED"] else {
            return false
        }
        let videos = env["PLAYERX_SELFTEST_VIDEOS"] ?? mixed
        let audio = env["PLAYERX_SELFTEST_AUDIO"].map { URL(fileURLWithPath: $0) }
        let long = env["PLAYERX_SELFTEST_LONG"].map { URL(fileURLWithPath: $0) }
        let out = URL(fileURLWithPath: env["PLAYERX_SELFTEST_OUT"] ?? NSTemporaryDirectory())
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let runner = SelfTest(
            controller: controller,
            photos: URL(fileURLWithPath: photos),
            mixed: URL(fileURLWithPath: mixed),
            videos: URL(fileURLWithPath: videos),
            audio: audio,
            long: long,
            out: out
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { runner.start() }
        return true
    }

    // MARK: 脚本

    private func start() {
        print("SELFTEST START out=\(outDir.path)")

        queue.append(("打开图片文件夹（含多层子目录）", 1.0, {
            self.controller.debugOpen([self.photosDir])
            print("SELFTEST summary: \(self.controller.debugSummary)")
        }))

        queue.append(("截图：适应窗口", 0.3, {
            self.snapshot("01-适应窗口.png")
            print("SELFTEST fit: \(self.controller.debugImageViewer.debugInfo)")
        }))

        queue.append(("键盘：→ 下一页", 0.5, {
            let handled = self.sendKey(124)
            print("SELFTEST key-right handled=\(handled) summary=\(self.controller.debugSummary)")
        }))

        queue.append(("键盘：← 上一页", 0.4, {
            _ = self.sendKey(123)
            print("SELFTEST key-left summary=\(self.controller.debugSummary)")
            self.snapshot("01b-键盘翻页.png")
        }))

        queue.append(("Ctrl+滚轮缩放", 0.4, {
            let before = self.controller.debugImageViewer.debugInfo
            self.controller.debugImageViewer.debugSimulateControlScroll(delta: 8)
            self.controller.debugImageViewer.debugSimulateControlScroll(delta: 8)
            self.controller.debugImageViewer.debugSimulateControlScroll(delta: 8)
            self.controller.debugImageViewer.debugSimulateControlScroll(delta: 8)
            print("SELFTEST ctrl-scroll before: \(before)")
            print("SELFTEST ctrl-scroll after: \(self.controller.debugImageViewer.debugInfo)")
        }))

        queue.append(("截图：放大后出现滚动条", 0.4, {
            self.snapshot("02-放大后.png")
        }))

        queue.append(("缩放到 1:1", 0.5, {
            self.controller.zoomActualSizeAction()
            print("SELFTEST actual-size: \(self.controller.debugImageViewer.debugInfo)")
        }))

        queue.append(("切到 GIF", 0.9, {
            self.controller.debugSelectExtension("gif")
            print("SELFTEST gif: \(self.controller.debugImageViewer.debugInfo)")
        }))

        queue.append(("截图：GIF 播放中", 0.2, {
            self.snapshot("03-GIF.png")
        }))

        queue.append(("关闭循环播放", 1.9, {
            self.controller.debugImageViewer.debugSetLoop(false)
            print("SELFTEST loop-off: \(self.controller.debugImageViewer.debugInfo)")
        }))

        queue.append(("检查：停止在最后一帧", 0.3, {
            print("SELFTEST loop-stopped: \(self.controller.debugImageViewer.debugInfo)")
            self.snapshot("04-GIF停止.png")
            self.controller.debugImageViewer.debugSetLoop(true)
            print("SELFTEST loop-on-again: \(self.controller.debugImageViewer.debugInfo)")
        }))

        queue.append(("打开混合文件夹（多层，自动分类）", 1.0, {
            self.controller.debugOpen([self.mixedDir])
            print("SELFTEST mixed: \(self.controller.debugSummary)")
            self.snapshot("05-混合图片列表.png")
        }))

        queue.append(("选中最后一张并再按下一张（循环 + 提示）", 0.15, {
            self.controller.debugSelect(index: self.controller.debugImageCount - 1)
            self.controller.step(1)
            print("SELFTEST wrap: \(self.controller.debugSummary)")
            self.snapshot("06-循环提示.png")
        }))

        queue.append(("切到视频列表", 1.2, {
            self.controller.debugSetMode(.video)
            print("SELFTEST video: \(self.controller.debugSummary)")
        }))

        queue.append(("截图：视频播放中", 0.4, {
            print("SELFTEST videoPlayer: \(self.controller.debugVideoViewer.debugInfo)")
            self.snapshot("07-视频.png")
        }))

        queue.append(("菜单审计：不应再有「播放 / 暂停」命令", 0.2, {
            let titles = NSApp.mainMenu?.items.flatMap { $0.submenu?.items ?? [] }.map(\.title).filter { !$0.isEmpty } ?? []
            print("SELFTEST menu-audit: hasPlayPause=\(titles.contains { $0.contains("播放 / 暂停") }) items=\(titles)")
        }))

        queue.append(("鼠标点击画面中心：不应暂停 / 继续", 0.3, {
            self.ensurePlaying()
            print("SELFTEST stage-click: \(self.controller.debugVideoViewer.debugClickStageCenter())")
            print("SELFTEST stage-click-state: \(self.controller.debugVideoViewer.debugInfo)")
        }))

        queue.append(("点过画面后按空格：仍应能暂停", 0.3, {
            let responder = self.controller.window?.firstResponder.map { String(describing: type(of: $0)) } ?? "nil"
            let handled = self.sendKey(49)
            print("SELFTEST space-after-stage: handled=\(handled) responder=\(responder) isPlaying=\(self.controller.debugVideoViewer.isPlaying) \(self.controller.debugVideoViewer.debugInfo)")
        }))

        queue.append(("再按空格：应恢复播放", 0.3, {
            _ = self.sendKey(49)
            self.markTime = self.controller.debugVideoViewer.debugCurrentTime
        }))

        queue.append(("检查：恢复后时间在前进（确实在播放）", 0.9, {
            let after = self.controller.debugVideoViewer.debugCurrentTime
            print("SELFTEST space-resume: isPlaying=\(self.controller.debugVideoViewer.isPlaying) advanced=\(after > self.markTime) from=\(String(format: "%.2f", self.markTime)) to=\(String(format: "%.2f", after)) \(self.controller.debugVideoViewer.debugInfo)")
        }))

        queue.append(("点击播放按钮：应暂停；再点一次：应继续", 0.5, {
            print("SELFTEST playbutton-click-1: \(self.controller.debugVideoViewer.debugClickPlayButton())")
            print("SELFTEST playbutton-click-2: \(self.controller.debugVideoViewer.debugClickPlayButton())")
        }))

        queue.append(("检查：点两次按钮后回到播放中", 0.8, {
            print("SELFTEST playbutton-click-check: isPlaying=\(self.controller.debugVideoViewer.isPlaying) \(self.controller.debugVideoViewer.debugInfo)")
        }))

        queue.append(("暂停后点画面：不应恢复播放", 1.0, {
            if self.controller.debugVideoViewer.isPlaying {
                self.controller.togglePlaybackAction()
            }
            print("SELFTEST stage-click-paused: \(self.controller.debugVideoViewer.debugClickStageCenter())")
            // 回到播放，保持后续步骤的前提
            if !self.controller.debugVideoViewer.isPlaying {
                self.controller.togglePlaybackAction()
            }
        }))

        queue.append(("空格暂停/继续 + 倍速 + 快退", 0.7, {
            self.controller.togglePlaybackAction()
            print("SELFTEST paused: \(self.controller.debugVideoViewer.debugInfo)")
            self.controller.togglePlaybackAction()
            self.controller.debugVideoViewer.debugChangeRate(1)
            self.controller.debugVideoViewer.debugChangeRate(1)
            self.controller.debugVideoViewer.debugSeek(-2)
            print("SELFTEST rate+seek: \(self.controller.debugVideoViewer.debugInfo)")
        }))

        queue.append(("截图：1.5 倍速 + 快退", 0.6, {
            print("SELFTEST rate-applied: \(self.controller.debugVideoViewer.debugInfo)")
            self.snapshot("08-倍速快进.png")
            self.controller.debugToggleSidebar()
        }))

        queue.append(("截图：收起列表", 0.6, {
            self.snapshot("09-收起列表.png")
            self.controller.debugToggleSidebar()
        }))

        // MARK: 新增：排序 / 单选 / 10 秒快进 / 循环与随机 / 音量

        queue.append(("打开视频测试集（乱序文件名）", 1.6, {
            self.controller.debugOpen([self.videosDir])
            self.controller.debugSetMode(.video)
            print("SELFTEST order: \(self.controller.debugListOrder)")
            print("SELFTEST selection-initial: \(self.controller.debugSidebarSelection)")
        }))

        queue.append(("截图：视频工具栏", 1.0, {
            print("SELFTEST playbutton: \(self.controller.debugVideoViewer.debugPlayButtonInfo)")
            print("SELFTEST toolbar: \(self.controller.debugVideoViewer.debugInfo)")
            self.snapshot("12-视频工具栏.png")
            print("SELFTEST selection-after-keys: \(self.controller.debugSidebarSelection)")
        }))

        // MARK: 长视频：播放中 10 秒步进 / 暂停逐帧 / 帧预览 / 单一循环

        queue.append(("打开长视频（40 秒）", 1.8, {
            if let long = self.longVideo {
                self.controller.debugOpen([long])
            } else {
                self.controller.debugOpen([self.videosDir])
            }
            self.controller.debugSetMode(.video)
            print("SELFTEST long-open: \(self.controller.debugSummary) order=\(self.controller.debugListOrder)")
        }))

        queue.append(("Ctrl + 滚轮放大画面（不按 Ctrl 应无效，光标在画面外应无效）", 0.5, {
            let viewer = self.controller.debugVideoViewer
            print("SELFTEST zoom-before: \(viewer.debugZoomInfo)")
            let noControl = viewer.debugScrollWheelZoom(delta: 8, control: false)
            print("SELFTEST zoom-no-control: applied=\(noControl) \(viewer.debugZoomInfo)")
            let outside = viewer.debugScrollWheelZoomOutside(delta: 8)
            print("SELFTEST zoom-outside: applied=\(outside) \(viewer.debugZoomInfo)")
            for _ in 0..<4 { _ = viewer.debugScrollWheelZoom(delta: 8, control: true, anchorFraction: CGPoint(x: 0.35, y: 0.45)) }
            print("SELFTEST zoom-in: \(viewer.debugZoomInfo)")
        }))

        queue.append(("截图：Ctrl + 滚轮放大后的画面", 0.4, {
            self.snapshot("12a-视频画面放大.png")
        }))

        queue.append(("Ctrl + 滚轮缩小 / ⌘0 复位画面", 0.5, {
            let viewer = self.controller.debugVideoViewer
            for _ in 0..<3 { _ = viewer.debugScrollWheelZoom(delta: -8, control: true, anchorFraction: CGPoint(x: 0.7, y: 0.3)) }
            print("SELFTEST zoom-out: \(viewer.debugZoomInfo)")
            self.controller.zoomToFitAction()
            print("SELFTEST zoom-reset: \(viewer.debugZoomInfo)")
            self.snapshot("12b-视频画面复位.png")
        }))

        queue.append(("播放中按 →：应是 10 秒", 0.8, {
            self.markTime = self.controller.debugVideoViewer.debugCurrentTime
            let handled = self.sendKey(124)
            print("SELFTEST playing-seek handled=\(handled) before=\(String(format: "%.2f", self.markTime)) after=\(String(format: "%.2f", self.controller.debugVideoViewer.debugCurrentTime))")
            print("SELFTEST selection-after-keys: \(self.controller.debugSidebarSelection)")
        }))

        queue.append(("空格暂停（画面中间不应有任何图标）", 0.8, {
            if self.controller.debugVideoViewer.isPlaying {
                self.controller.togglePlaybackAction()
            }
            self.markTime = self.controller.debugVideoViewer.debugCurrentTime
            print("SELFTEST paused: \(self.controller.debugVideoViewer.debugInfo) frame=\(String(format: "%.4f", self.controller.debugVideoViewer.currentFrameDuration))")
            print("SELFTEST stage-subviews: \(self.controller.debugVideoViewer.debugStageSubviews)")
            self.snapshot("12-暂停状态.png")
        }))

        queue.append(("暂停时按 →：逐帧前进", 0.6, {
            let handled = self.sendKey(124)
            print("SELFTEST step-right handled=\(handled) before=\(String(format: "%.4f", self.markTime)) after=\(String(format: "%.4f", self.controller.debugVideoViewer.debugCurrentTime))")
        }))

        queue.append(("检查：只前进了一帧", 0.6, {
            let after = self.controller.debugVideoViewer.debugCurrentTime
            let frame = self.controller.debugVideoViewer.currentFrameDuration
            print("SELFTEST step-right-check delta=\(String(format: "%.4f", after - self.markTime)) frame=\(String(format: "%.4f", frame)) within-two-frames=\(abs(after - self.markTime) <= frame * 2.01)")
            _ = self.sendKey(123)
        }))

        queue.append(("检查：← 退回一帧", 0.6, {
            let after = self.controller.debugVideoViewer.debugCurrentTime
            print("SELFTEST step-left-check delta=\(String(format: "%.4f", after - self.markTime))")
        }))

        queue.append(("暂停时连按 5 次 →：应前进 5 帧", 0.7, {
            self.markTime = self.controller.debugVideoViewer.debugCurrentTime
            for _ in 0..<5 { _ = self.sendKey(124) }
        }))

        queue.append(("检查：累计前进约 5 帧", 0.7, {
            let after = self.controller.debugVideoViewer.debugCurrentTime
            let frame = self.controller.debugVideoViewer.currentFrameDuration
            print("SELFTEST step-x5 delta=\(String(format: "%.4f", after - self.markTime)) frame=\(String(format: "%.4f", frame))")
            self.snapshot("13-逐帧暂停.png")
        }))

        queue.append(("鼠标悬停进度条 65%：帧预览", 0.2, {
            self.controller.debugVideoViewer.debugSimulateSliderHover(0.65)
            print("SELFTEST preview-request: \(self.controller.debugVideoViewer.debugPreviewInfo)")
        }))

        queue.append(("检查：预览浮层出现且拿到画面帧", 0.8, {
            print("SELFTEST preview-loaded: \(self.controller.debugVideoViewer.debugPreviewInfo)")
            self.snapshot("14-进度条帧预览.png")
            self.controller.debugVideoViewer.debugSimulateSliderHover(0.25)
        }))

        queue.append(("检查：换位置能拿到另一帧", 0.7, {
            print("SELFTEST preview-moved: \(self.controller.debugVideoViewer.debugPreviewInfo)")
            self.snapshot("14b-帧预览另一位置.png")
            self.controller.debugVideoViewer.debugSimulateSliderHover(nil)
        }))

        queue.append(("鼠标移开：预览消失", 0.4, {
            print("SELFTEST preview-hidden: \(self.controller.debugVideoViewer.debugPreviewInfo)")
        }))

        queue.append(("快速扫过进度条（连续换 5 个位置）", 0.9, {
            for fraction in stride(from: 0.1, through: 0.9, by: 0.2) {
                self.controller.debugVideoViewer.debugSimulateSliderHover(CGFloat(fraction))
            }
            print("SELFTEST preview-sweep: \(self.controller.debugVideoViewer.debugPreviewInfo)")
        }))

        queue.append(("检查：扫完后停在最后的位置且有画面", 0.8, {
            print("SELFTEST preview-sweep-check: \(self.controller.debugVideoViewer.debugPreviewInfo)")
            self.snapshot("14c-帧预览扫过.png")
            self.controller.debugVideoViewer.debugSimulateSliderHover(nil)
        }))

        queue.append(("单一循环：播完原地重播", 1.6, {
            self.ensurePlaying()
            self.controller.debugChangePlaybackMode(.loopSingle)
            self.controller.debugVideoViewer.debugSeekNearEnd()
            print("SELFTEST loopSingle-before: \(self.controller.debugRepeatState) player=\(self.controller.debugVideoViewer.debugInfo)")
        }))

        queue.append(("检查：重播后仍是同一个视频", 1.0, {
            print("SELFTEST loopSingle-replayed: \(self.controller.debugRepeatState) player=\(self.controller.debugVideoViewer.debugInfo)")
            self.snapshot("15-单一循环.png")
            self.controller.debugVideoViewer.debugSeekNearEnd()
        }))

        queue.append(("检查：第二遍播完依旧不切走", 1.2, {
            print("SELFTEST loopSingle-still: \(self.controller.debugRepeatState)")
        }))

        // MARK: 多视频：循环两次 / 顺序 / 随机 / 音量 / 图标点击

        queue.append(("打开多个视频（乱序文件名）", 1.4, {
            self.controller.debugOpen([self.videosDir])
            self.controller.debugSetMode(.video)
            print("SELFTEST order: \(self.controller.debugListOrder)")
            print("SELFTEST selection-initial: \(self.controller.debugSidebarSelection)")
        }))

        queue.append(("循环两次：第一遍播完播第二遍", 1.5, {
            self.ensurePlaying()
            self.controller.debugChangePlaybackMode(.loopTwice)
            self.controller.debugVideoViewer.debugSeekNearEnd()
            print("SELFTEST loopTwice-before: \(self.controller.debugRepeatState)")
        }))

        queue.append(("检查：同一视频播第二遍", 1.0, {
            print("SELFTEST loopTwice-replayed: \(self.controller.debugRepeatState) player=\(self.controller.debugVideoViewer.debugInfo)")
            self.snapshot("16-循环两次.png")
            self.controller.debugVideoViewer.debugSeekNearEnd()
        }))

        queue.append(("检查：两遍播完顺序切下一个", 1.6, {
            print("SELFTEST loopTwice-advanced: \(self.controller.debugRepeatState)")
            print("SELFTEST loopTwice-selection: \(self.controller.debugSidebarSelection)")
        }))

        queue.append(("顺序播放：播完自动下一个", 1.5, {
            self.ensurePlaying()
            self.controller.debugChangePlaybackMode(.sequential)
            self.controller.debugVideoViewer.debugSeekNearEnd()
        }))

        queue.append(("检查：顺序切集", 0.6, {
            print("SELFTEST sequential: \(self.controller.debugRepeatState)")
        }))

        queue.append(("随机播放：播完随机下一个", 1.5, {
            self.ensurePlaying()
            self.controller.debugChangePlaybackMode(.shuffle)
            self.controller.debugVideoViewer.debugSeekNearEnd()
            print("SELFTEST shuffle-before: \(self.controller.debugRepeatState)")
        }))

        queue.append(("检查：随机切集且不是原来那个", 0.6, {
            print("SELFTEST shuffle-after: \(self.controller.debugRepeatState)")
        }))

        queue.append(("播放中悬停进度条 50%：帧预览", 0.2, {
            self.ensurePlaying()
            self.controller.debugVideoViewer.debugSimulateSliderHover(0.5)
            print("SELFTEST preview-playing-request: \(self.controller.debugVideoViewer.debugPreviewInfo)")
        }))

        queue.append(("检查：播放中预览也有画面", 0.8, {
            print("SELFTEST preview-playing: \(self.controller.debugVideoViewer.debugPreviewInfo) player=\(self.controller.debugVideoViewer.debugInfo)")
            self.snapshot("18b-播放中帧预览.png")
            self.controller.debugVideoViewer.debugSimulateSliderHover(nil)
        }))

        // MARK: 暂停时的截图按钮

        queue.append(("播放中：截图按钮应隐藏", 0.3, {
            print("SELFTEST shot-button-playing: \(self.controller.debugVideoViewer.debugScreenshotButtonInfo) folderExistedBefore=\(FileManager.default.fileExists(atPath: self.screenshotFolder.path))")
        }))

        queue.append(("暂停：截图按钮应出现", 0.8, {
            if self.controller.debugVideoViewer.isPlaying {
                self.controller.togglePlaybackAction()
            }
            print("SELFTEST shot-button-paused: \(self.controller.debugVideoViewer.debugScreenshotButtonInfo)")
            self.snapshot("20-暂停出现截图按钮.png")
        }))

        queue.append(("点截图按钮：截当前画面", 0.5, {
            self.controller.debugVideoViewer.debugCaptureScreenshot()
        }))

        queue.append(("检查：PNG 已存进 下载/PlayerX", 1.4, {
            let folder = self.screenshotFolder
            let exists = FileManager.default.fileExists(atPath: folder.path)
            let names = self.screenshotNames()
            print("SELFTEST shot-saved: folderExists=\(exists) names=\(names) info=\(names.last.map { self.pngInfo(folder.appendingPathComponent($0)) } ?? "-") last=\(self.controller.debugVideoViewer.debugScreenshotButtonInfo)")
            if let name = names.last {
                print("SELFTEST shot-name-format: \(name) ok=\(self.isValidScreenshotName(name))")
            }
            self.snapshot("21-截图保存提示.png")
        }))

        queue.append(("再点一次：不能覆盖同名文件", 0.5, {
            self.controller.debugVideoViewer.debugCaptureScreenshot()
        }))

        queue.append(("检查：两份都在且名字合规", 1.4, {
            let folder = self.screenshotFolder
            let names = self.screenshotNames()
            print("SELFTEST shot-twice: count=\(names.count) names=\(names) allValid=\(names.allSatisfy { self.isValidScreenshotName($0) }) sizes=\(names.map { self.pngInfo(folder.appendingPathComponent($0)) })")
        }))

        queue.append(("音量：30%", 0.8, {
            self.controller.debugChangePlaybackMode(.loopSingle)
            self.controller.debugVideoViewer.debugSetVolume(0.3)
            print("SELFTEST volume-30: \(self.controller.debugVideoViewer.debugInfo)")
            self.snapshot("17-音量与循环图标.png")
        }))

        queue.append(("音量：静音 / 恢复", 0.4, {
            self.controller.debugVideoViewer.debugToggleMute()
            print("SELFTEST muted: \(self.controller.debugVideoViewer.debugInfo)")
            self.controller.debugVideoViewer.debugToggleMute()
            print("SELFTEST unmuted: \(self.controller.debugVideoViewer.debugInfo)")
        }))

        queue.append(("键盘 ↑ / ↓ 调音量（不改倍速）", 0.6, {
            self.controller.debugVideoViewer.debugSetVolume(0.5)
            let rateBefore = self.controller.debugVideoViewer.debugInfo
            let up1 = self.sendKey(126)
            let up2 = self.sendKey(126)
            let down = self.sendKey(125)
            print("SELFTEST volume-keys: handled=\(up1)/\(up2)/\(down) before=[\(rateBefore)] after=[\(self.controller.debugVideoViewer.debugInfo)]")
            self.snapshot("17b-音量键盘调节.png")
        }))

        queue.append(("鼠标点击 4 个播放顺序图标", 0.5, {
            for index in [0, 1, 3, 2] {
                self.controller.debugVideoViewer.debugClickRepeatSegment(index)
                print("SELFTEST click-segment \(index): \(self.controller.debugRepeatState) ui=\(self.controller.debugVideoViewer.debugInfo)")
            }
            self.controller.debugChangePlaybackMode(.sequential)
            self.snapshot("18-播放顺序图标.png")
        }))

        queue.append(("顶部拖动条：检查各处命中哪个视图", 0.4, {
            print("SELFTEST hittest: \(self.controller.debugHitTestReport())")
            self.snapshot("17-顶部拖动区.png")
        }))

        queue.append(("截图：最小宽度下的视频工具栏", 1.0, {
            self.controller.debugResize(width: 1020, height: 640)
            self.snapshot("15-视频工具栏最小宽度.png")
            self.controller.debugResize(width: 1240, height: 800)
        }))

        queue.append(("最小窗口下的图片工具栏", 0.9, {
            self.controller.debugOpen([self.photosDir])
            self.controller.debugSelectExtension("gif")
            self.controller.debugResize(width: 1040, height: 640)
            print("SELFTEST resized: \(self.controller.debugSummary)")
        }))

        queue.append(("截图：最小窗口", 0.5, {
            self.snapshot("11-最小窗口.png")
        }))

        // MARK: MP3 音频

        queue.append(("打开音频文件夹（MP3）", 2.0, {
            guard let audioDir = self.audioDir else {
                print("SELFTEST audio: skipped (no PLAYERX_SELFTEST_AUDIO)")
                return
            }
            self.controller.debugOpen([audioDir])
            self.controller.debugSetMode(.audio)
            print("SELFTEST audio-open: \(self.controller.debugSummary) order=\(self.controller.debugListOrder) selection=\(self.controller.debugSidebarSelection)")
        }))

        queue.append(("截图：MP3 音频播放中", 0.6, {
            let viewer = self.controller.debugVideoViewer
            print("SELFTEST audio-playing: info=[\(viewer.debugInfo)] zoom=[\(viewer.debugZoomInfo)] isPlaying=\(viewer.isPlaying)")
            self.snapshot("23-音频播放.png")
        }))

        queue.append(("音频：点画面不暂停", 0.5, {
            guard self.audioDir != nil else { return }
            let viewer = self.controller.debugVideoViewer
            self.ensurePlaying()
            print("SELFTEST audio-stage-click: \(viewer.debugClickStageCenter()) isPlaying=\(viewer.isPlaying)")
        }))

        queue.append(("音频：空格暂停（截图按钮应隐藏）", 0.6, {
            guard self.audioDir != nil else { return }
            let viewer = self.controller.debugVideoViewer
            _ = self.sendKey(49)
            print("SELFTEST audio-paused: isPlaying=\(viewer.isPlaying) \(viewer.debugInfo) shot=[\(viewer.debugScreenshotButtonInfo)]")
            self.snapshot("24-音频暂停.png")
        }))

        queue.append(("音频：再按空格继续播放", 0.5, {
            guard self.audioDir != nil else { return }
            _ = self.sendKey(49)
            print("SELFTEST audio-resume-sent: isPlaying=\(self.controller.debugVideoViewer.isPlaying) \(self.controller.debugVideoViewer.debugInfo)")
        }))

        queue.append(("检查：音频恢复播放且时间前进", 0.8, {
            guard self.audioDir != nil else { return }
            let viewer = self.controller.debugVideoViewer
            print("SELFTEST audio-resumed: isPlaying=\(viewer.isPlaying) current=\(String(format: "%.2f", viewer.debugCurrentTime)) \(viewer.debugInfo)")
        }))

        queue.append(("音频：↑ / ↓ 调音量（不改倍速）", 0.6, {
            guard self.audioDir != nil else { return }
            let viewer = self.controller.debugVideoViewer
            viewer.debugSetVolume(0.5)
            let before = viewer.debugInfo
            let up = self.sendKey(126)
            let down1 = self.sendKey(125)
            let down2 = self.sendKey(125)
            print("SELFTEST audio-volume-keys: handled=\(up)/\(down1)/\(down2) before=[\(before)] after=[\(viewer.debugInfo)]")
            viewer.debugSetVolume(0.8)
        }))

        queue.append(("切到较长的第二首（19 秒）", 1.6, {
            guard self.audioDir != nil else { return }
            self.controller.debugSelect(index: 1)
            print("SELFTEST audio-second: \(self.controller.debugSummary) \(self.controller.debugVideoViewer.debugInfo)")
        }))

        queue.append(("音频：→ 快进 10 秒", 0.9, {
            guard self.audioDir != nil else { return }
            let viewer = self.controller.debugVideoViewer
            self.markTime = viewer.debugCurrentTime
            let right = self.sendKey(124)
            print("SELFTEST audio-seek-right: handled=\(right) from=\(String(format: "%.2f", self.markTime)) immediate=\(String(format: "%.2f", viewer.debugCurrentTime))")
        }))

        queue.append(("检查：音频快进了约 10 秒（不是逐帧）", 0.6, {
            guard self.audioDir != nil else { return }
            let viewer = self.controller.debugVideoViewer
            let after = viewer.debugCurrentTime
            print("SELFTEST audio-seek-right-check: delta=\(String(format: "%.2f", after - self.markTime)) from=\(String(format: "%.2f", self.markTime)) to=\(String(format: "%.2f", after)) info=[\(viewer.debugInfo)]")
            self.markTime = after
            _ = self.sendKey(123)
        }))

        queue.append(("检查：音频 ← 快退约 10 秒", 0.7, {
            guard self.audioDir != nil else { return }
            let viewer = self.controller.debugVideoViewer
            let after = viewer.debugCurrentTime
            print("SELFTEST audio-seek-left-check: delta=\(String(format: "%.2f", after - self.markTime)) from=\(String(format: "%.2f", self.markTime)) to=\(String(format: "%.2f", after)) info=[\(viewer.debugInfo)]")
        }))

        queue.append(("切到 WAV 音频", 1.6, {
            guard self.audioDir != nil else { return }
            self.controller.debugSelectExtension("wav")
            self.ensurePlaying()
            print("SELFTEST wav-open: \(self.controller.debugSummary) order=\(self.controller.debugListOrder) info=[\(self.controller.debugVideoViewer.debugInfo)] zoom=[\(self.controller.debugVideoViewer.debugZoomInfo)]")
            self.snapshot("25-WAV音频.png")
        }))

        queue.append(("WAV：空格暂停，再按空格继续", 0.7, {
            guard self.audioDir != nil else { return }
            let viewer = self.controller.debugVideoViewer
            _ = self.sendKey(49)
            print("SELFTEST wav-paused: isPlaying=\(viewer.isPlaying) shot=[\(viewer.debugScreenshotButtonInfo)]")
            self.markTime = viewer.debugCurrentTime
            _ = self.sendKey(49)
        }))

        queue.append(("检查：WAV 恢复播放且时间前进", 0.9, {
            guard self.audioDir != nil else { return }
            let viewer = self.controller.debugVideoViewer
            let after = viewer.debugCurrentTime
            print("SELFTEST wav-resumed: isPlaying=\(viewer.isPlaying) advanced=\(after > self.markTime) from=\(String(format: "%.2f", self.markTime)) to=\(String(format: "%.2f", after)) info=[\(viewer.debugInfo)]")
        }))

        // MARK: 右键菜单：移除列表 / 移到垃圾篓

        queue.append(("准备右键测试文件（复制 3 个视频到临时目录）", 0.8, {
            self.prepareContextFixture()
            guard let dir = self.fixtureDir else { return }
            self.controller.debugOpen([dir])
            self.controller.debugSetMode(.video)
            print("SELFTEST fixture-open: \(self.controller.debugSummary) order=\(self.controller.debugListOrder)")
            print("SELFTEST fixture-files: \(self.fixtureFiles.map { $0.lastPathComponent })")
        }))

        queue.append(("右键第 2 行：菜单内容", 0.4, {
            print("SELFTEST context-menu-row1: \(self.controller.debugContextMenu(row: 1))")
        }))

        queue.append(("点菜单「移除列表」（第 2 行）", 0.5, {
            // 菜单项顺序：0 文件名 / 1 分隔线 / 2 移除列表 / 3 移到垃圾篓
            let ok = self.controller.debugPerformContextMenu(row: 1, index: 2)
            print("SELFTEST menu-remove performed=\(ok)")
        }))

        queue.append(("检查：少一项、文件仍在、仍只有一行高亮", 0.5, {
            let file2 = self.fixtureFiles.count > 1 ? self.fixtureFiles[1] : nil
            let stillThere = file2.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            print("SELFTEST after-remove: summary=\(self.controller.debugSummary) file2OnDisk=\(stillThere) order=\(self.controller.debugListOrder) selection=\(self.controller.debugSidebarSelection)")
        }))

        queue.append(("点「移除列表」当前项（第 1 行）", 0.5, {
            let ok = self.controller.debugPerformContextMenu(row: 0, index: 2)
            print("SELFTEST menu-remove-current performed=\(ok)")
        }))

        queue.append(("检查：切到下一个、被移除的文件仍在磁盘", 0.5, {
            let file1 = self.fixtureFiles.first
            let stillThere = file1.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            print("SELFTEST after-remove-current: summary=\(self.controller.debugSummary) file1OnDisk=\(stillThere) order=\(self.controller.debugListOrder) selection=\(self.controller.debugSidebarSelection) player=\(self.controller.debugVideoViewer.debugInfo)")
        }))

        queue.append(("右键剩下的一行：菜单内容", 0.3, {
            print("SELFTEST context-menu-row0: \(self.controller.debugContextMenu(row: 0))")
        }))

        queue.append(("点菜单「移到垃圾篓」（当前项）", 0.5, {
            let ok = self.controller.debugPerformContextMenu(row: 0, index: 3)
            print("SELFTEST menu-trash performed=\(ok)")
        }))

        queue.append(("检查：列表清空、文件进了废纸篓", 1.8, {
            guard let url = self.fixtureFiles.last else { return }
            let stillThere = FileManager.default.fileExists(atPath: url.path)
            let inTrash = self.trashContains(url.lastPathComponent)
            print("SELFTEST after-trash: summary=\(self.controller.debugSummary) name=\(url.lastPathComponent) sourceExists=\(stillThere) inTrash=\(inTrash)")
            self.snapshot("19-右键移除后.png")
        }))

        // MARK: 打开文件面板：系统会写“上次目录”，关掉要清干净

        queue.append(("打开文件面板（1.5 秒后自动取消）", 0.6, {
            print("SELFTEST panel-prefs-before: \(self.preferencesExists)")
            self.controller.debugOpenPanelAutoCancel(after: 1.5)
        }))

        queue.append(("检查：面板打开期间系统写了偏好", 1.6, {
            print("SELFTEST panel-prefs-open: \(self.preferencesExists) cacheDir=\(self.playerXCacheDirExists)")
        }))

        queue.append(("检查：面板关闭后偏好已被清掉", 0.8, {
            print("SELFTEST panel-prefs-after-close: \(self.preferencesExists) cacheDir=\(self.playerXCacheDirExists)")
            self.snapshot("22-面板关闭后.png")
        }))

        queue.append(("结束", 0.5, {
            self.cleanupFixture()
            print("SELFTEST END")
            self.snapshot("10-恢复.png")
            exit(0)
        }))

        runNext()
    }

    private func runNext() {
        guard !queue.isEmpty else {
            print("SELFTEST END")
            exit(0)
        }
        let step = queue.removeFirst()
        print("SELFTEST STEP: \(step.name)")
        step.block()
        DispatchQueue.main.asyncAfter(deadline: .now() + step.delay) { self.runNext() }
    }

    // MARK: 右键菜单测试素材

    private func prepareContextFixture() {
        let stamp = Int(Date().timeIntervalSince1970)
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("px-context-\(stamp)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let contents = (try? FileManager.default.contentsOfDirectory(at: videosDir, includingPropertiesForKeys: nil)) ?? []
        let mp4s = contents
            .filter { $0.pathExtension.lowercased() == "mp4" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

        var files: [URL] = []
        for index in 0..<3 where !mp4s.isEmpty {
            let source = mp4s[index % mp4s.count]
            let target = dir.appendingPathComponent("右键测试\(index + 1)-\(stamp).mp4")
            try? FileManager.default.removeItem(at: target)
            try? FileManager.default.copyItem(at: source, to: target)
            if FileManager.default.fileExists(atPath: target.path) { files.append(target) }
        }
        fixtureDir = dir
        fixtureFiles = files
        print("SELFTEST fixture: dir=\(dir.path) files=\(files.map { $0.lastPathComponent })")
    }

    // MARK: 偏好 / 缓存痕迹检查

    private var playerXPrefsPath: String {
        NSHomeDirectory() + "/Library/Preferences/com.playerx.app.plist"
    }

    private var preferencesExists: String {
        FileManager.default.fileExists(atPath: playerXPrefsPath) ? "有" : "无"
    }

    private var playerXCacheDirExists: String {
        let temp = FileManager.default.temporaryDirectory
        let url = temp.deletingLastPathComponent().appendingPathComponent("C/com.playerx.app")
        return FileManager.default.fileExists(atPath: url.path) ? "有" : "无"
    }

    // MARK: 截图相关

    private var screenshotFolder: URL {
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads")
        return downloads.appendingPathComponent("PlayerX", isDirectory: true)
    }

    private func screenshotNames() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: screenshotFolder.path)) ?? []
        return names.filter { $0.hasSuffix(".png") }.sorted()
    }

    /// yyyyMMddHHmmss.png（重复点击时才允许 -2、-3 后缀）
    private func isValidScreenshotName(_ name: String) -> Bool {
        let base = name.hasSuffix(".png") ? String(name.dropLast(4)) : name
        let core = base.split(separator: "-").first.map(String.init) ?? base
        guard core.count == 14, core.allSatisfy({ $0.isNumber }) else { return false }
        if base == core { return true }
        let suffix = base.dropFirst(core.count + 1)
        return Int(suffix) != nil && Int(suffix)! >= 2
    }

    private func pngInfo(_ url: URL) -> String {
        guard let data = try? Data(contentsOf: url), let rep = NSBitmapImageRep(data: data) else { return "unreadable" }
        return "\(rep.pixelsWide)x\(rep.pixelsHigh)/\(data.count)B"
    }

    private func trashContains(_ name: String) -> Bool {
        let trash = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".Trash")
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: trash.path)) ?? []
        if contents.contains(name) { return true }
        let base = (name as NSString).deletingPathExtension
        return contents.contains { $0.hasPrefix(base) && $0.hasSuffix(".mp4") }
    }

    /// 收尾：删掉测试目录，以及刚进废纸篓的那份测试副本（是脚本自己生成的，不碰用户文件）
    private func cleanupFixture() {
        if let dir = fixtureDir {
            try? FileManager.default.removeItem(at: dir)
        }
        fixtureDir = nil
        let trash = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".Trash")
        for file in fixtureFiles {
            let name = file.lastPathComponent
            let base = (name as NSString).deletingPathExtension
            let contents = (try? FileManager.default.contentsOfDirectory(atPath: trash.path)) ?? []
            for entry in contents where entry == name || (entry.hasPrefix(base) && entry.hasSuffix(".mp4")) {
                try? FileManager.default.removeItem(at: trash.appendingPathComponent(entry))
            }
        }
        fixtureFiles = []
    }

    private func ensurePlaying() {        if !controller.debugVideoViewer.isPlaying {
            controller.togglePlaybackAction()
        }
    }

    private func sendKey(_ keyCode: UInt16) -> Bool {
        guard let window = controller.window,
              let event = NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                characters: "",
                charactersIgnoringModifiers: "",
                isARepeat: false,
                keyCode: keyCode
              ) else { return false }
        return controller.handleKeyDown(event)
    }

    // MARK: 截图

    private func snapshot(_ name: String) {
        guard let window = controller.window, let view = window.contentView else { return }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        let url = outDir.appendingPathComponent(name)
        try? data.write(to: url)
        print("SELFTEST snapshot: \(name) \(Int(rep.pixelsWide))x\(Int(rep.pixelsHigh))")
    }
}
