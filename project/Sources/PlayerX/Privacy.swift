import AppKit

/// 应用不做任何持久化：这里负责把系统替我们写下的痕迹清掉
enum AppPrivacy {
    static var bundleID: String { Bundle.main.bundleIdentifier ?? "com.playerx.app" }

    static var preferencesFile: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/\(bundleID).plist")
    }

    /// 清掉偏好域（打开文件面板时系统会写入“上次目录”这类信息）
    static func wipeDefaults() {
        let defaults = UserDefaults.standard
        defaults.removePersistentDomain(forName: bundleID)
        CFPreferencesAppSynchronize(bundleID as CFString)
        try? FileManager.default.removeItem(at: preferencesFile)
    }

    /// 系统图形栈会在用户缓存层按 bundle id 建目录写 GPU 着色器缓存（$TMPDIR/../C/<bundleID>），
    /// 不属于「用户内容」，但确实是按本应用名字落盘的，退出时一起清掉。
    static var perUserCacheFolder: URL? {
        let temp = FileManager.default.temporaryDirectory
        guard temp.path.contains("/var/folders/") else { return nil }
        let base = temp.deletingLastPathComponent()
        guard base.lastPathComponent.count > 1 else { return nil }
        return base.appendingPathComponent("C").appendingPathComponent(bundleID)
    }

    /// 连同可能存在的缓存 / 状态目录一起清掉
    static func wipeEverything() {
        wipeDefaults()

        let home = FileManager.default.homeDirectoryForCurrentUser
        var candidates = [
            home.appendingPathComponent("Library/Saved Application State/\(bundleID).savedState"),
            home.appendingPathComponent("Library/Caches/\(bundleID)"),
            home.appendingPathComponent("Library/Application Support/\(bundleID)"),
            home.appendingPathComponent("Library/HTTPStorages/\(bundleID)"),
            home.appendingPathComponent("Library/WebKit/\(bundleID)"),
            home.appendingPathComponent("Library/Containers/\(bundleID)")
        ]
        if let perUserCache = perUserCacheFolder { candidates.append(perUserCache) }
        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
