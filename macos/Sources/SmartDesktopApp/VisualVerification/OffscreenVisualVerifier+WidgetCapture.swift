// 扩展 OffscreenVisualVerifier 实现单组件边界查询、留白裁剪夹紧、DOM 缺陷过滤与超时防重入句柄。
import CoreGraphics
import Foundation
import OSLog
import SmartDesktopCore
import WebKit

/// 为 OffscreenVisualVerifier 扩展单组件特写裁剪计算与目标 DOM 缺陷过滤辅助能力。
extension OffscreenVisualVerifier {
    /// 查询目标小组件在离屏画布坐标系中的原始边界矩形，未命中或失败时返回空值。
    func queryWidgetRectInCanvas(
        widgetId: String,
        on webView: WKWebView,
        startMs: Int64
    ) async -> CGRect? {
        guard let json = await queryWidgetBoundingRectJSON(widgetId: widgetId, on: webView, startMs: startMs),
              let data = json.data(using: .utf8),
              let box = try? decoder.decode(DOMBoundingBox.self, from: data) else {
            return nil
        }
        return CGRect(x: box.x, y: box.y, width: box.width, height: box.height)
    }

    /// 查询目标小组件离屏渲染边界矩形、叠加四周留白并夹紧至指定离屏视口范围内。
    func resolveWidgetCropRect(
        widgetId: String,
        viewportSize: CGSize = CGSize(
            width: AppConstants.offscreenVerifierWidth,
            height: AppConstants.offscreenVerifierHeight
        ),
        on webView: WKWebView,
        startMs: Int64
    ) async -> CGRect {
        let fullRect = fullViewportRect(size: viewportSize)
        guard let raw = await queryWidgetRectInCanvas(widgetId: widgetId, on: webView, startMs: startMs) else {
            return fullRect
        }
        return Self.clampedWidgetCropRect(
            from: raw,
            viewportWidth: viewportSize.width,
            viewportHeight: viewportSize.height,
            padding: AppConstants.offscreenWidgetCropPaddingPx
        ) ?? fullRect
    }

    /// 返回按目标尺寸构造的完整逻辑视口矩形。
    func fullViewportRect(
        size: CGSize = CGSize(
            width: AppConstants.offscreenVerifierWidth,
            height: AppConstants.offscreenVerifierHeight
        )
    ) -> CGRect {
        CGRect(origin: .zero, size: size)
    }

    /// 为原始组件边界矩形四周增加留白并严格夹紧到离屏视口范围内，尺寸坍塌时返回空值。
    public nonisolated static func clampedWidgetCropRect(
        from rawRect: CGRect,
        viewportWidth: CGFloat,
        viewportHeight: CGFloat,
        padding: CGFloat
    ) -> CGRect? {
        guard rawRect.origin.x.isFinite, rawRect.origin.y.isFinite,
              rawRect.size.width.isFinite, rawRect.size.height.isFinite,
              rawRect.size.width >= AppConstants.offscreenMinCropDimensionPx,
              rawRect.size.height >= AppConstants.offscreenMinCropDimensionPx else {
            return nil
        }
        let minX = max(0, rawRect.minX - padding)
        let minY = max(0, rawRect.minY - padding)
        let maxX = min(viewportWidth, rawRect.maxX + padding)
        let maxY = min(viewportHeight, rawRect.maxY + padding)
        let width = maxX - minX
        let height = maxY - minY
        guard width >= AppConstants.offscreenMinCropDimensionPx,
              height >= AppConstants.offscreenMinCropDimensionPx else {
            return nil
        }
        return CGRect(x: minX, y: minY, width: width, height: height)
    }

    /// 按可选目标组件标识过滤离屏 DOM 体检缺陷，保留目标组件自身及与其碰撞的条目。
    public nonisolated static func filterDOMIssues(
        _ issues: [DOMVisualIssue],
        for targetWidgetId: String?
    ) -> [DOMVisualIssue] {
        guard let targetWidgetId else {
            return issues
        }
        return issues.filter { issue in
            issue.widgetId == targetWidgetId
                || (issue.kind == .domOverlap && issue.detail.contains(targetWidgetId))
        }
    }

