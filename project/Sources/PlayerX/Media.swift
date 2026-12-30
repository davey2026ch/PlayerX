import AppKit
import ImageIO

// MARK: - 媒体类型

enum MediaKind {
    case image
    case video
    case audio

    var displayName: String {
        switch self {
        case .image: return "图片"
        case .video: return "视频"
        case .audio: return "音频"
        }
    }

    var listTitle: String {
        switch self {
        case .image: return "图片列表"
        case .video: return "视频列表"
        case .audio: return "音频列表"
        }
    }

    var openPanelTitle: String {
        switch self {
        case .image: return "打开图片"
        case .video: return "打开视频"
        case .audio: return "打开音频"
        }
    }

    /// 视频和音频都用播放器播放（空格暂停、方向键快进等）
    var isPlayable: Bool { self != .image }
}

struct MediaItem: Equatable {
    let url: URL
    let kind: MediaKind

    var name: String { url.lastPathComponent }

    var kindText: String {
        let ext = url.pathExtension.uppercased()
        return ext.isEmpty ? "文件" : ext
    }

    var sizeText: String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard bytes > 0 else { return "" }
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    var subtitle: String {
        let size = sizeText
        return size.isEmpty ? kindText : "\(kindText) · \(size)"
    }
}

// MARK: - 目录扫描

enum MediaScanner {
    static let imageExtensions: Set<String> = [
        "jpg", "jpeg", "png", "gif", "heic", "heif", "tif", "tiff",
        "bmp", "webp", "jp2", "j2k", "ico", "icns", "pbm", "pgm", "ppm", "tga"
    ]

    static let videoExtensions: Set<String> = [
        "mp4", "m4v", "mov"
    ]

    static let audioExtensions: Set<String> = [
        "mp3", "wav"
    ]

    static func extensions(for kind: MediaKind) -> Set<String> {
        switch kind {
        case .image: return imageExtensions
        case .video: return videoExtensions
        case .audio: return audioExtensions
        }
    }

    static func kind(for url: URL) -> MediaKind {
        let ext = url.pathExtension.lowercased()
        if videoExtensions.contains(ext) { return .video }
        if audioExtensions.contains(ext) { return .audio }
        return .image
    }

    static func isSupported(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return imageExtensions.contains(ext) || videoExtensions.contains(ext) || audioExtensions.contains(ext)
    }

    /// 按文件名自然排序（中文、数字按人习惯比较；同名时再按完整路径）
    static func sortedByName(_ items: [MediaItem]) -> [MediaItem] {
        items.sorted { lhs, rhs in
            let result = lhs.name.localizedStandardCompare(rhs.name)
            if result == .orderedSame {
                return lhs.url.path.localizedStandardCompare(rhs.url.path) == .orderedAscending
            }
            return result == .orderedAscending
        }
    }

    /// 列出与给定文件同一目录下的所有同类媒体文件（按文件名自然排序）
    static func siblings(of url: URL, kind: MediaKind) -> [MediaItem] {
        let folder = url.deletingLastPathComponent()
        return items(in: folder, kind: kind)
    }

    static func items(in folder: URL, kind: MediaKind) -> [MediaItem] {
        let allowed = extensions(for: kind)
        let keys: [URLResourceKey] = [.isRegularFileKey]
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }

        return contents
            .filter { allowed.contains($0.pathExtension.lowercased()) }
            .filter { (try? $0.resourceValues(forKeys: Set(keys)).isRegularFile) ?? false }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map { MediaItem(url: $0, kind: kind) }
    }


    /// 递归扫描文件夹（支持多层子文件夹），图片与视频都收集
    static func recursiveItems(in folder: URL) -> [MediaItem] {
        let keys: [URLResourceKey] = [.isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(
            at: folder,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }

        var result: [MediaItem] = []
        for case let url as URL in enumerator {
            guard isSupported(url) else { continue }
            guard (try? url.resourceValues(forKeys: Set(keys)).isRegularFile) == true else { continue }
            result.append(MediaItem(url: url, kind: kind(for: url)))
        }
        return result.sorted { $0.url.path.localizedStandardCompare($1.url.path) == .orderedAscending }
    }

    /// 收集拖入的路径：文件夹递归展开，单个文件按类型识别
    static func collectDeep(from urls: [URL]) -> [MediaItem] {
        var result: [MediaItem] = []
        for url in urls {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { continue }
            if isDirectory.boolValue {
                result.append(contentsOf: recursiveItems(in: url))
            } else if isSupported(url) {
                result.append(MediaItem(url: url, kind: kind(for: url)))
            }
        }
        return result
    }

    /// 展开用户拖入/选中的路径：目录则扫描其中的媒体文件
    static func collect(from urls: [URL]) -> [MediaItem] {
        var result: [MediaItem] = []
        for url in urls {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { continue }
            if isDirectory.boolValue {
                let images = items(in: url, kind: .image)
                let videos = items(in: url, kind: .video)
                let audios = items(in: url, kind: .audio)
                if !images.isEmpty {
                    result.append(contentsOf: images)
                } else if !videos.isEmpty {
                    result.append(contentsOf: videos)
                } else if !audios.isEmpty {
                    result.append(contentsOf: audios)
                }
            } else if isSupported(url) {
                result.append(MediaItem(url: url, kind: kind(for: url)))
            }
        }
        return result
    }
}

// MARK: - 图片解码

enum ImageDecoder {
    /// 静态图（含动图首帧），保留 EXIF 方向
    static func stillImage(url: URL) -> CGImage? {
        if let image = NSImage(contentsOf: url),
           let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return cg
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    static func pixelSize(url: URL) -> CGSize? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Double,
              let h = props[kCGImagePropertyPixelHeight] as? Double else { return nil }
        return CGSize(width: w, height: h)
    }
}

// MARK: - 时间格式

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "00:00" }
    let total = Int(seconds.rounded(.down))
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    if h > 0 {
        return String(format: "%d:%02d:%02d", h, m, s)
    }
    return String(format: "%02d:%02d", m, s)
}
