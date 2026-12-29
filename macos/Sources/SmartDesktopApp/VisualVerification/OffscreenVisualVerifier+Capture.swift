// 扩展 OffscreenVisualVerifier 实现全流程超时受控的快照注入、渲染轮询、DOM 体检与真图捕获。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore
import WebKit

/// 为 OffscreenVisualVerifier 扩展受超时守卫的快照注入、渲染等待、DOM 体检与 PNG 编码能力。
extension OffscreenVisualVerifier {
    /// 顺序执行候选快照注入、壁纸着色、非阻塞挂载等待、DOM 体检与整桌或单组件特写 PNG 捕获。
    func executeCapturePipeline(
        snapshot: StateSnapshot,
        targetWidgetId: String?,
        webView: WKWebView,
        startMs: Int64,
        loadMs: Int
    ) async -> VisualCaptureResult {
        guard let injectMs = await prepareSnapshotSurface(
            snapshot: snapshot,
            webView: webView,
            startMs: startMs
        ) else {
            return makeDegradedResult(stage: "prepare", startMs: startMs)
        }
        guard await enforceMockSurface(on: webView, startMs: startMs) else {
            return makeDegradedResult(stage: "surface", startMs: startMs)
        }
        guard let allDOMIssues = await inspectDOMIssues(on: webView, startMs: startMs) else {
            return makeDegradedResult(stage: "dom_inspect", startMs: startMs)
        }
        let domIssues = Self.filterDOMIssues(allDOMIssues, for: targetWidgetId)
        let cropRect: CGRect = if let targetWidgetId {
            await resolveWidgetCropRect(widgetId: targetWidgetId, on: webView, startMs: startMs)
        } else {
            fullViewportRect()
        }
        let pngData = await capturePNG(on: webView, cropRect: cropRect, startMs: startMs)
        let totalMs = elapsedMs(since: startMs)
        logCaptureMetrics(
            widgetsCount: snapshot.widgets.count,
            loadMs: loadMs,
            injectMs: injectMs,
            domIssuesCount: domIssues.count,
            pngBytes: pngData?.count ?? 0,
            totalMs: totalMs
        )
        return VisualCaptureResult(pngData: pngData, domIssues: domIssues, captureLatencyMs: totalMs)
    }

    /// 注入候选快照、渲染模拟渐变壁纸并轮询等待组件节点挂载稳定，失败时返回空耗时。
    private func prepareSnapshotSurface(
        snapshot: StateSnapshot,
        webView: WKWebView,
        startMs: Int64
    ) async -> Int? {
        let injectStartMs = clock.nowTimestampMs()
        let injected = await injectCandidateSnapshot(snapshot, into: webView, timestampMs: startMs, startMs: startMs)
        guard injected else {
            return nil
        }
        let styled = await applyOffscreenWallpaper(theme: snapshot.theme, to: webView, startMs: startMs)
        guard styled else {
            return nil
        }
        let injectMs = elapsedMs(since: injectStartMs)
        let settled = await waitForRenderSettle(
            on: webView,
            expectWidgets: !snapshot.widgets.isEmpty,
            startMs: startMs
        )
        return settled ? injectMs : nil
    }

    /// 通过既有 state.snapshot Bridge 事件将候选快照注入离屏画布并施加单步硬超时。
    func injectCandidateSnapshot(
        _ snapshot: StateSnapshot,
        into webView: WKWebView,
        timestampMs: Int64,
        startMs: Int64
    ) async -> Bool {
        guard let event = try? BridgeEvent.make(topic: .stateSnapshot, payload: snapshot, ts: timestampMs),
              let data = try? encoder.encode(event),
              let json = String(data: data, encoding: .utf8) else {
            return false
        }
        let script = "\(BridgeRouter.makeDispatchScript(forJSON: json));true"
        return await evaluateBoolScript(
            script,
            on: webView,
            maxStepMs: AppConstants.offscreenScriptTimeoutMs,
            startMs: startMs
        )
    }