    /// 通过受超时守卫的异步参数化脚本安全查询单个目标组件的边界矩形 JSON。
    private func queryWidgetBoundingRectJSON(
        widgetId: String,
        on webView: WKWebView,
        startMs: Int64
    ) async -> String? {
        guard let timeoutMs = remainingStepTimeoutMs(
            maxStepMs: AppConstants.offscreenScriptTimeoutMs,
            startMs: startMs
        ) else {
            return nil
        }
        let arguments: [String: Any] = [AppConstants.offscreenArgWidgetId: widgetId]
        return await runWithTimeout(timeoutMs: timeoutMs, fallback: nil) { [weak self] finish in
            webView.callAsyncJavaScript(
                AppConstants.offscreenWidgetRectScript,
                arguments: arguments,
                in: nil,
                in: .page
            ) { result in
                let outcome = Self.extractOptionalStringOutcome(result)
                Task { @MainActor [weak self] in
                    if let reason = outcome.errorReason {
                        self?.logger.warning("Offscreen widget rect query failed: \(reason, privacy: .public)")
                    }
                    finish(outcome.text)
                }
            }
        }
    }

    /// 按先进先出顺序获取离屏验证独占执行槽位，任务取消或验证器销毁时立即唤醒并返回 false。
    func acquireVerifySlot() async -> Bool {
        if Task.isCancelled {
            return false
        }
        if !isVerifying {
            isVerifying = true
            return true
        }
        let waiterId = UUID()
        return await withTaskCancellationHandler {
            await enqueueVerifyWaiter(id: waiterId)
        } onCancel: { [weak self] in
            Task { @MainActor [weak self] in
                self?.cancelVerifyWaiter(id: waiterId)
            }
        }
    }

    /// 释放当前离屏验证独占槽位并按 FIFO 顺序将所有权直接移交给下一等待者。
    func releaseVerifySlot() {
        if !verifyWaiters.isEmpty {
            let next = verifyWaiters.removeFirst()
            next.resume(true)
            return
        }
        isVerifying = false
    }

    /// 唤醒并清空全部在 FIFO 队列中等待离屏验证槽位的调用方。
    func cancelAllVerifyWaiters() {
        let waiters = verifyWaiters
        verifyWaiters.removeAll()
        for waiter in waiters {
            waiter.resume(false)
        }
    }

    /// 在主线程以有限毫秒硬超时与协作取消守卫运行异步回调型原生操作，超时、取消或销毁时立即返回回退值。
    func runWithTimeout<T: Sendable>(
        timeoutMs: UInt64,
        fallback: T,
        operation: (@escaping @MainActor (T) -> Void) -> Void
    ) async -> T {
        guard !Task.isCancelled else {
            return fallback
        }
        let token = UUID()
        return await withTaskCancellationHandler {
            await runTimeoutContinuation(
                token: token,
                timeoutMs: timeoutMs,
                fallback: fallback,
                operation: operation
            )
        } onCancel: { [weak self] in
            Task { @MainActor [weak self] in
                self?.cancelPendingOperation(for: token)
            }
        }
    }

    /// 在主线程以有限毫秒硬超时与协作取消守卫运行异步协程，超时、取消或销毁时立即取消任务返回回退值。
    func runAsyncWithTimeout<T: Sendable>(
        timeoutMs: UInt64,
        fallback: T,
        _ operation: @escaping @MainActor () async -> T
    ) async -> T {
        guard !Task.isCancelled else {
            return fallback
        }
        let token = UUID()
        return await withTaskCancellationHandler {
            await runAsyncTimeoutContinuation(
                token: token,
                timeoutMs: timeoutMs,
                fallback: fallback,
                operation: operation
            )
        } onCancel: { [weak self] in
            Task { @MainActor [weak self] in
                self?.cancelPendingOperation(for: token)
            }
        }
    }

    /// 将单次等待者挂入 FIFO 队列，若挂入前已释放槽位或任务已取消则立即兑现续体。
    private func enqueueVerifyWaiter(id: UUID) async -> Bool {
        await withCheckedContinuation { continuation in
            let box = OnceContinuationBox(continuation: continuation)
            if Task.isCancelled {
                box.resolve(with: false)
                return
            }
            if !isVerifying {
                isVerifying = true
                box.resolve(with: true)
                return
            }
            verifyWaiters.append((id: id, resume: { acquired in
                box.resolve(with: acquired)
            }))
        }
    }

    /// 从 FIFO 等待队列移除指定已取消等待者并立即以未获取标记唤醒其续体。
    private func cancelVerifyWaiter(id: UUID) {
        guard let index = verifyWaiters.firstIndex(where: { $0.id == id }) else {
            return
        }
        let removed = verifyWaiters.remove(at: index)
        removed.resume(false)
    }

