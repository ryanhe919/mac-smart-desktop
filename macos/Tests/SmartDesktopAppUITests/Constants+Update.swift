// 扩展 AppUITestConstants 定义应用更新服务、安装包校验、菜单栏与设置联动测试常量。
import Foundation

/// 扩展原生外壳测试常量以收口应用更新状态机、安装器与界面联动测试夹具常量。
extension AppUITestConstants {
    static let updateCurrentVersion: String = "0.1.0" // 更新服务测试使用的当前运行版本号
    static let updateNewVersion: String = "0.2.0" // 更新服务测试使用的目标新版本号
    static let updateWrongBundleVersion: String = "0.1.9" // 安装包版本不匹配负例使用的错误版本号
    static let updateNewTag: String = "v0.2.0" // 新版本 GitHub Release 标签
    static let updateSameTag: String = "v0.1.0" // 同版本 GitHub Release 标签
    static let updateReleaseTitle: String = "SmartDesktop v0.2.0" // 新版本发布标题夹具
    static let updateReleaseNotes: String = "自动更新与液态玻璃体验升级" // 新版本发布说明夹具
    static let updateReleaseHTMLURL: String = "https://github.com/ryanhe919/mac-smart-desktop/releases/tag/v0.2.0" // 新版本详情页受信任地址
    static let updateAssetName: String = "SmartDesktop-0.2.0-arm64.zip" // 更新服务测试使用的安装包资产名称
    static let updateAssetDownloadURL: String = "https://github.com/ryanhe919/mac-smart-desktop/releases/download/v0.2.0/SmartDesktop-0.2.0-arm64.zip" // 安装包受信任下载地址
    static let updateChecksumDownloadURL: String = "https://github.com/ryanhe919/mac-smart-desktop/releases/download/v0.2.0/SHA256SUMS.txt" // 校验和文件受信任下载地址
    static let updateAssetSizeBytes: Int64 = 12_582_912 // 模拟安装包体积字节数（12 MB）
    static let updateClockFixedMs: Int64 = 1_798_516_950_000 // 更新服务注入固定时钟返回的毫秒时间戳
    static let updateFakeBundlePath: String = "/Applications/SmartDesktop.app" // 更新服务单测使用的模拟可写应用包路径
    static let updateStagedAppPath: String = "/tmp/SmartDesktopUpdate-Mock/extracted/SmartDesktop.app" // 模拟安装器返回的暂存应用包路径
    static let updateWrongSHA256Hex: String = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff" // 用于触发校验失败的不匹配 64 位摘要
    static let updatePayloadBytesText: String = "smartdesktop-deterministic-update-archive-payload" // 临时模拟压缩包写入的确定性字节内容
    static let updateOtherAssetName: String = "SmartDesktop-0.2.0-x86_64.zip" // 校验清单缺目标条目负例中写入的其他资产名称
    static let updateHTTPStatusOK: Int = 200 // HTTP 请求成功状态码
    static let updateHTTPStatusNotFound: Int = 404 // HTTP 资源不存在状态码
    static let updateHTTPStatusForbidden: Int = 403 // HTTP 拒绝访问或限流状态码
    static let updateHTTPStatusTooManyRequests: Int = 429 // HTTP 触发频率上限状态码
    static let updateHTTPStatusServerError: Int = 500 // HTTP 服务端内部错误状态码
    static let updateHalfProgress: Double = 0.5 // 模拟流式下载中途上报的进度比例
    static let updateFullProgress: Double = 1.0 // 模拟流式下载完成上报的进度比例
    static let updateNetworkErrorDomain: String = "SmartDesktopUpdateTestNetwork" // 模拟底层网络异常错误域
    static let updateNetworkErrorCode: Int = -1009 // 模拟离线网络异常错误码
    static let updateNetworkErrorMessage: String = "offline" // 模拟离线网络异常描述
    static let updateTempDirPrefix: String = "sd-update-installer-test-" // 安装器真实临时目录测试前缀
    static let updateNonAppDirName: String = "SmartDesktop-Folder" // 非 .app 后缀的普通目录名称负例
    static let updateNonExistentAppName: String = "MissingSmartDesktop.app" // 不存在的应用包路径负例名称
    static let updateValidAppName: String = "SmartDesktop.app" // 临时构造的合法应用包目录名称
    static let updateWrongBundleId: String = "com.evil.smartdesktop" // 安装包校验负例使用的非法 Bundle ID
    static let updateExecutableStubScript: String = "#!/bin/sh\nexit 0\n" // 临时应用包内可执行桩脚本内容
    static let updateExecutablePermissions: Int = 0o755 // 临时应用包主可执行文件 POSIX 权限位
    static let updateDittoCreateFlag: String = "-c" // ditto 创建归档参数标志
    static let updateDittoPKZipFlag: String = "-k" // ditto 生成 zip 格式参数标志
    static let updateDittoKeepParentFlag: String = "--keepParent" // ditto 保留顶层目录名参数标志
    static let updateZipArchiveFileName: String = "SmartDesktop-0.2.0-arm64.zip" // 真实临时目录测试打包出的压缩包名称
    static let updateExpectedMenuAvailableTitle: String = "发现新版本 v0.2.0…" // 菜单栏发现新版本后的预期条目文案
    static let updateTempZipPrefix: String = "sd-mock-download-" // 模拟下载生成的临时压缩包文件名前缀
    static let updateBundleContentsDir: String = "Contents" // 临时应用包 Contents 子目录名
    static let updateBundleMacOSDir: String = "MacOS" // 临时应用包 MacOS 可执行目录名
    static let updateBundleInfoPlistFile: String = "Info.plist" // 临时应用包 Info.plist 文件名
    static let updateInstallerValidDirName: String = "valid" // 安装器合法应用包测试子目录名
    static let updateInstallerWrongIdDirName: String = "wrong-id" // 安装器错误 Bundle ID 测试子目录名
    static let updateInstallerWrongVerDirName: String = "wrong-ver" // 安装器错误版本号测试子目录名
}
