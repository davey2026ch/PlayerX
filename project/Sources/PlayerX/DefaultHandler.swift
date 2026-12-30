import AppKit
import UniformTypeIdentifiers

/// 把 PlayerX 注册为系统默认的图片 / 视频 / 音频打开方式
enum DefaultHandler {
    /// 具体格式在前，umbrella 类型兜底，保证未知的图片/视频类型也交给 PlayerX
    static let types: [UTType] = [
        .jpeg, .png, .gif, .heic, .heif, .tiff, .bmp, .webP,
        .mp3, .wav,
        .mpeg4Movie, .quickTimeMovie, .movie
    ]

    struct Result {
        var applied: [String] = []
        var confirmed: [String] = []
        var mismatched: [(type: String, handler: String)] = []
        var isComplete: Bool { mismatched.isEmpty && !applied.isEmpty }
    }

    static var appBundleURL: URL { Bundle.main.bundleURL }

    static var appName: String { appBundleURL.deletingPathExtension().lastPathComponent }

    static var isInstalledInApplications: Bool {
        appBundleURL.path.hasPrefix("/Applications/")
    }

    /// 提交关联（系统接口不返回错误，效果需要稍后回读确认）
    @discardableResult
    static func apply() -> Result {
        var result = Result()
        let appURL = appBundleURL
        for type in types {
            NSWorkspace.shared.setDefaultApplication(at: appURL, toOpen: type)
            result.applied.append(type.identifier)
        }
        return result
    }

    /// 回读系统当前的默认程序；LaunchServices 有缓存，建议提交后延迟调用
    static func verify(_ result: inout Result) {
        result.confirmed = []
        result.mismatched = []
        for type in types {
            let handler = NSWorkspace.shared.urlForApplication(toOpen: type)
            let name = handler?.deletingPathExtension().lastPathComponent ?? "未知"
            if isCurrentApp(handler) {
                result.confirmed.append(type.identifier)
            } else {
                result.mismatched.append((type.identifier, name))
            }
        }
    }

    static func isCurrentApp(_ url: URL?) -> Bool {
        guard let url else { return false }
        let target = url.resolvingSymlinksInPath().standardizedFileURL.path
        let selfPath = appBundleURL.resolvingSymlinksInPath().standardizedFileURL.path
        return target == selfPath
    }

    static func summaryLine() -> String {
        let samples: [UTType] = [.jpeg, .png, .gif, .heic, .mp3, .wav, .mpeg4Movie]
        return samples.map { type in
            let ext = type.preferredFilenameExtension ?? type.identifier
            let handler = NSWorkspace.shared.urlForApplication(toOpen: type)?
                .deletingPathExtension().lastPathComponent ?? "未知"
            return "\(ext) → \(handler)"
        }.joined(separator: "\n")
    }
}
