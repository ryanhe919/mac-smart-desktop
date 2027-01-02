// 定义桌面壁纸格式模型、单信任边界字节魔数校验器与原生壁纸管理领域协议。
import Foundation

/// 标识经单边界校验支持的三种桌面栅格壁纸图像格式。
public enum WallpaperImageFormat: String, Codable, Sendable, Equatable {
    case png
    case jpeg
    case webp

    /// 返回当前图像格式对应的标准磁盘文件扩展名。
    public var fileExtension: String {
        switch self {
        case .png:
            CoreConstants.wallpaperPNGExtension
        case .jpeg:
            CoreConstants.wallpaperJPEGExtension
        case .webp:
            CoreConstants.wallpaperWebPExtension
        }
    }

    /// 返回当前图像格式对应的标准 MIME 媒体类型。
    public var mimeType: String {
        switch self {
        case .png:
            CoreConstants.wallpaperPNGMimeType
        case .jpeg:
            CoreConstants.wallpaperJPEGMimeType
        case .webp:
            CoreConstants.wallpaperWebPMimeType
        }
    }
}

/// 封装已通过体积区间与文件头魔数校验的强类型桌面壁纸图像字节载体。
public struct ValidatedWallpaperImage: Sendable, Equatable {
    public let data: Data
    public let format: WallpaperImageFormat

    /// 返回已校验图像对应的标准文件扩展名。
    public var fileExtension: String {
        format.fileExtension
    }

    /// 返回已校验图像对应的标准 MIME 媒体类型。
    public var mimeType: String {
        format.mimeType
    }

    /// 使用原始图像字节数据与已识别格式初始化壁纸图像载体。
    public init(data: Data, format: WallpaperImageFormat) {
        self.data = data
        self.format = format
    }
}

/// 在单一信任边界对生图原始字节执行体积范围与 PNG、JPEG、WebP 魔数校验。
public enum WallpaperImageValidator {
    /// 校验壁纸原始字节是否位于合法体积区间且具备有效栅格魔数，非法时抛出领域错误。
    public static func validate(_ data: Data) throws -> ValidatedWallpaperImage {
        let minBytes = CoreConstants.wallpaperMinImageBytes
        let maxBytes = CoreConstants.wallpaperMaxImageBytes
        guard data.count >= minBytes, data.count <= maxBytes else {
            throw SmartDesktopError.llmInvalidOutput(
                "Wallpaper image size \(data.count) bytes is outside allowed range \(minBytes)...\(maxBytes)"
            )
        }
        guard let format = detectFormat(in: data) else {
            throw SmartDesktopError.llmInvalidOutput("Unsupported or invalid wallpaper image format header")
        }
        return ValidatedWallpaperImage(data: data, format: format)
    }

    /// 校验图像字节头识别出的栅格格式是否与声明的 MIME 类型一致。
    public static func matches(_ data: Data, mimeType: String) -> Bool {
        detectFormat(in: data)?.mimeType == mimeType
    }

    /// 根据文件头魔数字节识别 PNG、JPEG 或 WebP 格式，未命中时返回空值。
    public static func detectFormat(in data: Data) -> WallpaperImageFormat? {
        if matches(CoreConstants.wallpaperPNGMagicBytes, at: 0, in: data) {
            return .png
        }
        if matches(CoreConstants.wallpaperJPEGMagicBytes, at: 0, in: data) {
            return .jpeg
        }
        if data.count >= CoreConstants.wallpaperWebPMinHeaderBytes,
           matches(CoreConstants.wallpaperWebPRIFFMagicBytes, at: 0, in: data),
           matches(CoreConstants.wallpaperWebPTypeMagicBytes, at: CoreConstants.wallpaperWebPTypeOffset, in: data) {
            return .webp
        }
        return nil
    }

    /// 校验指定起始偏移处的数据切片是否与目标魔数字节数组完全一致。
    private static func matches(_ signature: [UInt8], at offset: Int, in data: Data) -> Bool {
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
}

/// 封装受控落盘并替换系统桌面壁纸后的新路径与原壁纸回滚路径结果。
public struct WallpaperApplyResult: Sendable, Equatable {
    public let appliedPath: String
    public let previousWallpaperPath: String?

    /// 使用生效壁纸路径与可选替换前原壁纸路径初始化应用结果模型。
    public init(appliedPath: String, previousWallpaperPath: String?) {
        self.appliedPath = appliedPath
        self.previousWallpaperPath = previousWallpaperPath
    }
}

/// 抽象注入给布局美化服务与对话 Agent 使用的原生桌面壁纸读写、应用与恢复协议。
public protocol WallpaperManaging: Sendable {
    /// 读取当前生效桌面壁纸的本地文件绝对路径，无法读取时返回空值。
    func currentWallpaperPath() async -> String?

    /// 将已校验壁纸写入唯一文件、应用到桌面并执行滚动配额裁剪与主题刷新。
    func applyGeneratedWallpaper(_ image: ValidatedWallpaperImage) async throws -> WallpaperApplyResult

    /// 按绝对路径恢复或切换指定本地桌面壁纸文件并触发主题重采样。
    func applyWallpaper(atPath path: String) async throws

    /// 恢复最近一次替换前记录的上一张桌面壁纸并返回被恢复的壁纸路径。
    func restorePreviousWallpaper() async throws -> String?

    /// 查询当前是否记录有存在且可一键恢复的上一张桌面壁纸。
    func hasPreviousWallpaper() async -> Bool
}
