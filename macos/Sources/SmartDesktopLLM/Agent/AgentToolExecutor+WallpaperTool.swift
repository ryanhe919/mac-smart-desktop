// 扩展 AgentToolExecutor 实现第十三个原子工具：生成并安全应用适配桌面壁纸。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 AgentToolExecutor 扩展受控桌面壁纸生图与替换原子工具能力。
extension AgentToolExecutor {
    /// 匹配并执行 generate_and_apply_wallpaper 原子工具，未命中时返回 nil。
    func executeWallpaperToolIfMatched(
        call: AgentPlannedToolCall,
        context: inout AgentTurnExecutionContext
    ) async throws -> AgentToolExecutionOutput? {
        guard case let .generateAndApplyWallpaper(prompt, styleHint, aspectRatio) = call.arguments else {
            return nil
        }
        return try await executeGenerateAndApplyWallpaper(
            call: call,
            prompt: prompt,
            styleHint: styleHint,
            aspectRatio: aspectRatio,
            context: &context
        )
    }

    /// 工具 13：先生图确认成功再锁定首次原壁纸检查点，随后落盘替换桌面并回传刷新后主题观测。
    private func executeGenerateAndApplyWallpaper(
        call: AgentPlannedToolCall,
        prompt: String,
        styleHint: String?,
        aspectRatio: String?,
        context: inout AgentTurnExecutionContext
    ) async throws -> AgentToolExecutionOutput {
        guard let wallpaperManager else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindWallpaperUnavailable,
                summary: "当前运行环境不支持替换桌面壁纸"
            )
        }
        let currentSnapshot = await loadSnapshot()
        let request = buildWallpaperRequest(
            prompt: prompt,
            styleHint: styleHint,
            aspectRatio: aspectRatio,
            theme: currentSnapshot.theme
        )
        let gatewayDeadlineMs = await gateway.resolvedDeadlineMs(
            from: context.turnDeadlineMs,
            localClock: clock
        )
        let generated: LLMImageGenerationResponse
        do {
            generated = try await gateway.generateImage(request, deadlineMs: gatewayDeadlineMs)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            let reason = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindWallpaperUnavailable,
                summary: "生成桌面壁纸失败：\(reason)"
            )
        }
        let beforePath = await wallpaperManager.currentWallpaperPath()
        await recordWallpaperCheckpoint(beforePath: beforePath, context: &context)
        return await applyGeneratedWallpaperOutput(
            call: call,
            generated: generated,
            wallpaperManager: wallpaperManager
        )
    }

    /// 仅在生图成功后首次落盘换壁纸前记录原壁纸检查点或补充既有检查点的首次原壁纸路径。
    private func recordWallpaperCheckpoint(
        beforePath: String?,
        context: inout AgentTurnExecutionContext
    ) async {
        let trimmedBefore = beforePath?.trimmingCharacters(in: .whitespacesAndNewlines)
        let validBeforePath = (trimmedBefore?.isEmpty == false) ? trimmedBefore : nil
        if !context.hasSavedCheckpoint {
            let snapshot = await loadSnapshot()
            let checkpoint = DesktopCheckpoint(
                activeWidgets: snapshot.widgets,
                archivedWidgets: snapshot.archivedWidgets,
                capturedAtMs: clock.nowTimestampMs(),
                previousWallpaperPath: validBeforePath
            )
            await sessionStore.pushCheckpoint(
                AgentTurnCheckpointRecord(turnId: context.turnId, checkpoint: checkpoint),
                for: context.sessionId
            )
            context.hasSavedCheckpoint = true
            return
        }
        if let validBeforePath {
            await sessionStore.attachPreviousWallpaperPathIfUnset(
                validBeforePath,
                turnId: context.turnId,
                for: context.sessionId
            )
        }
    }

    /// 调用壁纸管理器落盘替换系统桌面并组装包含命中生图通道与刷新主题的成功观测输出。
    private func applyGeneratedWallpaperOutput(
        call: AgentPlannedToolCall,
        generated: LLMImageGenerationResponse,
        wallpaperManager: any WallpaperManaging
    ) async -> AgentToolExecutionOutput {
        do {
            let applied = try await wallpaperManager.applyGeneratedWallpaper(generated.image)
            let refreshedSnapshot = await loadSnapshot()
            let engineLabel = WallpaperImageGenSupport.engineDisplayName(for: generated.providerId)
            let theme = refreshedSnapshot.theme
            let lumText = String(format: LLMConstants.wallpaperLuminanceFormat, theme.wallpaperLuminance)
            let summaryText = "已通过 \(engineLabel) 生成并替换桌面壁纸"
            let modelNote = generated.summary.map { " summary=\"\(redactor.redactText($0))\"" } ?? ""
            let observation = "[\(call.callId) generate_and_apply_wallpaper OK] "
                + "provider=\(generated.providerId) engine=\"\(engineLabel)\" model=\(generated.modelName) "
                + "format=\(generated.image.format.rawValue) latencyMs=\(generated.latencyMs) "
                + "newTheme=(tone=\(theme.wallpaperTone.rawValue),luminance=\(lumText))"
                + "\(modelNote)"
            logger.info(
                """
                Agent applied generated wallpaper: provider=\(generated.providerId, privacy: .public) \
                model=\(generated.modelName, privacy: .public) \
                applied=\(applied.appliedPath, privacy: .private)
                """
            )
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .completed,
                    summary: summaryText,
                    affectedWidgetIds: []
                ),
                observationForModel: clampedObservation(observation),
                mutatedSnapshot: refreshedSnapshot
            )
        } catch {
            let reason = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindWallpaperApplyFailed,
                summary: "替换桌面壁纸失败：\(reason)"
            )
        }
    }

    /// 脱敏用户/模型壁纸提示词与可选风格建议并组装强类型生图请求参数。
    private func buildWallpaperRequest(
        prompt: String,
        styleHint: String?,
        aspectRatio: String?,
        theme: ThemeState
    ) -> LLMImageGenerationRequest {
        var combined = redactor.redactText(prompt)
        if let styleHint, !styleHint.isEmpty {
            combined += " Style direction: \(redactor.redactText(styleHint))."
        }
        return LLMImageGenerationRequest(
            prompt: combined,
            aspectRatio: aspectRatio ?? CoreConstants.wallpaperDefaultAspectRatio,
            appearance: theme.appearance,
            accentColor: theme.accentColor,
            timeoutSeconds: LLMConstants.wallpaperImageGenTimeoutSeconds
        )
    }
}
