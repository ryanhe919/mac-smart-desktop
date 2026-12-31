// 扩展 AppConstants 收口组件模糊背景图预烘焙、受控资产通道与外观 RPC 常量。
import CoreGraphics
import Foundation

/// 扩展 AppConstants 集中管理组件背景图预烘焙尺寸、编码质量、魔数校验与文案常量。
public extension AppConstants {
    static let schemeImmutableCacheControl: String =
        "public, max-age=31536000, immutable" // 不可变内容寻址背景图资产的长期缓存响应头
    static let widgetAssetTargetMaxEdgePx: Int = 288 // 组件模糊底图离屏预降采样的目标长边像素（位于 256–320 区间）
    static let widgetAssetAnalysisSampleSize: Int = 64 // 光学主色与亮度九十分位采样使用的方形画布边长像素
    static let widgetAssetP90Percentile: Double = 0.90 // 驱动 WCAG 自动护盾的高光九十分位亮度采样百分位
    static let widgetAssetHashHexLength: Int = 16 // 受控资产内容寻址文件名截取的 SHA-256 十六进制前缀长度
    static let widgetAssetBlurTokenSeparator: String = "_b" // 预模糊资产文件名中哈希与模糊半径的分段标识
    static let widgetAssetRawFilePrefix: String = ".raw-" // 同目录保留低清未模糊原图的隐藏文件名前缀
    static let widgetAssetRawFileExtension: String = "png" // 低清未模糊原图缓存使用的无损 PNG 扩展名
    static let widgetAssetWebPUTI: String = "org.webmproject.webp" // 系统 ImageIO 编码 WebP 使用的统一类型标识
    static let widgetAssetPNGUTI: String = "public.png" // 系统 ImageIO 降级编码 PNG 使用的统一类型标识
    static let widgetAssetWebPQuality: CGFloat = 0.82 // 预烘焙模糊背景图 WebP 有损压缩质量系数
    static let widgetAssetHEICFtypOffset: Int = 4 // ISO BMFF HEIC 文件头 ftyp 标识的字节偏移量
    static let widgetAssetHEICMinHeaderBytes: Int = 12 // 校验 HEIC ftyp 与品牌四字节头所需的最小字节数
    static let widgetAssetHEICFtypBytes: [UInt8] = [0x66, 0x74, 0x79, 0x70] // HEIC 文件头 ftyp 四字节魔数
    static let widgetAssetHEICBrands: Set<String> = [
        "heic",
        "heix",
        "hevc",
        "hevx",
        "mif1",
        "msf1",
    ] // 允许通过资产信任边界校验的 HEIC 容器品牌标识白名单
    static let widgetAssetQuantizeBinsPerChannel: Int = 8 // 主色聚类每个 RGB 通道划分的量化桶数量
    static let widgetAssetDominantBaseWeight: Double = 0.25 // 主色聚类对低饱和像素保留的基础权重
    static let widgetAssetFallbackDominantHex: String = "#3B5998" // 极端空白图像无法提取主色时的回退六位色值
    static let widgetAssetAffineClampFilter: String = "CIAffineClamp" // 消除高斯模糊边缘黑边的 CoreImage 钳制滤镜名
    static let widgetAssetGaussianBlurFilter: String = "CIGaussianBlur" // 离屏预烘焙模糊使用的 CoreImage 高斯滤镜名
    static let widgetAssetOpenPanelMessage: String = "选择一张图片作为小组件朦胧氛围背景" // 本地选图面板顶部提示文案
    static let widgetAssetOpenPanelPrompt: String = "应用背景" // 本地选图面板确认按钮文案
    static let widgetAssetStoreUnavailableMessage: String =
        "组件背景图资产服务尚未就绪。" // 未注入背景图资产库时的领域错误提示
    static let widgetAssetAIUnavailableMessage: String =
        "当前 AI 通道不支持生成背景图，请在设置中切换支持生图的通道。" // 未注入生图网关时的领域错误提示
}