    /// 按当前主题与壁纸明暗向离屏画布设置模拟渐变壁纸并开启清玻璃表面渲染。
    func applyOffscreenWallpaper(theme: ThemeState, to webView: WKWebView, startMs: Int64) async -> Bool {
        let gradient = wallpaperGradient(for: theme)
        let script = """
            (function(){
              \(AppConstants.offscreenForceMockSurfaceScript)
              document.documentElement.style.background='\(gradient)';
              document.body.style.background='\(gradient)';
              return true;
            })()
            """
        return await evaluateBoolScript(
            script,
            on: webView,
            maxStepMs: AppConstants.offscreenScriptTimeoutMs,
            startMs: startMs
        )
    }

    /// 渲染落稳后再次锁死离屏清玻璃表面标记以防前端主题同步覆写为原生透明表面。
    func enforceMockSurface(on webView: WKWebView, startMs: Int64) async -> Bool {
        let script = "(function(){\(AppConstants.offscreenForceMockSurfaceScript)return true;})()"
        return await evaluateBoolScript(
            script,
            on: webView,
            maxStepMs: AppConstants.offscreenScriptTimeoutMs,
            startMs: startMs
        )
    }

    /// 基于纯 setTimeout 轮询等待组件节点真实挂载稳定，完全脱离 requestAnimationFrame 且带 Swift 硬超时。
    func waitForRenderSettle(on webView: WKWebView, expectWidgets: Bool, startMs: Int64) async -> Bool {
        guard let timeoutMs = remainingStepTimeoutMs(
            maxStepMs: AppConstants.offscreenSettleTimeoutMs,
            startMs: startMs
        ) else {
            return false
        }
        let arguments: [String: Any] = [
            AppConstants.offscreenArgExpectWidgets: expectWidgets,
            AppConstants.offscreenArgMaxWaitMs: AppConstants.offscreenSettleMaxWaitMs,
            AppConstants.offscreenArgPollIntervalMs: AppConstants.offscreenSettlePollIntervalMs,
            AppConstants.offscreenArgExtraDelayMs: AppConstants.offscreenSettleExtraDelayMs,
        ]
        return await runWithTimeout(timeoutMs: timeoutMs, fallback: false) { [weak self] finish in
            webView.callAsyncJavaScript(
                AppConstants.offscreenWaitSettleScript,
                arguments: arguments,
                in: nil,
                in: .page
            ) { result in
                let outcome = Self.extractAsyncBoolOutcome(result)
                Task { @MainActor [weak self] in
                    if let reason = outcome.errorReason {
                        self?.logger.warning("Offscreen settle script failed: \(reason, privacy: .public)")
                    }
                    finish(outcome.settled)
                }
            }
        }
    }

    /// 在离屏画布执行受超时守卫的 DOM 视觉体检脚本并在单一边界解码为强类型缺陷数组。
    func inspectDOMIssues(on webView: WKWebView, startMs: Int64) async -> [DOMVisualIssue]? {
        guard let json = await evaluateStringScript(
            AppConstants.offscreenDOMInspectScript,
            on: webView,
            maxStepMs: AppConstants.offscreenScriptTimeoutMs,
            startMs: startMs
        ) else {
            return nil
        }
        guard let data = json.data(using: .utf8) else {
            return []
        }
        return (try? decoder.decode([DOMVisualIssue].self, from: data)) ?? []
    }

    /// 调用 WKWebView 离屏快照接口按目标裁剪矩形捕获真实画面并施加双超时保护返回 1x PNG 数据。
    func capturePNG(on webView: WKWebView, cropRect: CGRect, startMs: Int64) async -> Data? {
        guard let timeoutMs = remainingStepTimeoutMs(
            maxStepMs: AppConstants.offscreenSnapshotTimeoutMs,
            startMs: startMs
        ) else {
            return nil
        }
        let targetWidth = max(1, Int(cropRect.width.rounded()))
        let targetHeight = max(1, Int(cropRect.height.rounded()))
        let targetSize = CGSize(width: targetWidth, height: targetHeight)
        let config = WKSnapshotConfiguration()
        config.rect = cropRect
        config.snapshotWidth = NSNumber(value: targetWidth)
        return await runWithTimeout(timeoutMs: timeoutMs, fallback: nil) { [weak self] finish in
            webView.takeSnapshot(with: config) { image, error in
                let reason = error?.localizedDescription
                let encoded = image.flatMap { Self.encodePNGData(from: $0, targetSize: targetSize) }
                Task { @MainActor [weak self] in
                    if let reason {
                        self?.logger.warning("Offscreen WKWebView snapshot failed: \(reason, privacy: .public)")
                    }
                    finish(encoded)
                }
            }
        }
    }

