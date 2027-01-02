// 扩展 AppUITestConstants 收口阶段一 SEC-C1、SEC-H1、SEC-M2 与 SEC-M3 桥接与更新安全常量。
import Foundation

/// 扩展应用壳测试常量以收口 WebView 源站校验、导航白名单、开发地址过滤与更新重定向守卫夹具。
extension AppUITestConstants {
    static let secCustomEntryURL: String = "smartdesktop://app/index.html" // 合法内嵌画布主框架入口地址
    static let secDevLoopbackHTTPURL: String = "http://127.0.0.1:5173/" // 调试态受允许的本机环回开发服务地址
    static let secDevLocalhostURL: String = "http://localhost:5173/index.html" // 调试态受允许的 localhost 开发服务地址
    static let secDevNonLoopbackLanURL: String = "http://192.168.1.50:5173/" // 非环回局域网开发服务拒绝样本
    static let secDevExternalHTTPSURL: String = "https://evil.example.com/" // 外网域名开发地址拒绝样本
    static let secDevUserinfoSpoofURL: String = "http://localhost@evil.example.com/" // 含 userinfo 伪装主机拒绝样本
    static let secDevFileURL: String = "file:///etc/passwd" // 本地文件协议导航拒绝样本
    static let secSubframeBlankURL: String = "about:blank" // 允许的沙箱子框架空文档导航地址
    static let secSubframeSrcdocURL: String = "about:srcdoc" // 允许的沙箱子框架内联文档导航地址
    static let secEvilHost: String = "evil.example.com" // 非信任外部主机名测试样本
    static let secUpdateGitHubReleaseURL: String = "https://github.com/org/repo/releases/download/v2.0.0/App.zip" // 合法 GitHub Release 下载链接
    static let secUpdateObjectsCDNURL: String = "https://objects.githubusercontent.com/bucket/App.zip" // 合法 GitHub CDN 下载链接
    static let secUpdateAPIURL: String = "https://api.github.com/repos/org/repo/releases/latest" // 合法 GitHub API 元数据接口链接
    static let secUpdateUntrustedHostURL: String = "https://evil.example.com/App.zip" // 非受信任域名更新重定向拒绝样本
    static let secUpdateHTTPDowngradeURL: String = "http://github.com/org/repo/releases/download/v2.0.0/App.zip" // 明文 HTTP 协议降级更新链接拒绝样本
    static let secUpdateAPIHTTPDowngradeURL: String = "http://api.github.com/repos/org/repo/releases/latest" // 明文 HTTP GitHub API 降级链接拒绝样本
    static let secHTTPStatusFound: Int = 302 // 模拟 HTTP 重定向响应状态码
}
