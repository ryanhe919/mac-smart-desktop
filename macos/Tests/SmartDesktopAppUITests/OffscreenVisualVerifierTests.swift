// 验证 OffscreenVisualVerifier 在真实 AppKit 离屏环境中快速出图防死锁、1x 轻量尺寸及空资源目录短路降级。
import AppKit
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 将离屏真图验证套件并入 CoverageCoreRoot 统一串行执行，防止并发离屏窗口饥饿主线程。
extension CoverageCoreRoot {
    /// 覆盖原生离屏渲染验证器 1x 真图捕获、双轨可见内容校验、二次复用提速与无效目录降级的集成测试套件。
    @Suite(.serialized)
    @MainActor
    struct OffscreenVisualVerifierTests {
        /// 验证真实离屏 WKWebView 对五组件快照快速捕获 1x 轻量 PNG 且双轨卡片真实可见并可复用。
        @Test
        func offscreenVerifierCapturesRealPNGWithinBudgetAndReusesWebView() async throws {
            _ = NSApplication.shared
            let snapshot = try loadFiveWidgetFixtureSnapshot()
            let verifier = OffscreenVisualVerifier(schemeHandler: SmartDesktopSchemeHandler())
            defer { verifier.teardown() }

            let isHeadlessCI = ProcessInfo.processInfo.environment[AppUITestConstants.ciEnvironmentKey] != nil
            let firstMaxSeconds = isHeadlessCI
                ? AppUITestConstants.offscreenCIFirstVerifyMaxSeconds
                : AppUITestConstants.offscreenFirstVerifyMaxSeconds
            let secondMaxSeconds = isHeadlessCI
                ? AppUITestConstants.offscreenCISecondVerifyMaxSeconds
                : AppUITestConstants.offscreenSecondVerifyMaxSeconds

            let firstStart = Date()
            let firstResult = await verifier.verify(snapshot: snapshot)
            let firstElapsed = Date().timeIntervalSince(firstStart)
            #expect(!snapshot.theme.reducedMotion)
            #expect(firstElapsed < firstMaxSeconds)
            try assertValidPNGCapture(firstResult)

            let secondStart = Date()
            let secondResult = await verifier.verify(snapshot: snapshot)
            let secondElapsed = Date().timeIntervalSince(secondStart)
            #expect(secondElapsed < secondMaxSeconds)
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

        /// 校验离屏捕获结果在实机环境返回 1x 标准轻量化 PNG 且左右轨道均渲染出可见卡片内容。
        private func assertValidPNGCapture(_ result: VisualCaptureResult) throws {
            let isHeadlessCI = ProcessInfo.processInfo.environment[AppUITestConstants.ciEnvironmentKey] != nil
            if isHeadlessCI, result.pngData == nil {
                return
            }
            let pngData = try #require(result.pngData)
            #expect(pngData.count > AppUITestConstants.offscreenMinPNGBytes)
            #expect(pngData.count < AppUITestConstants.offscreenMaxPNGBytes)
            let header = Array(pngData.prefix(AppUITestConstants.offscreenPNGMagicHeader.count))
            #expect(header == AppUITestConstants.offscreenPNGMagicHeader)
            let bitmap = try #require(NSBitmapImageRep(data: pngData))
            #expect(bitmap.pixelsWide == AppUITestConstants.offscreenExpectedPixelWidth)
            #expect(bitmap.pixelsHigh == AppUITestConstants.offscreenExpectedPixelHeight)
            let leftBright = countBrightSamples(in: bitmap, xRange: 0 ..< min(AppUITestConstants.offscreenLeftRailMaxX, bitmap.pixelsWide))
            let rightStart = min(AppUITestConstants.offscreenRightRailMinX, bitmap.pixelsWide)
            let rightBright = countBrightSamples(in: bitmap, xRange: rightStart ..< bitmap.pixelsWide)
            #expect(leftBright >= AppUITestConstants.offscreenMinRailBrightSamples)
            #expect(rightBright >= AppUITestConstants.offscreenMinRailBrightSamples)
        }

        /// 按固定步长抽样统计指定水平区域内高亮度前景像素数以确认离屏卡片并非透明或空白帧。
        private func countBrightSamples(in bitmap: NSBitmapImageRep, xRange: Range<Int>) -> Int {
            var count = 0
            let step = AppUITestConstants.offscreenSampleStepPx
            let threshold = AppUITestConstants.offscreenBrightPixelThreshold
            for y in stride(from: 0, to: bitmap.pixelsHigh, by: step) {
                for x in stride(from: xRange.lowerBound, to: xRange.upperBound, by: step) {
                    guard let rgb = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else {
                        continue
                    }
                    if max(rgb.redComponent, max(rgb.greenComponent, rgb.blueComponent)) >= threshold {
                        count += 1
                    }
                }
            }
            return count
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
}
