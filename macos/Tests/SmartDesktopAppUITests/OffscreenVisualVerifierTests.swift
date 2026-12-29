// 验证 OffscreenVisualVerifier 在真实 AppKit 离屏环境中快速出图防死锁及空资源目录短路降级。
import AppKit
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 覆盖原生离屏渲染验证器真图捕获、二次复用提速、资源释放与无效目录立即降级的集成测试套件。
@Suite(.serialized)
@MainActor
struct OffscreenVisualVerifierTests {
    /// 验证真实离屏 WKWebView 对五组件快照快速捕获标准 PNG 且二次复用无崩溃并正常释放。
    @Test
    func offscreenVerifierCapturesRealPNGWithinBudgetAndReusesWebView() async throws {
        _ = NSApplication.shared
        let snapshot = try loadFiveWidgetFixtureSnapshot()
        let verifier = OffscreenVisualVerifier(schemeHandler: SmartDesktopSchemeHandler())
        defer { verifier.teardown() }

        let firstStart = Date()
        let firstResult = await verifier.verify(snapshot: snapshot)
        let firstElapsed = Date().timeIntervalSince(firstStart)
        #expect(firstElapsed < AppUITestConstants.offscreenFirstVerifyMaxSeconds)
        try assertValidPNGCapture(firstResult)

        let secondStart = Date()
        let secondResult = await verifier.verify(snapshot: snapshot)
        let secondElapsed = Date().timeIntervalSince(secondStart)
        #expect(secondElapsed < AppUITestConstants.offscreenSecondVerifyMaxSeconds)
        try assertValidPNGCapture(secondResult)
    }

    /// 验证注入缺少入口文件的无效空资源目录时立即返回不可用结果且绝不挂起。
    @Test
    func offscreenVerifierReturnsUnavailableImmediatelyForEmptyResourceDirectory() async throws {
        let emptyDir = try createEmptyTempDirectory()
        defer { try? FileManager.default.removeItem(at: emptyDir) }

        let snapshot = try loadFiveWidgetFixtureSnapshot()
        let handler = SmartDesktopSchemeHandler(rootDirectory: emptyDir)
        let verifier = OffscreenVisualVerifier(schemeHandler: handler)
        defer { verifier.teardown() }

        let start = Date()
        let result = await verifier.verify(snapshot: snapshot)
        let elapsed = Date().timeIntervalSince(start)
        #expect(result == .unavailable)
        #expect(elapsed < AppUITestConstants.offscreenUnavailableMaxSeconds)
    }

    /// 校验离屏捕获结果在实机环境返回非空标准 PNG，在无窗口服务 CI 环境容错空图。
    private func assertValidPNGCapture(_ result: VisualCaptureResult) throws {
        let isHeadlessCI = ProcessInfo.processInfo.environment[AppUITestConstants.ciEnvironmentKey] != nil
        if isHeadlessCI && result.pngData == nil {
            return
        }
        let pngData = try #require(result.pngData)
        #expect(pngData.count > AppUITestConstants.offscreenMinPNGBytes)
        let header = Array(pngData.prefix(AppUITestConstants.offscreenPNGMagicHeader.count))
        #expect(header == AppUITestConstants.offscreenPNGMagicHeader)
    }

    /// 从仓库共享契约夹具解码完整的五组件桌面状态快照。
    private func loadFiveWidgetFixtureSnapshot() throws -> StateSnapshot {
        var current = URL(fileURLWithPath: #filePath)
        for _ in 0 ..< AppUITestConstants.repoRootParentDepth {
            current = current.deletingLastPathComponent()
        }
        let fixtureURL = current.appendingPathComponent(AppUITestConstants.offscreenFixtureRelativePath)
        let data = try Data(contentsOf: fixtureURL)
        let snapshot = try JSONDecoder().decode(StateSnapshot.self, from: data)
        #expect(snapshot.widgets.count == AppUITestConstants.offscreenExpectedWidgetCount)
        return snapshot
    }

    /// 创建不含任何静态资源的临时空目录以测试不可用路径短路降级。
    private func createEmptyTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.offscreenEmptyDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
