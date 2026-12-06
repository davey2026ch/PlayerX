import Foundation

// MARK: - 当前版本

enum AppVersion {
    static var current: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    }

    /// 把 "v1.5.0" / "1.5.0-beta" 解析成 [1, 5, 0]
    static func parse(_ raw: String) -> [Int]? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text.hasPrefix("v") { text.removeFirst() }
        let head = String(text.prefix { $0.isNumber || $0 == "." })
        guard !head.isEmpty else { return nil }
        let parts = head.split(separator: ".").map { Int($0) }
        guard parts.allSatisfy({ $0 != nil }) else { return nil }
        return parts.compactMap { $0 }
    }

    static func isNewer(_ lhs: [Int], than rhs: [Int]) -> Bool {
        for index in 0..<max(lhs.count, rhs.count) {
            let a = index < lhs.count ? lhs[index] : 0
            let b = index < rhs.count ? rhs[index] : 0
            if a != b { return a > b }
        }
        return false
    }
}

// MARK: - 检查更新（只读 Gitee Release）

struct UpdateRelease {
    let version: String
    let tag: String
    let notes: String
    let pageURL: URL
    let downloadURL: URL
}

enum UpdateCheckResult {
    case upToDate(current: String)
    case available(UpdateRelease)
    case failure(String)
}

final class UpdateChecker {
    static let owner = "mrpu2020"
    static let repo = "playerx"

    static var pageURL: URL {
        URL(string: "https://gitee.com/\(owner)/\(repo)/releases")!
    }

    static var apiURL: URL {
        URL(string: "https://gitee.com/api/v5/repos/\(owner)/\(repo)/releases?per_page=50")!
    }

    /// 匿名读取 Gitee 的 Release 列表，不内置任何令牌；会话使用 ephemeral 配置，不写磁盘缓存。
    static func check(
        current: String = AppVersion.current,
        timeout: TimeInterval = 12,
        completion: @escaping (UpdateCheckResult) -> Void
    ) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration)

        var request = URLRequest(url: apiURL)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("PlayerX/\(current)", forHTTPHeaderField: "User-Agent")

        session.dataTask(with: request) { data, response, error in
            defer { session.finishTasksAndInvalidate() }

            let finish: (UpdateCheckResult) -> Void = { result in
                DispatchQueue.main.async { completion(result) }
            }

            if let error = error as? URLError {
                switch error.code {
                case .notConnectedToInternet, .networkConnectionLost:
                    finish(.failure("没有网络连接，请稍后再试"))
                case .timedOut:
                    finish(.failure("连接 Gitee 超时，请稍后再试"))
                default:
                    finish(.failure("无法连接 Gitee，请稍后再试"))
                }
                return
            }
            if error != nil {
                finish(.failure("无法连接 Gitee，请稍后再试"))
                return
            }
            guard let http = response as? HTTPURLResponse else {
                finish(.failure("更新服务器无响应"))
                return
            }
            guard http.statusCode == 200 else {
                finish(.failure("更新服务器返回 \(http.statusCode)"))
                return
            }
            guard
                let data,
                let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
            else {
                finish(.failure("更新数据格式无法识别"))
                return
            }
            finish(latestRelease(from: items, current: current))
        }.resume()
    }

    /// 从 Release 列表里挑出比当前版本更高的最新一条（纯函数，便于自检）
    static func latestRelease(from items: [[String: Any]], current: String) -> UpdateCheckResult {
        guard let currentParts = AppVersion.parse(current) else {
            return .failure("当前版本号无法解析")
        }

        var best: (parts: [Int], release: UpdateRelease)?

        for item in items {
            if item["prerelease"] as? Bool == true { continue }
            guard
                let tag = item["tag_name"] as? String,
                let parts = AppVersion.parse(tag),
                AppVersion.isNewer(parts, than: currentParts)
            else { continue }
            if let best, !AppVersion.isNewer(parts, than: best.parts) { continue }

            let page = (item["html_url"] as? String).flatMap(URL.init(string:)) ?? pageURL
            var download = page
            if let assets = item["assets"] as? [[String: Any]] {
                let dmg = assets.first {
                    ((($0["name"] as? String) ?? "").lowercased()).hasSuffix(".dmg")
                }
                if let raw = dmg?["browser_download_url"] as? String, let url = URL(string: raw) {
                    download = url
                }
            }

            let name = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            best = (parts, UpdateRelease(
                version: name,
                tag: tag,
                notes: item["body"] as? String ?? "",
                pageURL: page,
                downloadURL: download
            ))
        }

        if let best { return .available(best.release) }
        return .upToDate(current: current)
    }
}

// MARK: - 下载安装包

struct UpdateDownloadError: Error {
    let message: String
}

final class UpdateDownloader: NSObject, URLSessionDownloadDelegate {
    private var session: URLSession?
    private var targetURL: URL?
    private var progressHandler: ((Double) -> Void)?
    private var completionHandler: ((Result<URL, UpdateDownloadError>) -> Void)?
    private var finished = false

    func download(
        from url: URL,
        progress: @escaping (Double) -> Void,
        completion: @escaping (Result<URL, UpdateDownloadError>) -> Void
    ) {
        progressHandler = progress
        completionHandler = completion

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("PlayerXUpdate-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent("PlayerX.dmg")
        targetURL = target

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 300
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.urlCache = nil

        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        self.session = session
        session.downloadTask(with: URLRequest(url: url)).resume()
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let ratio = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        let handler = progressHandler
        DispatchQueue.main.async { handler?(min(max(ratio, 0), 1)) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let targetURL else { return }
        do {
            try? FileManager.default.removeItem(at: targetURL)
            try FileManager.default.moveItem(at: location, to: targetURL)
        } catch {
            finish(.failure(UpdateDownloadError(message: "保存安装包失败")))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            if (error as? URLError)?.code == .cancelled { return }
            finish(.failure(UpdateDownloadError(message: "下载失败，请稍后再试")))
            return
        }
        guard let targetURL, FileManager.default.fileExists(atPath: targetURL.path) else {
            finish(.failure(UpdateDownloadError(message: "下载未完成，请稍后再试")))
            return
        }
        finish(.success(targetURL))
    }

    private func finish(_ result: Result<URL, UpdateDownloadError>) {
        guard !finished else { return }
        finished = true
        session?.finishTasksAndInvalidate()
        session = nil
        let handler = completionHandler
        completionHandler = nil
        progressHandler = nil
        DispatchQueue.main.async { handler?(result) }
    }
}

