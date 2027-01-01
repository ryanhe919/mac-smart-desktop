// 扩展 WidgetAssetStore 支持方案包导出时受控读取背景图与低清原图及导入时全量校验落盘。
import Foundation
import SmartDesktopCore

/// 封装供方案包导出使用的受控背景图字节、MIME 类型与可选低清未模糊原图字节载荷。
public struct ExportedWidgetBackdropAssetData: Sendable, Equatable {
    public let assetRef: String
    public let data: Data
    public let mimeType: String
    public let rawFilename: String?
    public let rawData: Data?

    /// 使用受控资产文件名、字节数据、MIME 类型与可选低清原图缓存初始化导出资产载荷。
    public init(
        assetRef: String,
        data: Data,
        mimeType: String,
        rawFilename: String?,
        rawData: Data?
    ) {
        self.assetRef = assetRef
        self.data = data
        self.mimeType = mimeType
        self.rawFilename = rawFilename
        self.rawData = rawData
    }
}

/// 为 WidgetAssetStore 扩展方案包导出读取与导入受控落盘的安全边界方法。
public extension WidgetAssetStore {
    /// 受控读取指定预模糊资产及其同前缀可选低清原图（.raw-<sha16>.png）供方案包打包。
    func readAssetForPresetExport(assetRef: String) -> ExportedWidgetBackdropAssetData? {
        guard Self.isValidAssetFilename(assetRef),
              let assetURL = try? resolvedManagedAssetURL(filename: assetRef),
              let data = Self.readBoundedAssetData(at: assetURL),
              let mimeType = Self.detectRasterMimeType(for: data) else {
            return nil
        }
        let rawHash = Self.extractRawHash(from: assetRef)
        let candidateRawName = "\(AppConstants.widgetAssetRawFilePrefix)\(rawHash).\(AppConstants.widgetAssetRawFileExtension)"
        var rawFilename: String?
        var rawData: Data?
        if Self.isValidRawCacheFilename(candidateRawName),
           let rawURL = try? resolvedManagedAssetURL(filename: candidateRawName),
           let loadedRaw = Self.readBoundedAssetData(at: rawURL),
           PresetBundleValidator.matchesImageMagic(loadedRaw, mimeType: CoreConstants.wallpaperPNGMimeType) {
            rawFilename = candidateRawName
            rawData = loadedRaw
        }
        return ExportedWidgetBackdropAssetData(
            assetRef: assetRef,
            data: data,
            mimeType: mimeType,
            rawFilename: rawFilename,
            rawData: rawData
        )
    }

    /// 在单一信任边界校验文件名、体积区间与图像魔数后原子落盘导入的预模糊资产与可选低清原图。
    func importValidatedPresetAsset(
        assetRef: String,
        data: Data,
        mimeType: String,
        rawFilename: String? = nil,
        rawData: Data? = nil
    ) throws {
        guard Self.isValidAssetFilename(assetRef),
              data.count >= CoreConstants.presetMinAssetBytes,
              data.count <= CoreConstants.presetMaxAssetBytes,
              CoreConstants.presetAllowedAssetMimeTypes.contains(mimeType),
              PresetBundleValidator.matchesImageMagic(data, mimeType: mimeType) else {
            throw SmartDesktopError.presetInvalidArchive("Rejected invalid preset backdrop asset '\(assetRef)'")
        }
        try FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
        let targetURL = try resolvedManagedAssetURL(filename: assetRef)
        try data.write(to: targetURL, options: .atomic)
        if let rawFilename, let rawData {
            guard Self.isValidRawCacheFilename(rawFilename),
                  rawData.count >= CoreConstants.presetMinAssetBytes,
                  rawData.count <= CoreConstants.presetMaxAssetBytes,
                  PresetBundleValidator.matchesImageMagic(rawData, mimeType: CoreConstants.wallpaperPNGMimeType) else {
                throw SmartDesktopError.presetInvalidArchive("Rejected invalid preset raw backdrop '\(rawFilename)'")
            }
            let rawURL = try resolvedManagedAssetURL(filename: rawFilename)
            try rawData.write(to: rawURL, options: .atomic)
        }
    }

    /// 校验低清未模糊原图缓存文件名严格匹配 .raw-<16位小写十六进制>.png 单段格式。
    nonisolated static func isValidRawCacheFilename(_ filename: String) -> Bool {
        !filename.contains("/")
            && filename.range(of: CoreConstants.presetRawAssetFilenameRegexPattern, options: .regularExpression) != nil
    }

    /// 读盘前校验常规文件与单资产字节边界后再加载图像字节数据。
    private nonisolated static func readBoundedAssetData(at url: URL) -> Data? {
        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values?.isRegularFile == true,
              values?.isSymbolicLink != true,
              let size = values?.fileSize,
              size >= CoreConstants.presetMinAssetBytes,
              size <= CoreConstants.presetMaxAssetBytes,
              let data = try? Data(contentsOf: url),
              data.count >= CoreConstants.presetMinAssetBytes,
              data.count <= CoreConstants.presetMaxAssetBytes else {
            return nil
        }
        return data
    }

    /// 根据图像文件头魔数字节识别 PNG、JPEG 或 WebP 标准 MIME 类型。
    nonisolated static func detectRasterMimeType(for data: Data) -> String? {
        if PresetBundleValidator.matchesImageMagic(data, mimeType: CoreConstants.wallpaperWebPMimeType) {
            return CoreConstants.wallpaperWebPMimeType
        }
        if PresetBundleValidator.matchesImageMagic(data, mimeType: CoreConstants.wallpaperPNGMimeType) {
            return CoreConstants.wallpaperPNGMimeType
        }
        if PresetBundleValidator.matchesImageMagic(data, mimeType: CoreConstants.wallpaperJPEGMimeType) {
            return CoreConstants.wallpaperJPEGMimeType
        }
        return nil
    }

    /// 校验目标单段文件名经软链解析后严格位于受控资产根目录前缀内。
    private func resolvedManagedAssetURL(filename: String) throws -> URL {
        let resolvedRoot = storageDirectory.standardizedFileURL.resolvingSymlinksInPath()
        let candidate = resolvedRoot.appendingPathComponent(filename, isDirectory: false)
        let canonical = candidate.standardizedFileURL.resolvingSymlinksInPath()
        let prefix = resolvedRoot.path.hasSuffix("/") ? resolvedRoot.path : "\(resolvedRoot.path)/"
        guard canonical.path.hasPrefix(prefix), canonical.lastPathComponent == filename else {
            throw SmartDesktopError.presetInvalidArchive("Backdrop asset path escapes storage directory")
        }
        return canonical
    }
}
