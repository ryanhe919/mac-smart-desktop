// 定义组件模糊感背景图片资产的光学元数据模型与原生资产存储领域协议。
import Foundation

/// 封装原生背景图预烘焙落盘后返回的受控资产引用与一次性光学亮度元数据。
public struct StoredWidgetBackdropAsset: Codable, Sendable, Equatable {
    public let assetRef: String
    public let dominantColor: String
    public let avgLuminance: Double
    public let p90Luminance: Double

    /// 使用受控资产文件名、六位主色值、平均相对亮度与高光九十分位亮度初始化资产结果。
    public init(
        assetRef: String,
        dominantColor: String,
        avgLuminance: Double,
        p90Luminance: Double
    ) {
        self.assetRef = assetRef
        self.dominantColor = dominantColor
        self.avgLuminance = avgLuminance
        self.p90Luminance = p90Luminance
    }
}

/// 抽象注入给对话助手与跨端路由器使用的组件背景图预烘焙、重模糊、选图与孤儿回收协议。
public protocol WidgetAssetStoring: Sendable {
    /// 校验图像魔数与体积后执行离屏降采样、高斯模糊预烘焙与光学元数据提取并原子落盘。
    func storeBackdropImage(data: Data, blurRadiusPx: Double) async throws -> StoredWidgetBackdropAsset

    /// 基于缓存的低清原图按新模糊半径快速重烘焙背景图并返回最新受控资产与光学元数据。
    func reblurBackdropAsset(assetRef: String, blurRadiusPx: Double) async throws -> StoredWidgetBackdropAsset

    /// 在主线程拉起受控原生图像选择面板读取本地图片并完成预烘焙落盘，用户取消时返回空值。
    func pickLocalBackdropImage(blurRadiusPx: Double) async throws -> StoredWidgetBackdropAsset?

    /// 清理资产目录中未被活跃组件、历史抽屉、默认外观与撤销栈引用的孤儿文件并返回清理数量。
    @discardableResult
    func pruneOrphanAssets(referencedAssetRefs: Set<String>) async -> Int
}
