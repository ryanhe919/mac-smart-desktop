// 扩展 AppUITestConstants 定义目录权限身份持久化、签名健康摘要与告警视图渲染测试常量。
import CoreGraphics
import Foundation

/// 扩展原生外壳测试常量以收口隔离 UserDefaults 套件、固定证书样本与签名告警渲染常量。
extension AppUITestConstants {
    static let permPersistSuitePrefix: String = "smartdesktop.test.folderperm." // 目录权限持久化测试隔离 UserDefaults 套件前缀
    static let permPersistTeamIdPrimary: String = "AB12CD34EF" // 固定 Developer ID 签名身份测试 Team ID
    static let permPersistLeafSHA1Primary: String = "a1b2c3d4e5f60718293a4b5c6d7e8f90aabbccdd" // 主固定自签名叶证书 40 位小写 SHA-1 指纹
    static let permPersistLeafSHA1Secondary: String = "99887766554433221100ffeeddccbbaa11223344" // 切换后的第二张固定自签名叶证书 SHA-1 指纹
    static let permPersistLeafShortUpper: String = "A1B2C3D4" // 主叶证书用于界面展示的 8 位大写短指纹前缀
    static let permPersistFixedDR: String =
        "identifier \"com.smartdesktop.app\" and certificate leaf = H\"a1b2c3d4e5f60718293a4b5c6d7e8f90aabbccdd\"" // 无 cdhash 的固定证书指定代码需求样本
    static let permPersistSecondaryDR: String =
        "identifier \"com.smartdesktop.app\" and certificate leaf = H\"99887766554433221100ffeeddccbbaa11223344\"" // 第二张固定证书的无 cdhash 指定代码需求样本
    static let permPersistExpectedDevIDSummary: String = "Developer ID · AB12CD34EF" // Developer ID 签名健康状态预期摘要文本
    static let permPersistExpectedDevIDCaption: String =
        "签名身份：Developer ID（AB12CD34EF）· 更新自动保留授权" // Developer ID 权限页身份标识预期文案
    static let permPersistExpectedLeafSummary: String = "固定证书 · A1B2C3D4…" // 固定自签名叶证书健康状态预期摘要文本
    static let permPersistExpectedLeafCaption: String =
        "签名身份：固定证书（A1B2C3D4…）· 更新自动保留授权" // 固定自签名叶证书权限页身份标识预期文案
    static let permPersistBannerHostWidth: CGFloat = 680.0 // 权限页签名告警与降透布局渲染测试宿主宽度
    static let permPersistBannerHostHeight: CGFloat = 920.0 // 权限页签名告警与降透布局渲染测试宿主高度
}
