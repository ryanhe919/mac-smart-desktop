// 扩展 AILayoutDesignService 实现美化终检不搭配壁纸的零阻断自动生图与安全替换闭环。
import Foundation
import OSLog
import SmartDesktopCore

/// 线程安全托管当前挂起中的后台壁纸替换任务句柄，支持取消旧轮次与确定性等待收尾。
final class PendingWallpaperTaskBox: @unchecked Sendable {
    private let lock = NSLock()
    private var entry: (id: UUID, task: Task<Void, Never>)?

    /// 取消并清空当前挂起中的后台换壁纸任务。
    func cancelAndClear() {
        let existing = takeCurrentTask()
        existing?.cancel()
    }

    /// 以最新轮次的后台换壁纸任务覆盖旧句柄并立即取消尚未完成的旧任务。
    func replace(id: UUID, task: Task<Void, Never>) {
        lock.lock()
        let previous = entry?.task
        entry = (id, task)
        lock.unlock()
        previous?.cancel()
    }

    /// 当任务标识匹配当前登记句柄时清空引用，避免误清后继轮次任务。
    func clear(ifMatches id: UUID) {
        lock.lock()
        if entry?.id == id {
            entry = nil
        }
        lock.unlock()
    }

    /// 返回当前挂起中的后台换壁纸任务句柄以供测试确定性等待。
    func currentTask() -> Task<Void, Never>? {
        lock.lock()
        defer { lock.unlock() }
        return entry?.task
    }

    /// 加锁取出并清空当前登记的后台换壁纸任务句柄。
    private func takeCurrentTask() -> Task<Void, Never>? {
        lock.lock()
        defer { lock.unlock() }
        let previous = entry?.task
        entry = nil
        return previous
    }
}

/// 为 AILayoutDesignService 扩展终检后非阻断后台壁纸生图替换与零阻断降级能力。
extension AILayoutDesignService {
    /// 根据整桌多模态审校产出的壁纸搭配评估判断是否应触发自动生图替换。
    public static func shouldReplaceWallpaper(report: VisualCritiqueReport) -> Bool {
        guard let harmony = report.wallpaperHarmony else {
            return false
        }
        return harmony.mismatch || harmony.score < CoreConstants.wallpaperHarmonyMinScore
    }

    /// 等待当前挂起中的非阻断后台换壁纸任务结束，供测试确定性同步校验。
    public func waitForPendingWallpaperTask() async {
        await pendingWallpaperTaskBox.currentTask()?.value
    }

    /// 启动非阻断后台任务执行壁纸生图替换并在收尾时广播最终就绪状态，不阻断布局 RPC 返回。
    func scheduleBackgroundWallpaperReplacement(
        requestId: String,
        targetId: String,
        report: VisualCritiqueReport,
        theme: ThemeState,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) {
        let taskId = UUID()
        let task = Task { [weak self] in
            guard let self else {
                return
            }
            defer {
                self.pendingWallpaperTaskBox.clear(ifMatches: taskId)
            }
            let replaced = await self.performBackgroundWallpaperReplacement(report: report, theme: theme)
            guard !Task.isCancelled else {
                return
            }
            let readyMessage = self.buildReadyMessage(report: report, replacedWallpaper: replaced)
            await self.emitPhase(
                .ready,
                requestId: requestId,
                targetId: targetId,
                message: readyMessage,
                onStatus: onStatus
            )
        }
        pendingWallpaperTaskBox.replace(id: taskId, task: task)
    }

    /// 在后台任务内执行生图与受控系统壁纸替换，任意失败或取消均静默降级返回 false。
    private func performBackgroundWallpaperReplacement(
        report: VisualCritiqueReport,
        theme: ThemeState
    ) async -> Bool {
        guard !Task.isCancelled, let wallpaperManager else {
            return false
        }
        let imageRequest = buildWallpaperGenerationRequest(report: report, theme: theme)
        do {
            let generated = try await gateway.generateImage(imageRequest)
            guard !Task.isCancelled else {
                return false
            }
            let applied = try await wallpaperManager.applyGeneratedWallpaper(generated.image)
            logger.info(
                """
                Auto-replaced wallpaper after beautify critique: \
                provider=\(generated.providerId, privacy: .public) \
                model=\(generated.modelName, privacy: .public) \
                latencyMs=\(generated.latencyMs, privacy: .public) \
                applied=\(applied.appliedPath, privacy: .private)
                """
            )
            return true
        } catch is CancellationError {
            return false
        } catch {
            let reason = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
            logger.warning("Auto wallpaper replacement skipped after failure: \(reason, privacy: .public)")
            return false
        }
    }

    /// 构造直接美化终态广播给画布的评分与可选自动换壁纸提示文案。
    func buildReadyMessage(report: VisualCritiqueReport, replacedWallpaper: Bool) -> String {
        let format = report.passed
            ? LLMConstants.layoutStatusReadyPassedFormat
            : LLMConstants.layoutStatusReadyBestFormat
        let base = String(format: format, report.overallScore)
        guard replacedWallpaper else {
            return base
        }
        let combined = base + LLMConstants.wallpaperStatusAppliedSuffix
        return String(combined.prefix(CoreConstants.assistantMaxProgressMessageLength))
    }

    /// 优先采用多模态审校推荐提示词并脱敏，缺失时按当前外观回退确定性液态玻璃提示词。
    private func buildWallpaperGenerationRequest(
        report: VisualCritiqueReport,
        theme: ThemeState
    ) -> LLMImageGenerationRequest {
        let rawRecommended = report.wallpaperHarmony?.recommendedPrompt?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let redactedPrompt: String = if let rawRecommended, !rawRecommended.isEmpty {
            redactor.redactText(rawRecommended)
        } else {
            WallpaperImageGenSupport.defaultFallbackPrompt(for: theme.appearance)
        }
        return LLMImageGenerationRequest(
            prompt: redactedPrompt,
            aspectRatio: CoreConstants.wallpaperDefaultAspectRatio,
            appearance: theme.appearance,
            accentColor: theme.accentColor,
            timeoutSeconds: LLMConstants.wallpaperImageGenTimeoutSeconds
        )
    }
}
