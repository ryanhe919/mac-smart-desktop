// 实现受控组件背景图资产落盘、魔数与体积校验、受控选图与孤儿文件垃圾回收。
import AppKit
import CoreImage
import CryptoKit
import Foundation
import OSLog
import SmartDesktopCore
import UniformTypeIdentifiers

/// 实现 WidgetAssetStoring 协议，管理组件背景图预烘焙缓存、光学元数据提取与孤儿清理。
public actor WidgetAssetStore: WidgetAssetStoring {
    public nonisolated let storageDirectory: URL

    let ciContext: CIContext
    private let localFilePicker: @MainActor @Sendable () -> URL?
    private let logger = AppLogger.logger(for: .appearance)

    /// 使用可选自定义资产目录与可注入本地选图器初始化受控组件背景图资产库。
    public init(
        storageDirectory: URL = WidgetAssetStore.defaultStorageDirectory(),
        localFilePicker: (@MainActor @Sendable () -> URL?)? = nil
    ) {
        self.storageDirectory = storageDirectory
        ciContext = CIContext()
        self.localFilePicker = localFilePicker ?? WidgetAssetStore.defaultOpenImagePanel
    }

    /// 返回应用支持目录下存储组件预模糊背景图的默认受控目录地址。
    public nonisolated static func defaultStorageDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent(CoreConstants.applicationSupportDirectoryName, isDirectory: true)
            .appendingPathComponent(CoreConstants.widgetAssetsDirectoryName, isDirectory: true)
    }

    /// 校验图像魔数与 24 MB 上限后离屏降采样、预烘焙模糊、提取光学元数据并原子落盘。
    public func storeBackdropImage(
        data: Data,
        blurRadiusPx: Double
    ) async throws -> StoredWidgetBackdropAsset {
        try validateImageBytes(data)
        try FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
        let clampedBlur = clampBlurRadius(blurRadiusPx)
        let lowResImage = try downsampleToLowResCGImage(from: data)
        let rawHash = computeShortContentHash(for: data)
        try persistRawThumbnailIfNeeded(lowResImage, rawHash: rawHash)
        return try bakeAndPersistAsset(
            from: lowResImage,
            rawHash: rawHash,
            blurRadiusPx: clampedBlur
        )
    }

    /// 基于同目录低清原图缓存按新模糊半径快速重烘焙背景图并返回最新受控资产引用。
    public func reblurBackdropAsset(
        assetRef: String,
        blurRadiusPx: Double
    ) async throws -> StoredWidgetBackdropAsset {
        guard Self.isValidAssetFilename(assetRef) else {
            throw SmartDesktopError.invalidParams("Invalid backdrop assetRef '\(assetRef)'")
        }
        let rawHash = Self.extractRawHash(from: assetRef)
        let sourceURL = try resolveReblurSourceURL(assetRef: assetRef, rawHash: rawHash)
        let sourceData: Data
        do {
            sourceData = try Data(contentsOf: sourceURL)
        } catch {
            throw SmartDesktopError.actionFailed("Failed reading cached backdrop image: \(error.localizedDescription)")
        }
        let lowResImage = try downsampleToLowResCGImage(from: sourceData)
        return try bakeAndPersistAsset(
            from: lowResImage,
            rawHash: rawHash,
            blurRadiusPx: clampBlurRadius(blurRadiusPx)
        )
    }

    /// 在主线程拉起受控 NSOpenPanel 选取本地图像并预烘焙落盘，用户取消时返回 nil。
    public func pickLocalBackdropImage(blurRadiusPx: Double) async throws -> StoredWidgetBackdropAsset? {
        let picker = localFilePicker
        let selectedURL = await MainActor.run {
            picker()
        }
        guard let selectedURL else {
            return nil
        }
        let data = try readBoundedLocalImage(at: selectedURL)
        return try await storeBackdropImage(data: data, blurRadiusPx: blurRadiusPx)
    }

    /// 扫描资产目录回收未被活跃组件、历史抽屉、默认外观与撤销栈引用的孤儿文件。
    @discardableResult
    public func pruneOrphanAssets(referencedAssetRefs: Set<String>) async -> Int {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: storageDirectory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: []
        ) else {
            return 0
        }
        let referencedRawHashes = Set(referencedAssetRefs.map(Self.extractRawHash(from:)))
        var removedCount = 0
        for url in entries {
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey])
            guard values?.isRegularFile == true else {
                continue
            }
            if shouldRemoveAssetEntry(
                filename: url.lastPathComponent,
                referencedAssetRefs: referencedAssetRefs,
                referencedRawHashes: referencedRawHashes
            ) {
                try? FileManager.default.removeItem(at: url)
                removedCount += 1
            }
        }
        if removedCount > 0 {
            logger.info("Pruned \(removedCount, privacy: .public) orphan widget backdrop asset file(s)")
        }
        return removedCount
    }

    /// 校验文件名是否严格满足单段受控背景图资产正则规范。
    public nonisolated static func isValidAssetFilename(_ filename: String) -> Bool {
        !filename.contains("/")
            && filename.range(of: CoreConstants.widgetAssetIdRegexPattern, options: .regularExpression) != nil
    }

    /// 从受控资产文件名提取前缀内容哈希以关联低清原图缓存与孤儿清理。
    nonisolated static func extractRawHash(from assetRef: String) -> String {
        let stem = URL(fileURLWithPath: assetRef).deletingPathExtension().lastPathComponent
        if let range = stem.range(of: AppConstants.widgetAssetBlurTokenSeparator) {
            return String(stem[..<range.lowerBound])
        }
        return stem
    }

    /// 在主线程拉起仅限栅格图像类型的 macOS 原生文件选择面板。
    @MainActor
    private static func defaultOpenImagePanel() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.png, .jpeg, .webP, .heic]
        panel.message = AppConstants.widgetAssetOpenPanelMessage
        panel.prompt = AppConstants.widgetAssetOpenPanelPrompt
        NSApplication.shared.activate(ignoringOtherApps: true)
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// 校验本地选中文件为常规文件且体积不超过 24 MB 后安全读取字节。
    private func readBoundedLocalImage(at url: URL) throws -> Data {
        let canonical = url.resolvingSymlinksInPath().standardizedFileURL
        let values: URLResourceValues
        do {
            values = try canonical.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        } catch {
            throw SmartDesktopError.actionFailed("Selected backdrop image is unreadable")
        }
        guard values.isRegularFile == true else {
            throw SmartDesktopError.invalidParams("Selected path is not a regular image file")
        }
        if let size = values.fileSize, size > CoreConstants.widgetAssetMaxBytes {
            throw SmartDesktopError.invalidParams("Selected backdrop image exceeds 24 MB limit")
        }
        do {
            return try Data(contentsOf: canonical)
        } catch {
            throw SmartDesktopError.actionFailed("Failed reading selected image: \(error.localizedDescription)")
        }
    }

    /// 在单一信任边界校验输入图像字节体积区间与 PNG、JPEG、WebP 或 HEIC 魔数头。
    private func validateImageBytes(_ data: Data) throws {
        let minBytes = CoreConstants.widgetAssetMinBytes
        let maxBytes = CoreConstants.widgetAssetMaxBytes
        guard data.count >= minBytes, data.count <= maxBytes else {
            throw SmartDesktopError.invalidParams(
                "Backdrop image size \(data.count) bytes is outside \(minBytes)...\(maxBytes)"
            )
        }
        guard hasSupportedImageMagic(in: data) else {
            throw SmartDesktopError.invalidParams("Unsupported backdrop image format header")
        }
    }

    /// 判断输入数据头是否匹配 PNG、JPEG、WebP 或 HEIC 魔数字节签名。
    private func hasSupportedImageMagic(in data: Data) -> Bool {
        if matchesBytes(CoreConstants.wallpaperPNGMagicBytes, at: 0, in: data) {
            return true
        }
        if matchesBytes(CoreConstants.wallpaperJPEGMagicBytes, at: 0, in: data) {
            return true
        }
        if data.count >= CoreConstants.wallpaperWebPMinHeaderBytes,
           matchesBytes(CoreConstants.wallpaperWebPRIFFMagicBytes, at: 0, in: data),
           matchesBytes(
               CoreConstants.wallpaperWebPTypeMagicBytes,
               at: CoreConstants.wallpaperWebPTypeOffset,
               in: data
           ) {
            return true
        }
        return matchesHEICHeader(in: data)
    }

    /// 校验 ISO BMFF 文件头是否声明允许的 HEIC 图像品牌。
    private func matchesHEICHeader(in data: Data) -> Bool {
        guard data.count >= AppConstants.widgetAssetHEICMinHeaderBytes,
              matchesBytes(AppConstants.widgetAssetHEICFtypBytes, at: AppConstants.widgetAssetHEICFtypOffset, in: data)
        else {
            return false
        }
        let brandStart = data.index(data.startIndex, offsetBy: CoreConstants.wallpaperWebPTypeOffset)
        let brandEnd = data.index(brandStart, offsetBy: AppConstants.widgetAssetHEICFtypBytes.count)
        guard let brand = String(data: data[brandStart ..< brandEnd], encoding: .ascii)?.lowercased() else {
            return false
        }
        return AppConstants.widgetAssetHEICBrands.contains(brand)
    }

    /// 校验字节流指定偏移处是否精确匹配目标签名数组。
    private func matchesBytes(_ signature: [UInt8], at offset: Int, in data: Data) -> Bool {
        guard offset >= 0, data.count >= offset + signature.count else {
            return false
        }
        let start = data.index(data.startIndex, offsetBy: offset)
        for (idx, expected) in signature.enumerated() {
            if data[data.index(start, offsetBy: idx)] != expected {
                return false
            }
        }
        return true
    }

    /// 定位重模糊优先使用的低清原图缓存地址，缺失时安全回退至既有资产文件。
    private func resolveReblurSourceURL(assetRef: String, rawHash: String) throws -> URL {
        let rawName = "\(AppConstants.widgetAssetRawFilePrefix)\(rawHash).\(AppConstants.widgetAssetRawFileExtension)"
        let rawURL = storageDirectory.appendingPathComponent(rawName)
        if FileManager.default.fileExists(atPath: rawURL.path) {
            return try ensureInsideStorageDirectory(rawURL)
        }
        let fallbackURL = storageDirectory.appendingPathComponent(assetRef)
        guard FileManager.default.fileExists(atPath: fallbackURL.path) else {
            throw SmartDesktopError.invalidParams("Backdrop asset '\(assetRef)' not found in store")
        }
        return try ensureInsideStorageDirectory(fallbackURL)
    }

    /// 解析软链接并断言目标文件严格位于受控资产根目录前缀内。
    private func ensureInsideStorageDirectory(_ url: URL) throws -> URL {
        let resolvedRoot = storageDirectory.standardizedFileURL.resolvingSymlinksInPath()
        let canonical = url.standardizedFileURL.resolvingSymlinksInPath()
        let prefix = resolvedRoot.path.hasSuffix("/") ? resolvedRoot.path : resolvedRoot.path + "/"
        guard canonical.path.hasPrefix(prefix) else {
            throw SmartDesktopError.invalidParams("Backdrop asset escapes storage directory")
        }
        return canonical
    }

    /// 计算输入图像字节的十六位小写 SHA-256 十六进制内容哈希。
    private func computeShortContentHash(for data: Data) -> String {
        let digest = SHA256.hash(data: data)
        let fullHex = digest.map { String(format: "%02x", $0) }.joined()
        return String(fullHex.prefix(AppConstants.widgetAssetHashHexLength))
    }

    /// 将低清未模糊原图缓存为同目录隐藏 PNG 文件以便滑块拖动后快速重烘焙。
    private func persistRawThumbnailIfNeeded(_ image: CGImage, rawHash: String) throws {
        let rawName = "\(AppConstants.widgetAssetRawFilePrefix)\(rawHash).\(AppConstants.widgetAssetRawFileExtension)"
        let rawURL = storageDirectory.appendingPathComponent(rawName)
        guard !FileManager.default.fileExists(atPath: rawURL.path) else {
            return
        }
        let pngData = try encodePNG(from: image)
        try pngData.write(to: rawURL, options: .atomic)
    }

    /// 将模糊半径钳制至契约闭区间 0 到 40 像素内。
    private func clampBlurRadius(_ value: Double) -> Double {
        guard value.isFinite else {
            return CoreConstants.widgetBackdropDefaultBlurRadiusPx
        }
        return min(
            CoreConstants.widgetBackdropMaxBlurRadiusPx,
            max(CoreConstants.widgetBackdropMinBlurRadiusPx, value)
        )
    }

    /// 判断资产目录中的单个托管文件是否已成为无引用孤儿文件。
    private func shouldRemoveAssetEntry(
        filename: String,
        referencedAssetRefs: Set<String>,
        referencedRawHashes: Set<String>
    ) -> Bool {
        let rawSuffix = ".\(AppConstants.widgetAssetRawFileExtension)"
        if filename.hasPrefix(AppConstants.widgetAssetRawFilePrefix), filename.hasSuffix(rawSuffix) {
            let trimmedPrefix = String(filename.dropFirst(AppConstants.widgetAssetRawFilePrefix.count))
            let rawHash = String(trimmedPrefix.dropLast(rawSuffix.count))
            return !referencedRawHashes.contains(rawHash)
        }
        if Self.isValidAssetFilename(filename) {
            return !referencedAssetRefs.contains(filename)
        }
        return false
    }
}
