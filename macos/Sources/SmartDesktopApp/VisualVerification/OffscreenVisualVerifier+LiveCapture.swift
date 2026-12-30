// 扩展 OffscreenVisualVerifier 实现干净桌面态下的实景直截与在线 DOM 联合审校管线。
import CoreGraphics
import Foundation
import OSLog
import SmartDesktopCore

/// 为 OffscreenVisualVerifier 扩展 Tier 1A WindowServer 实景桌面直截与在线组件裁剪能力。
extension OffscreenVisualVerifier {
    /// 满足干净桌面态、无浮层且快照指纹一致时，直接捕获实景桌面合成图并联动在线 DOM 体检。
    func tryCaptureLiveDesktop(
        snapshot: StateSnapshot,
        targetWidgetId: String?,
        startMs: Int64
    ) async -> VisualCaptureResult? {
        guard let capturer = backdropCapturer,
              let contextProvider = liveDesktopContextProvider,
              let domEvaluator = liveDOMScriptEvaluator,
              let context = contextProvider() else {
            return nil
        }
        guard isEligibleForLiveCapture(context: context, snapshot: snapshot) else {
            return nil
        }
        guard let backdropTimeout = remainingStepTimeoutMs(
            maxStepMs: AppConstants.desktopBackdropTimeoutMs,
            startMs: startMs
        ) else {
            return nil
        }
        let captured = await runAsyncWithTimeout(timeoutMs: backdropTimeout, fallback: nil) {
            await capturer.captureLiveDesktopComposite(context: context)
        }
        guard let liveBackdrop = captured else {
            return nil
        }
        guard let allDOMIssues = await inspectLiveDOMIssues(evaluator: domEvaluator, startMs: startMs) else {
            return nil
        }
        let domIssues = Self.filterDOMIssues(allDOMIssues, for: targetWidgetId)
        let finalImage = await resolveLiveFinalImage(
            backdrop: liveBackdrop,
            targetWidgetId: targetWidgetId,
            evaluator: domEvaluator,
            startMs: startMs
        )
        guard let pngData = Self.encodePNG(from: finalImage) else {
            return nil
        }
        let totalMs = elapsedMs(since: startMs)
        logCaptureMetrics(
            source: liveBackdrop.source,
            outputSize: CGSize(width: finalImage.width, height: finalImage.height),
            widgetsCount: snapshot.widgets.count,
            loadMs: 0,
            injectMs: 0,
            domIssuesCount: domIssues.count,
            pngBytes: pngData.count,
            totalMs: totalMs
        )
        return VisualCaptureResult(pngData: pngData, domIssues: domIssues, captureLatencyMs: totalMs)
    }

    /// 校验实机桌面上下文是否可见、处于桌面态、无浮层遮挡且快照指纹与目标一致。
    private func isEligibleForLiveCapture(
        context: LiveDesktopCaptureContext,
        snapshot: StateSnapshot
    ) -> Bool {
        context.isCanvasVisible
            && context.windowMode == .desktop
            && !context.hasActiveOverlay
            && context.snapshotSignature == LiveDesktopCaptureContext.snapshotSignature(for: snapshot)
    }

    /// 在在线真实画布中以超时守卫执行 DOM 视觉体检脚本并解码强类型缺陷列表。
    private func inspectLiveDOMIssues(
        evaluator: @escaping @MainActor (String) async -> String?,
        startMs: Int64
    ) async -> [DOMVisualIssue]? {
        guard let timeoutMs = remainingStepTimeoutMs(
            maxStepMs: AppConstants.offscreenScriptTimeoutMs,
            startMs: startMs
        ) else {
            return nil
        }
        let json = await runAsyncWithTimeout(timeoutMs: timeoutMs, fallback: nil) {
            await evaluator(AppConstants.offscreenDOMInspectScript)
        }
        guard let json else {
            return nil
        }
        guard let data = json.data(using: .utf8) else {
            return []
        }
        return (try? decoder.decode([DOMVisualIssue].self, from: data)) ?? []
    }

    /// 按可选目标组件标识决定输出完整实景桌面图或带周边桌面环境的单组件特写裁剪图。
    private func resolveLiveFinalImage(
        backdrop: DesktopBackdropSnapshot,
        targetWidgetId: String?,
        evaluator: @escaping @MainActor (String) async -> String?,
        startMs: Int64
    ) async -> CGImage {
        guard let targetWidgetId,
              let scaledRect = await queryLiveScaledWidgetRect(
                  widgetId: targetWidgetId,
                  canvasRectInDesktop: backdrop.geometry.canvasRectInDesktop,
                  evaluator: evaluator,
                  startMs: startMs
              ),
              let cropRect = Self.mapWidgetRectToDesktop(
                  scaledRect,
                  canvasRectInDesktop: backdrop.geometry.canvasRectInDesktop,
                  desktopSize: backdrop.geometry.outputDesktopSize,
                  padding: AppConstants.offscreenDesktopWidgetContextPaddingPx
              ),
              let cropped = Self.cropCGImage(backdrop.fullDesktopImage, to: cropRect) else {
            return backdrop.fullDesktopImage
        }
        return cropped
    }

    /// 在在线画布查询目标组件矩形并按在线视口到输出画布的比例换算为画布内像素矩形。
    private func queryLiveScaledWidgetRect(
        widgetId: String,
        canvasRectInDesktop: CGRect,
        evaluator: @escaping @MainActor (String) async -> String?,
        startMs: Int64
    ) async -> CGRect? {
        guard let script = Self.makeLiveWidgetRectScript(for: widgetId),
              let timeoutMs = remainingStepTimeoutMs(
                  maxStepMs: AppConstants.offscreenScriptTimeoutMs,
                  startMs: startMs
              ) else {
            return nil
        }
        let json = await runAsyncWithTimeout(timeoutMs: timeoutMs, fallback: nil) {
            await evaluator(script)
        }
        guard let json,
              let data = json.data(using: .utf8),
              let box = try? decoder.decode(LiveDOMBoundingBox.self, from: data) else {
            return nil
        }
        let scaleX = box.viewportWidth > 0 ? canvasRectInDesktop.width / box.viewportWidth : 1.0
        let scaleY = box.viewportHeight > 0 ? canvasRectInDesktop.height / box.viewportHeight : 1.0
        return CGRect(
            x: box.x * scaleX,
            y: box.y * scaleY,
            width: box.width * scaleX,
            height: box.height * scaleY
        )
    }

    /// 将目标组件标识安全编码为 JSON 字面量并拼装在线画布单组件边界查询脚本。
    private nonisolated static func makeLiveWidgetRectScript(for widgetId: String) -> String? {
        guard let data = try? JSONEncoder().encode(widgetId),
              let literal = String(data: data, encoding: .utf8) else {
            return nil
        }
        return AppConstants.liveWidgetRectScriptPrefix + literal + AppConstants.liveWidgetRectScriptSuffix
    }
}

/// 映射在线画布脚本返回的单组件边界与在线视口逻辑宽高结构。
private struct LiveDOMBoundingBox: Decodable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    let viewportWidth: Double
    let viewportHeight: Double
}
