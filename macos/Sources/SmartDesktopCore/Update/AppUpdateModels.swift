// 定义版本更新检查的芯片架构枚举、发布信息强类型模型及状态机枚举。
import Foundation

/// 标识当前 macOS 宿主运行所对应的芯片架构类型。
public enum UpdateArchitecture: String, Codable, Sendable, Equatable {
    case arm64
    case x8664 = "x86_64"

    /// 返回编译期确定的当前进程目标芯片架构。
    public static var current: UpdateArchitecture {
        #if arch(arm64)
            .arm64
        #else
            .x8664
        #endif
    }

    /// 返回用于匹配 GitHub Release 压缩包文件名的架构标识词。
    public var assetToken: String {
        switch self {
        case .arm64:
            CoreConstants.updateArm64ArchToken
        case .x8664:
            CoreConstants.updateX8664ArchToken
        }
    }
}

/// 封装经单一信任边界校验后的 GitHub Release 新版本元数据与受信任下载信息。
public struct AppReleaseInfo: Codable, Sendable, Equatable {
    public let tagName: String
    public let version: SemanticVersion
    public let title: String
    public let releaseNotes: String
    public let htmlURL: URL
    public let assetName: String
    public let downloadURL: URL
    public let assetSizeBytes: Int64
    public let checksumURL: URL?
    public let expectedSHA256: String?
    public let publishedAt: String?

    /// 使用已校验的发布标签、语义化版本、下载资产与可选校验信息初始化发布模型。
    public init(
        tagName: String,
        version: SemanticVersion,
        title: String,
        releaseNotes: String,
        htmlURL: URL,
        assetName: String,
        downloadURL: URL,
        assetSizeBytes: Int64,
        checksumURL: URL? = nil,
        expectedSHA256: String? = nil,
        publishedAt: String? = nil
    ) {
        self.tagName = tagName
        self.version = version
        self.title = title
        self.releaseNotes = releaseNotes
        self.htmlURL = htmlURL
        self.assetName = assetName
        self.downloadURL = downloadURL
        self.assetSizeBytes = assetSizeBytes
        self.checksumURL = checksumURL
        self.expectedSHA256 = expectedSHA256
        self.publishedAt = publishedAt
    }
}

/// 表示应用自动更新生命周期从检查、下载校验到就绪重启的完整状态机。
public enum AppUpdateStatus: Sendable, Equatable {
    case idle
    case checking
    case upToDate(checkedAtMs: Int64)
    case available(AppReleaseInfo)
    case downloading(release: AppReleaseInfo, progress: Double)
    case verifying(release: AppReleaseInfo)
    case readyToInstall(release: AppReleaseInfo, stagedAppPath: String)
    case installing(release: AppReleaseInfo)
    case failed(message: String)
}

/// 表示单次 GitHub Release 响应解析后得出的版本比对结果。
public enum UpdateCheckResult: Sendable, Equatable {
    case upToDate
    case updateAvailable(AppReleaseInfo)
}
