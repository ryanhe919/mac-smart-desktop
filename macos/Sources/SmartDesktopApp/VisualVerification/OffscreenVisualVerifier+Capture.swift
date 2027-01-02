// 扩展 OffscreenVisualVerifier 实现全流程超时受控的快照注入、渲染轮询、DOM 体检与真图捕获。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore
import WebKit

/// 封装离屏快照注入与背景着底完成后的耗时及真实壁纸应用标记。
private struct PreparedSurfaceOutcome {
    let injectMs: Int
    let usedRealBackdrop: Bool
}

/// 为 OffscreenVisualVerifier 扩展受超时守卫的快照注入、渲染等待、DOM 体检与 PNG 编码能力。
extension OffscreenVisualVerifier {
    /// 顺序执行候选快照注入、真实壁纸或渐变着底、挂载等待、DOM 体检与整桌合成或裁剪捕获。
    func executeCapturePipeline(
        snapshot: StateSnapshot,
        targetWidgetId: String?,
        backdrop: DesktopBackdropSnapshot?,
        canvasSize: CGSize,
        webView: WKWebView,
        startMs: Int64,
        loadMs: Int
    ) async -> VisualCaptureResult {
        guard let prepared = await prepareSnapshotSurface(
            snapshot: snapshot,
            backdrop: backdrop,
            webView: webView,
            startMs: startMs
        ) else {
            return makeDegradedResult(stage: Task.isCancelled ? "cancelled" : "prepare", startMs: startMs)
        }
        guard await enforceMockSurface(on: webView, startMs: startMs) else {
            return makeDegradedResult(stage: Task.isCancelled ? "cancelled" : "surface", startMs: startMs)
        }
        guard let allDOMIssues = await inspectDOMIssues(on: webView, startMs: startMs) else {
            return makeDegradedResult(stage: Task.isCancelled ? "cancelled" : "dom_inspect", startMs: startMs)
        }
        guard !Task.isCancelled else {
            return makeDegradedResult(stage: "cancelled", startMs: startMs)
        }
        let domIssues = Self.filterDOMIssues(allDOMIssues, for: targetWidgetId)
        let effectiveBackdrop = Self.resolveEffectiveBackdrop(
            backdrop,
            didApplyRealWallpaper: prepared.usedRealBackdrop
        )
        let output = await captureFinalPNG(
            backdrop: effectiveBackdrop,
            canvasSize: canvasSize,
            targetWidgetId: targetWidgetId,
            on: webView,
            startMs: startMs
        )
        let totalMs = elapsedMs(since: startMs)
        logCaptureMetrics(
            source: output.source,
            outputSize: output.size,
            widgetsCount: snapshot.widgets.count,
            loadMs: loadMs,
            injectMs: prepared.injectMs,
            domIssuesCount: domIssues.count,
            pngBytes: output.pngData?.count ?? 0,
            totalMs: totalMs
        )
        return VisualCaptureResult(pngData: output.pngData, domIssues: domIssues, captureLatencyMs: totalMs)
    }

    /// 注入候选快照、铺设真实壁纸或渐变底图并轮询等待组件节点挂载稳定，失败时返回空结果。
    private func prepareSnapshotSurface(
        snapshot: StateSnapshot,
        backdrop: DesktopBackdropSnapshot?,
        webView: WKWebView,
        startMs: Int64
    ) async -> PreparedSurfaceOutcome? {
        let injectStartMs = clock.nowTimestampMs()
        let injected = await injectCandidateSnapshot(snapshot, into: webView, timestampMs: startMs, startMs: startMs)
        guard injected else {
            return nil
        }
        let backdropResult = await applySurfaceBackdrop(
            theme: snapshot.theme,
            backdrop: backdrop,
            to: webView,
            startMs: startMs
        )
        guard backdropResult.succeeded else {
            return nil
        }
        let injectMs = elapsedMs(since: injectStartMs)
        let settled = await waitForRenderSettle(
            on: webView,
            expectWidgets: !snapshot.widgets.isEmpty,
            startMs: startMs
        )
        guard settled else {
            return nil
        }
        return PreparedSurfaceOutcome(
            injectMs: injectMs,
            usedRealBackdrop: backdropResult.usedRealBackdrop
        )
    }

    /// 按是否存在真实桌面背景分别执行整桌合成裁剪或传统离屏渐变画布截屏编码。
    private func captureFinalPNG(
        backdrop: DesktopBackdropSnapshot?,
        canvasSize: CGSize,
        targetWidgetId: String?,
        on webView: WKWebView,
        startMs: Int64
    ) async -> (pngData: Data?, source: DesktopBackdropSource, size: CGSize) {
        if let backdrop {
            let png = await captureCompositedDesktopPNG(
                backdrop: backdrop,
                canvasSize: canvasSize,
                targetWidgetId: targetWidgetId,
                on: webView,
                startMs: startMs
            )
            return (png.data, backdrop.source, png.size)
        }
        let cropRect: CGRect = if let targetWidgetId {
            await resolveWidgetCropRect(
                widgetId: targetWidgetId,
                viewportSize: canvasSize,
                on: webView,
                startMs: startMs
            )
        } else {
            fullViewportRect(size: canvasSize)
        }
        let data = await capturePNG(on: webView, cropRect: cropRect, startMs: startMs)
        return (data, .gradientFallback, cropRect.size)
    }

