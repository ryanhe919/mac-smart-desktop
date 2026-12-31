// 扩展 AppUITestConstants 定义 WidgetAssetStore、Scheme 安全攻防与外观 BridgeRouter 测试常量。
import CoreGraphics
import Foundation

/// 扩展应用壳测试常量以收口 Stage 3 背景图资产、自定义协议拦截与桥接路由夹具。
extension AppUITestConstants {
    static let assetStoreTempDirPrefix: String = "smartdesktop-asset-store-test-" // 资产存储隔离临时目录前缀
    static let schemeTempDirPrefix: String = "smartdesktop-scheme-assets-test-" // 自定义协议隔离临时目录前缀
    static let assetLargeImageWidth: Int = 1024 // 验证 CoreImage 预降采样使用的大图宽度像素
    static let assetLargeImageHeight: Int = 768 // 验证 CoreImage 预降采样使用的大图高度像素
    static let assetOpticalSampleEdge: Int = 128 // 验证光学元数据提取使用的纯色样例边长像素
    static let assetDefaultBlurPx: Double = 22.0 // 测试默认高斯模糊半径像素
    static let assetReblurTargetPx: Double = 8.0 // 验证重模糊复用低清原图缓存的目标模糊半径像素
    static let assetReblurTokenSuffix: String = "_b8." // 重模糊目标半径 8px 在资产名中的预期片段
    static let assetInvalidMagicBytes: [UInt8] = Array("GIF89a".utf8) + [UInt8](repeating: 0x00, count: 120) // 非法 GIF 魔数字节样本
    static let assetTooSmallBytes: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x01] // 低于 64 字节最小下限的残缺 PNG 样本
    static let assetWhiteMinLuminance: Double = 0.95 // 纯白图像平均与高光相对亮度预期下界
    static let assetBlackMaxLuminance: Double = 0.05 // 纯黑图像平均与高光相对亮度预期上界
    static let assetColorMinLuminance: Double = 0.02 // 饱和蓝色图像亮度预期下界
    static let assetColorMaxLuminance: Double = 0.50 // 饱和蓝色图像亮度预期上界
    static let assetSaturatedBlueRed: CGFloat = 0.08 // 饱和蓝色样例红色通道归一化分量
    static let assetSaturatedBlueGreen: CGFloat = 0.32 // 饱和蓝色样例绿色通道归一化分量
    static let assetSaturatedBlueBlue: CGFloat = 0.88 // 饱和蓝色样例蓝色通道归一化分量
    static let assetPruneExpectedRemoved: Int = 2 // 清理单组孤儿烘焙图及其低清原图缓存预期删除文件数
    static let schemeValidWebPFilename: String = "a1b2c3d4e5f60708_b22.webp" // 合法受控 WebP 资产文件名
    static let schemeValidPNGFilename: String = "b2c3d4e5f6070819_b10.png" // 合法受控 PNG 资产文件名
    static let schemeSymlinkFilename: String = "c3d4e5f60708192a_b12.png" // 指向目录外秘密文件的恶意符号链接文件名
    static let schemeOutsideSecretFilename: String = "outside-secret.png" // 放置在受控目录外部用于验证软链逃逸拦截的敏感文件
    static let schemeExpectedWebPMime: String = "image/webp" // WebP 背景资产预期 HTTP Content-Type
    static let schemeExpectedPNGMime: String = "image/png" // PNG 背景资产预期 HTTP Content-Type
    static let schemeBlockedAssetURLs: [String] = [
        "smartdesktop://assets/../secret.png",
        "smartdesktop://assets/%2e%2e/secret.png",
        "smartdesktop://assets/nested/a1b2c3d4e5f60708_b22.png",
        "smartdesktop://assets/a1b2c3d4e5f60708_b22.png?v=1",
        "smartdesktop://assets/a1b2c3d4e5f60708_b22.png#frag",
        "smartdesktop://assets/a1b2c3d4e5f60708_b22.svg",
        "smartdesktop://assets/a1b2c3d4e5f60708_b22.html",
    ] // smartdesktop://assets 必须严格拦截的非法攻防 URL 清单
    static let bridgeAppearanceReqUpdate: String = "req-app-update-1" // 外观更新 RPC 测试请求标识
    static let bridgeAppearanceReqReblur: String = "req-app-reblur-2" // 外观重模糊 RPC 测试请求标识
    static let bridgeAppearanceReqInvalid: String = "req-app-invalid-3" // 外观非法参数 RPC 测试请求标识
    static let bridgeAppearanceReqPickCancel: String = "req-pick-cancel-1" // 本地选图取消 RPC 测试请求标识
    static let bridgeAppearanceReqPickFile: String = "req-pick-file-2" // 本地选图成功 RPC 测试请求标识
    static let bridgeAppearanceReqPickAI: String = "req-pick-ai-3" // AI 生图背景 RPC 测试请求标识
    static let bridgeAppearanceAIPrompt: String = "Deep sapphire studio haze" // AI 氛围图测试提示词
    static let bridgeAppearanceDominantHex: String = "#183B70" // 桥接外观测试桩主色十六进制值
    static let bridgeAppearanceProviderId: String = "antigravity" // 桥接 AI 生图测试桩通道标识
}