    /// 在续体内挂载回调型原生操作、超时倒计时与取消句柄并保证结果至多兑现一次。
    private func runTimeoutContinuation<T: Sendable>(
        token: UUID,
        timeoutMs: UInt64,
        fallback: T,
        operation: (@escaping @MainActor (T) -> Void) -> Void
    ) async -> T {
        await withCheckedContinuation { continuation in
            let box = OnceContinuationBox(continuation: continuation)
            let finish: @MainActor (T) -> Void = { [weak self] value in
                self?.pendingCancelHandlers.removeValue(forKey: token)
                box.resolve(with: value)
            }
            if Task.isCancelled {
                finish(fallback)
                return
            }
            pendingCancelHandlers[token] = {
                finish(fallback)
            }
            box.armTimeout(milliseconds: timeoutMs) {
                finish(fallback)
            }
            operation(finish)
        }
    }

    /// 在续体内启动受超时与取消句柄托管的异步子任务并保证结果至多兑现一次。
    private func runAsyncTimeoutContinuation<T: Sendable>(
        token: UUID,
        timeoutMs: UInt64,
        fallback: T,
        operation: @escaping @MainActor () async -> T
    ) async -> T {
        await withCheckedContinuation { continuation in
            let box = OnceContinuationBox(continuation: continuation)
            var worker: Task<Void, Never>?
            let finish: @MainActor (T) -> Void = { [weak self] value in
                self?.pendingCancelHandlers.removeValue(forKey: token)
                box.resolve(with: value)
            }
            if Task.isCancelled {
                finish(fallback)
                return
            }
            let cancelAndFinish: @MainActor () -> Void = {
                worker?.cancel()
                finish(fallback)
            }
            pendingCancelHandlers[token] = cancelAndFinish
            box.armTimeout(milliseconds: timeoutMs, onTimeout: cancelAndFinish)
            worker = Task { @MainActor in
                let value = await operation()
                finish(value)
            }
        }
    }

    /// 按唯一令牌触发并移除单条挂起超时或回调操作的取消闭包。
    private func cancelPendingOperation(for token: UUID) {
        guard let cancel = pendingCancelHandlers.removeValue(forKey: token) else {
            return
        }
        cancel()
    }

    /// 从异步脚本结果中安全提取可选字符串值与可选失败原因文本。
    private nonisolated static func extractOptionalStringOutcome(
        _ result: Result<Any, any Error>
    ) -> (text: String?, errorReason: String?) {
        switch result {
        case let .success(value):
            (value as? String, nil)
        case let .failure(error):
            (nil, error.localizedDescription)
        }
    }
}

/// 映射离屏 DOM 查询返回的小组件视口边界矩形结构。
private struct DOMBoundingBox: Decodable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
}

/// 保证挂起的离屏异步回调至多兑现一次并可由超时定时器安全中止的防重入句柄。
@MainActor
final class OnceContinuationBox<T: Sendable> {
    private var continuation: CheckedContinuation<T, Never>?
    private var timeoutTask: Task<Void, Never>?

    /// 使用待兑现协程续体初始化一次性防重入句柄。
    init(continuation: CheckedContinuation<T, Never>) {
        self.continuation = continuation
    }

    /// 启动毫秒级超时倒计时并在到期未取消时触发统一中止回调。
    func armTimeout(milliseconds: UInt64, onTimeout: @escaping @MainActor () -> Void) {
        timeoutTask = Task { @MainActor in
            let nanos = milliseconds * AppConstants.nanosecondsPerMillisecond
            do {
                try await Task.sleep(nanoseconds: nanos)
                onTimeout()
            } catch {}
        }
    }

    /// 一次性以结果值唤醒等待协程并立即取消残留超时任务。
    func resolve(with value: T) {
        guard let active = continuation else {
            return
        }
        continuation = nil
        timeoutTask?.cancel()
        timeoutTask = nil
        active.resume(returning: value)
    }
}

/// 以弱引用代理转发离屏脚本消息，避免 WKUserContentController 循环强引用。
@MainActor
final class OffscreenBridgeMessageProxy: NSObject, WKScriptMessageHandler {
    private weak var owner: OffscreenVisualVerifier?

    /// 使用所属离屏验证器实例初始化弱引用脚本消息代理。
    init(owner: OffscreenVisualVerifier) {
        self.owner = owner
        super.init()
    }

    /// 校验消息来源于 smartdesktop://app 主框架后再安全转发至离屏验证器处理。
    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        let origin = message.frameInfo.securityOrigin
        guard OffscreenVisualVerifier.isAllowedBridgeOrigin(
            isMainFrame: message.frameInfo.isMainFrame,
            protocol: origin.protocol,
            host: origin.host
        ), let raw = message.body as? String else {
            return
        }
        owner?.handleBridgeScriptMessage(raw)
    }
}