    /// 捕获离屏完整画布并合成至真实桌面背景，单组件模式附带 48px 周边桌面环境特写裁剪。
    private func captureCompositedDesktopPNG(
        backdrop: DesktopBackdropSnapshot,
        canvasSize: CGSize,
        targetWidgetId: String?,
        on webView: WKWebView,
        startMs: Int64
    ) async -> (data: Data?, size: CGSize) {
        let fullCanvasRect = CGRect(origin: .zero, size: canvasSize)
        guard let canvasImage = await captureCGImage(on: webView, cropRect: fullCanvasRect, startMs: startMs),
              let composited = Self.compositeCanvasImage(
                  canvasImage,
                  onto: backdrop.fullDesktopImage,
                  canvasRectInDesktop: backdrop.geometry.canvasRectInDesktop
              ) else {
            return (nil, backdrop.geometry.outputDesktopSize)
        }
        var outputImage = composited
        if let targetWidgetId,
           let widgetRect = await queryWidgetRectInCanvas(widgetId: targetWidgetId, on: webView, startMs: startMs),
           let cropRect = Self.mapWidgetRectToDesktop(
               widgetRect,
               canvasRectInDesktop: backdrop.geometry.canvasRectInDesktop,
               desktopSize: backdrop.geometry.outputDesktopSize,
               padding: AppConstants.offscreenDesktopWidgetContextPaddingPx
           ),
           let cropped = Self.cropCGImage(composited, to: cropRect) {
            outputImage = cropped
        }
        let finalSize = CGSize(width: outputImage.width, height: outputImage.height)
        return (Self.encodePNG(from: outputImage), finalSize)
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
            AppConstants.offscreenArgSandboxExtraDelayMs: AppConstants.offscreenSandboxSettleExtraDelayMs,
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

    /// 调用 WKWebView 离屏快照接口按目标裁剪矩形捕获真实画面并重采样返回 1x CGImage。
    func captureCGImage(on webView: WKWebView, cropRect: CGRect, startMs: Int64) async -> CGImage? {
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
        let box = await runWithTimeout(timeoutMs: timeoutMs, fallback: nil) { [weak self] finish in
            webView.takeSnapshot(with: config) { image, error in
                let reason = error?.localizedDescription
                let resized = image
                    .flatMap { $0.cgImage(forProposedRect: nil, context: nil, hints: nil) }
                    .flatMap { Self.resizeCGImage($0, to: targetSize) }
                    .map(SendableCGImageBox.init(image:))
                Task { @MainActor [weak self] in
                    if let reason {
                        self?.logger.warning("Offscreen WKWebView snapshot failed: \(reason, privacy: .public)")
                    }
                    finish(resized)
                }
            }
        }
        return box?.image
    }

    /// 调用 WKWebView 离屏快照接口按目标裁剪矩形捕获真实画面并无损编码为 1x PNG 数据。
    func capturePNG(on webView: WKWebView, cropRect: CGRect, startMs: Int64) async -> Data? {
        guard let cgImage = await captureCGImage(on: webView, cropRect: cropRect, startMs: startMs) else {
            return nil
        }
        return Self.encodePNG(from: cgImage)
    }

    /// 以有界超时执行无返回值 JS 脚本并返回是否执行成功。
    func evaluateBoolScript(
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

    /// 输出单次视觉验证的捕获层级、输出分辨率、阶段耗时、DOM 缺陷数与字节数结构化日志。
    func logCaptureMetrics(
        source: DesktopBackdropSource,
        outputSize: CGSize,
        widgetsCount: Int,
        loadMs: Int,
        injectMs: Int,
        domIssuesCount: Int,
        pngBytes: Int,
        totalMs: Int
    ) {
        let widthPx = Int(outputSize.width.rounded())
        let heightPx = Int(outputSize.height.rounded())
        logger.info(
            """
            Offscreen verify completed: source=\(source.rawValue, privacy: .public) \
            size=\(widthPx, privacy: .public)x\(heightPx, privacy: .public) \
            widgets=\(widgetsCount, privacy: .public) \
            loadMs=\(loadMs, privacy: .public) \
            injectMs=\(injectMs, privacy: .public) \
            domIssues=\(domIssuesCount, privacy: .public) \
            pngBytes=\(pngBytes, privacy: .public) \
            totalMs=\(totalMs, privacy: .public)
            """
        )
    }

    /// 从异步 JS 回调结果中提取可跨并发域传递的布尔状态与可选错误说明。
    nonisolated static func extractAsyncBoolOutcome(
        _ result: Result<Any, any Error>
    ) -> (settled: Bool, errorReason: String?) {
        switch result {
        case let .success(value):
            ((value as? Bool) ?? false, nil)
        case let .failure(error):
            (false, error.localizedDescription)
        }
    }
}
