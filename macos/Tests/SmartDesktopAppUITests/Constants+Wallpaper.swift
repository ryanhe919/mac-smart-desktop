// 扩展 AppUITestConstants 收口原生壁纸管理器、离屏缩略图编码与设置页壁纸交互测试常量。
import Foundation

/// 扩展原生壳测试常量集合以管理壁纸配额裁剪、缩略图编码与设置页状态测试样本。
extension AppUITestConstants {
    static let wallpaperTempDirPrefix: String = "smartdesktop-app-wallpaper-test-" // 壁纸管理器隔离测试临时目录前缀
    static let wallpaperOriginalFileName: String = "system-original.png" // 模拟替换前系统原壁纸的临时文件名
    static let wallpaperPNGMagicBytes: [UInt8] = [
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    ] // 测试构造合法 PNG 壁纸的文件头魔数
    static let wallpaperJPEGMagicBytes: [UInt8] = [0xFF, 0xD8, 0xFF] // 断言编码输出为合法 JPEG 的魔数前缀
    static let wallpaperMinValidBytes: Int = 2048 // 构造合法测试壁纸图像数据的字节数
    static let wallpaperRetentionBatchCount: Int = 14 // 超过十二张上限以触发滚动裁剪的连续生成次数
    static let wallpaperFixedClockSeconds: TimeInterval = 1_798_516_800.0 // 验证同毫秒下唯一文件名防冲突的固定时钟秒数
    static let wallpaperProtectedOldAgeSeconds: TimeInterval = -3600.0 // 将受保护上一张壁纸设为最旧修改时间的偏移秒数
    static let wallpaperSeedIntervalSeconds: TimeInterval = 60.0 // 预置历史壁纸测试样本相邻文件的修改时间间隔秒数
    static let wallpaperWideSourceWidth: Int = 1600 // 超过 1280px 缩略上限的测试源 PNG 像素宽度
    static let wallpaperWideSourceHeight: Int = 900 // 超过 1280px 缩略上限的测试源 PNG 像素高度
    static let wallpaperCorruptedDataText: String = "not-a-valid-image-payload" // 触发离屏壁纸优雅回退渐变的损坏字节样本
    static let wallpaperStyleImageMarker: String = "backgroundImage" // 含真实壁纸缩略图的离屏样式脚本标记片段
    static let wallpaperStyleGradientMarker: String = "radial-gradient" // 无图或损坏数据时优雅回退渐变的样式标记片段
    static let wallpaperCustomGeminiModel: String = "gemini-3-pro-image-preview" // 设置页覆写云端生图模型测试值
    static let wallpaperMissingTargetPath: String = "/tmp/smartdesktop-missing-restore-wallpaper.png" // 不存在壁纸路径负例
    static let wallpaperDarkSolidByte: UInt8 = 24 // 构造深色本地采样 PNG 壁纸使用的暗灰像素通道值
    static let wallpaperLightSolidByte: UInt8 = 238 // 构造浅色本地采样 PNG 壁纸使用的亮灰像素通道值
    static let wallpaperSamplePNGSidePx: Int = 8 // 构造纯色本地采样 PNG 壁纸使用的像素边长
    static let wallpaperDarkFileName: String = "sample-dark.png" // 覆盖路径采样测试使用的深色临时壁纸文件名
    static let wallpaperLightFileName: String = "sample-light.png" // 覆盖路径采样测试使用的浅色临时壁纸文件名
    static let wallpaperSymlinkDirName: String = "wallpaper-alias" // 验证软链路径标准化保护使用的临时目录别名
    static let wallpaperApplyFailureMessage: String = "simulated wallpaper apply error" // 模拟应用壁纸失败触发孤儿清理的文案
    static let wallpaperSecondMarkerByte: UInt8 = 0x55 // 并发落盘测试区分第二张壁纸内容的特征字节
    static let wallpaperDarkMaxLuminance: Double = 0.25 // 深色临时壁纸直接采样预期的亮度上限阈值
    static let wallpaperLightMinLuminance: Double = 0.70 // 浅色临时壁纸直接采样预期的亮度下限阈值
    static let wallpaperStorageSubdirName: String = "storage" // 软链标准化测试中真实落盘目录的子文件夹名称
    static let wallpaperFirstMarkerByte: UInt8 = 0x00 // 并发落盘测试区分第一张壁纸内容的特征字节
}
