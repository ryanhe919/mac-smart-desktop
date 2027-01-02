// 验证 SEC-C1、SEC-H1、SEC-M2 与 SEC-M3 的桥接源校验、WebView 导航白名单、开发地址过滤与更新重定向守卫。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 覆盖桥接来源隔离、WKWebView 与离屏验证器导航白名单及逐跳更新重定向守卫的测试套件。
@Suite
struct Phase1SecurityHardeningTests {
    /// 验证 BridgeRouter 与 OffscreenVisualVerifier 严格拦截子框架、空源与外部域名的脚本消息来源。
    @Test
    func bridgeAndOffscreenOriginChecksEnforceMainFrameAndSchemeAllowlist() {
        #expect(BridgeRouter.isAllowedBridgeOrigin(isMainFrame: true, protocol: "smartdesktop", host: "app"))
        #expect(!BridgeRouter.isAllowedBridgeOrigin(isMainFrame: false, protocol: "smartdesktop", host: "app"))
        #expect(!BridgeRouter.isAllowedBridgeOrigin(isMainFrame: true, protocol: "null", host: ""))
        #expect(!BridgeRouter.isAllowedBridgeOrigin(isMainFrame: true, protocol: "https", host: AppUITestConstants.secEvilHost))
        #expect(!BridgeRouter.isAllowedBridgeOrigin(isMainFrame: true, protocol: "file", host: ""))
        #expect(!BridgeRouter.isAllowedBridgeOrigin(isMainFrame: true, protocol: "smartdesktop", host: AppUITestConstants.secEvilHost))
        #if DEBUG
            #expect(BridgeRouter.isAllowedBridgeOrigin(isMainFrame: true, protocol: "http", host: "localhost"))
            #expect(BridgeRouter.isAllowedBridgeOrigin(isMainFrame: true, protocol: "http", host: "127.0.0.1"))
            #expect(!BridgeRouter.isAllowedBridgeOrigin(isMainFrame: false, protocol: "http", host: "localhost"))
        #endif

        #expect(OffscreenVisualVerifier.isAllowedBridgeOrigin(isMainFrame: true, protocol: "smartdesktop", host: "app"))
        #expect(!OffscreenVisualVerifier.isAllowedBridgeOrigin(isMainFrame: false, protocol: "smartdesktop", host: "app"))
        #expect(!OffscreenVisualVerifier.isAllowedBridgeOrigin(isMainFrame: true, protocol: "http", host: "localhost"))
        #expect(!OffscreenVisualVerifier.isAllowedBridgeOrigin(isMainFrame: true, protocol: "https", host: AppUITestConstants.secEvilHost))
        #expect(!OffscreenVisualVerifier.isAllowedBridgeOrigin(isMainFrame: true, protocol: "null", host: ""))
    }

    /// 验证 WKWebViewHost 与 OffscreenVisualVerifier 仅允许受信任主框架与沙箱内联子框架导航并阻断外链与弹窗。
    @Test
    func webViewHostAndOffscreenVerifierEnforceStrictNavigationWhitelist() throws {
        let customURL = try #require(URL(string: AppUITestConstants.secCustomEntryURL))
        let loopbackURL = try #require(URL(string: AppUITestConstants.secDevLocalhostURL))
        let blankURL = try #require(URL(string: AppUITestConstants.secSubframeBlankURL))
        let srcdocURL = try #require(URL(string: AppUITestConstants.secSubframeSrcdocURL))
        let evilURL = try #require(URL(string: AppUITestConstants.secDevExternalHTTPSURL))
        let spoofURL = try #require(URL(string: AppUITestConstants.secDevUserinfoSpoofURL))
        let fileURL = try #require(URL(string: AppUITestConstants.secDevFileURL))

        #expect(WKWebViewHost.isAllowedNavigation(url: customURL, isMainFrame: true))
        #expect(OffscreenVisualVerifier.isAllowedNavigation(url: customURL, isMainFrame: true))
        #expect(WKWebViewHost.isAllowedNavigation(url: blankURL, isMainFrame: false))
        #expect(WKWebViewHost.isAllowedNavigation(url: srcdocURL, isMainFrame: false))
        #expect(OffscreenVisualVerifier.isAllowedNavigation(url: srcdocURL, isMainFrame: false))
        #if DEBUG
            #expect(WKWebViewHost.isAllowedNavigation(url: loopbackURL, isMainFrame: true))
        #endif

        #expect(!WKWebViewHost.isAllowedNavigation(url: customURL, isMainFrame: nil))
        #expect(!WKWebViewHost.isAllowedNavigation(url: nil, isMainFrame: true))
        #expect(!WKWebViewHost.isAllowedNavigation(url: evilURL, isMainFrame: true))
        #expect(!WKWebViewHost.isAllowedNavigation(url: spoofURL, isMainFrame: true))
        #expect(!WKWebViewHost.isAllowedNavigation(url: fileURL, isMainFrame: true))
        #expect(!WKWebViewHost.isAllowedNavigation(url: evilURL, isMainFrame: false))
        #expect(!WKWebViewHost.isAllowedNavigation(url: customURL, isMainFrame: false))
        #expect(!OffscreenVisualVerifier.isAllowedNavigation(url: evilURL, isMainFrame: true))
        #expect(!OffscreenVisualVerifier.isAllowedNavigation(url: fileURL, isMainFrame: true))
        #expect(!OffscreenVisualVerifier.isAllowedNavigation(url: customURL, isMainFrame: nil))
    }

