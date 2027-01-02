// 扩展 PermissionConstants 收口目录权限身份持久化键、运行态签名健康摘要与告警横幅文案常量。
import CoreGraphics
import Foundation

/// 扩展 PermissionConstants 定义受保护目录持久化存储键、代码签名状态展示与自动化未运行辅助文案常量。
public extension PermissionConstants {
    static let persistedFolderGrantsDefaultsKey: String = "sd.permissions.folderGrants.v1" // 受保护目录授权持久化存储的 UserDefaults 键名
    static let persistedFolderIdentityField: String = "identityKey" // 目录授权记录中绑定的代码签名身份键字段名
    static let persistedFolderIdsField: String = "grantedFolderIds" // 目录授权记录中已授予目录权限标识数组字段名
    static let signingFingerprintPrefixLength: Int = 8 // 界面展示固定自签名叶证书指纹时截取的前缀字符数
    static let signingBannerContentSpacing: CGFloat = 12 // 签名风险告警卡图标与文本区域的横向间距点数
    static let signingBannerTextSpacing: CGFloat = 4 // 签名风险告警卡标题与说明文本的纵向间距点数
    static let signingIdentityIconSpacing: CGFloat = 5 // 固定签名身份标识图标与文案的横向间距点数
    static let signingIdentityTopPadding: CGFloat = 3 // 固定签名身份标识距离副标题的顶部留白点数
    static let automationHintSpacing: CGFloat = 6 // 自动化未运行提示条图标与文案的横向间距点数
    static let automationHintVerticalPadding: CGFloat = 10 // 自动化未运行提示条的上下内边距点数
    static let interactiveLaunchPollIntervalMs: UInt64 = 100 // 主动授权唤醒目标应用时的轮询间隔毫秒数
    static let interactiveLaunchMaxPollAttempts: Int = 25 // 主动授权唤醒目标应用时的最大轮询次数
    static let refreshIndicatorPulseMs: UInt64 = 240 // 全部权限同步探活完成时保持刷新旋转反馈的最短毫秒数
    static let automationLaunchTimeoutFormat: String =
        "「%@」启动耗时较长，暂未响应授权请求。请等待应用完全打开后再次点击「立即授权」或「重新检测」。" // 自动化目标应用冷启动轮询超时后的友好引导文案模板
    static let signing = (
        warningSymbol: "exclamationmark.triangle.fill",
        fixedSealSymbol: "checkmark.seal.fill",
        infoSymbol: "info.circle",
        developerIDFormat: "Developer ID · %@",
        fixedCertFormat: "固定证书 · %@…",
        fixedCertFallback: "固定证书",
        adHocSummary: "临时签名（ad-hoc）",
        devRuntimeSummary: "开发调试态",
        fixedDeveloperIDCaptionFormat: "签名身份：Developer ID（%@）· 更新自动保留授权",
        fixedCertCaptionFormat: "签名身份：固定证书（%@…）· 更新自动保留授权",
        fixedFallbackCaption: "签名身份：固定证书 · 更新自动保留授权",
        adHocBannerTitle: "当前应用为临时签名（ad-hoc），更新后将丢失系统权限",
        adHocBannerBody: "未绑定固定签名证书（Designated Requirement 为临时 cdhash），每次更新或重新编译都会导致 macOS 撤销已授予的隐私与钥匙串权限。请安装固定证书签名的正式发布版本。",
        automationNotRunningHint: "目标应用未启动时，macOS 无法检测其自动化授权状态；启动对应应用后将自动刷新，并非权限丢失。"
    ) // 运行态代码签名健康摘要、风险告警卡与自动化未运行辅助说明文案表
}