    /// 以有界超时执行无返回值 JS 脚本并返回是否执行成功。
    private func evaluateBoolScript(
        _ script: String,
        on webView: WKWebView,
        maxStepMs: UInt64,
        startMs: Int64
    ) async -> Bool {
        guard let timeoutMs = remainingStepTimeoutMs(maxStepMs: maxStepMs, startMs: startMs) else {
            return false
        }
        return await runWithTimeout(timeoutMs: timeoutMs, fallback: false) { [weak self] finish in
            webView.evaluateJavaScript(script) { _, error in
                let reason = error?.localizedDescription
                let succeeded = reason == nil
                Task { @MainActor [weak self] in
                    if let reason {
                        self?.logger.warning("Offscreen JS execution failed: \(reason, privacy: .public)")
                    }
                    finish(succeeded)
                }
            }
        }
    }

    /// 以有界超时执行返回字符串的 JS 脚本，执行失败或超时时返回空值。
    private func evaluateStringScript(
        _ script: String,
        on webView: WKWebView,
        maxStepMs: UInt64,
        startMs: Int64
    ) async -> String? {
        guard let timeoutMs = remainingStepTimeoutMs(maxStepMs: maxStepMs, startMs: startMs) else {
            return nil
        }
        return await runWithTimeout(timeoutMs: timeoutMs, fallback: nil) { [weak self] finish in
            webView.evaluateJavaScript(script) { raw, error in
                let reason = error?.localizedDescription
                let text = raw as? String
                Task { @MainActor [weak self] in
                    if let reason {
                        self?.logger.warning("Offscreen JS string query failed: \(reason, privacy: .public)")
                    }
                    finish(text)
                }
            }
        }
    }

    /// 输出单次离屏渲染验证的阶段耗时、DOM 缺陷数与截图字节数结构化日志。
    private func logCaptureMetrics(
        widgetsCount: Int,
        loadMs: Int,
        injectMs: Int,
        domIssuesCount: Int,
        pngBytes: Int,
        totalMs: Int
    ) {
        logger.info(
            """
            Offscreen verify completed: widgets=\(widgetsCount, privacy: .public) \
            loadMs=\(loadMs, privacy: .public) \
            injectMs=\(injectMs, privacy: .public) \
            domIssues=\(domIssuesCount, privacy: .public) \
            pngBytes=\(pngBytes, privacy: .public) \
            totalMs=\(totalMs, privacy: .public)
            """
        )
    }

    /// 从异步 JS 回调结果中提取可跨并发域传递的布尔状态与可选错误说明。
    private nonisolated static func extractAsyncBoolOutcome(
        _ result: Result<Any, any Error>
    ) -> (settled: Bool, errorReason: String?) {
        switch result {
        case .success(let value):
            ((value as? Bool) ?? false, nil)
        case .failure(let error):
            (false, error.localizedDescription)
        }
    }

    /// 将 AppKit NSImage 精确重采样至目标 1x 逻辑像素尺寸并无损编码为标准 PNG 字节数据。
    private nonisolated static func encodePNGData(from image: NSImage, targetSize: CGSize) -> Data? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let targetWidth = max(1, Int(targetSize.width.rounded()))
        let targetHeight = max(1, Int(targetSize.height.rounded()))
        if cgImage.width == targetWidth && cgImage.height == targetHeight {
            return NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:])
        }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let context = CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: AppConstants.bitsPerComponentRGBA,
            bytesPerRow: targetWidth * AppConstants.bytesPerPixelRGBA,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }
        context.interpolationQuality = .high
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        guard let resized = context.makeImage() else {
            return nil
        }
        return NSBitmapImageRep(cgImage: resized).representation(using: .png, properties: [:])
    }

    /// 根据当前主题外观与壁纸色调选取对应离屏模拟渐变壁纸。
    private func wallpaperGradient(for theme: ThemeState) -> String {
        if theme.wallpaperTone == .vibrant {
            return AppConstants.offscreenWallpaperVibrantGradient
        }
        return theme.appearance == .light
            ? AppConstants.offscreenWallpaperLightGradient
            : AppConstants.offscreenWallpaperDarkGradient
    }
}