    /// 验证 WKWebViewHost.resolveEntryURL 拒绝非环回与含 userinfo 的 SMARTDESKTOP_DEV_URL 并安全回退内嵌协议。
    @MainActor
    @Test
    func resolveEntryURLRejectsNonLoopbackDevURLsAndFallsBackToCustomScheme() throws {
        let store = try PresetUITestSupport.makeInMemoryStateService()
        let router = BridgeRouter(store: store)
        let host = WKWebViewHost(router: router)
        defer { host.teardown() }

        let rejectedDevURLs = [
            AppUITestConstants.secDevExternalHTTPSURL,
            AppUITestConstants.secDevNonLoopbackLanURL,
            AppUITestConstants.secDevUserinfoSpoofURL,
            AppUITestConstants.secDevFileURL,
        ]
        for badDevURL in rejectedDevURLs {
            let resolved = host.resolveEntryURL(environment: [CoreConstants.devURLEnvironmentKey: badDevURL])
            #expect(resolved?.absoluteString == AppUITestConstants.secCustomEntryURL)
        }

        #if DEBUG
            let accepted = host.resolveEntryURL(
                environment: [CoreConstants.devURLEnvironmentKey: AppUITestConstants.secDevLoopbackHTTPURL]
            )
            #expect(accepted?.absoluteString == AppUITestConstants.secDevLoopbackHTTPURL)
        #endif
    }

    /// 验证 UpdateRedirectGuard 拦截不受信任主机与明文 HTTP 协议降级并精确区分 GitHub API 放行策略。
    @Test
    func updateRedirectGuardRejectsUntrustedHostsAndHTTPDowngrade() async throws {
        let releaseURL = try #require(URL(string: AppUITestConstants.secUpdateGitHubReleaseURL))
        let cdnURL = try #require(URL(string: AppUITestConstants.secUpdateObjectsCDNURL))
        let apiURL = try #require(URL(string: AppUITestConstants.secUpdateAPIURL))
        let evilURL = try #require(URL(string: AppUITestConstants.secUpdateUntrustedHostURL))
        let httpDowngradeURL = try #require(URL(string: AppUITestConstants.secUpdateHTTPDowngradeURL))
        let apiDowngradeURL = try #require(URL(string: AppUITestConstants.secUpdateAPIHTTPDowngradeURL))

        #expect(UpdateRedirectGuard.isAllowedURL(releaseURL, allowAPIGitHub: false))
        #expect(UpdateRedirectGuard.isAllowedURL(cdnURL, allowAPIGitHub: false))
        #expect(UpdateRedirectGuard.isAllowedURL(apiURL, allowAPIGitHub: true))
        #expect(!UpdateRedirectGuard.isAllowedURL(apiURL, allowAPIGitHub: false))
        #expect(!UpdateRedirectGuard.isAllowedURL(evilURL, allowAPIGitHub: true))
        #expect(!UpdateRedirectGuard.isAllowedURL(evilURL, allowAPIGitHub: false))
        #expect(!UpdateRedirectGuard.isAllowedURL(httpDowngradeURL, allowAPIGitHub: true))
        #expect(!UpdateRedirectGuard.isAllowedURL(apiDowngradeURL, allowAPIGitHub: true))
        #expect(!UpdateRedirectGuard.isAllowedURL(nil, allowAPIGitHub: true))

        let redirectGuard = UpdateRedirectGuard(allowAPIGitHub: false)
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let dummyTask = session.dataTask(with: releaseURL)
        let httpResp = try #require(
            HTTPURLResponse(
                url: releaseURL,
                statusCode: AppUITestConstants.secHTTPStatusFound,
                httpVersion: "HTTP/1.1",
                headerFields: nil
            )
        )
        let redirected = await withCheckedContinuation { continuation in
            redirectGuard.urlSession(
                session,
                task: dummyTask,
                willPerformHTTPRedirection: httpResp,
                newRequest: URLRequest(url: evilURL)
            ) { nextRequest in
                continuation.resume(returning: nextRequest)
            }
        }
        #expect(redirected == nil)
        #expect(redirectGuard.didRejectUntrustedRedirect)
    }
}
