// 扩展 AgentToolExecutor 实现第 16 号原子工具 style_widget 的组件外观换肤与氛围底图生成能力。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 AgentToolExecutor 扩展轻量组件级外观预设、模糊背景图生成与离线优雅降级执行逻辑。
extension AgentToolExecutor {
    /// 识别并执行第 16 号原子工具 style_widget，未命中时返回空值交由设计工具分发。
    func executeStyleToolIfMatched(
        call: AgentPlannedToolCall,
        context: inout AgentTurnExecutionContext
    ) async throws -> AgentToolExecutionOutput? {
        guard case let .styleWidget(args) = call.arguments else {
            return nil
        }
        return try await executeStyleWidget(call: call, args: args, context: &context)
    }

    /// 根据组件网格宽高比映射氛围背景图生图画幅比例。
    public static func aspectRatio(for grid: GridRect) -> String {
        let ratio = Double(grid.w) / Double(max(1, grid.h))
        if ratio >= LLMConstants.styleBackdropWideAspectRatioThreshold {
            return LLMConstants.styleBackdropAspectWide
        }
        if ratio >= LLMConstants.styleBackdropStandardAspectRatioThreshold {
            return LLMConstants.styleBackdropAspectStandard
        }
        return LLMConstants.styleBackdropAspectSquare
    }

    /// 工具 16：合并外观参数、按需生成或预烘焙模糊背景图、压入检查点并原子更新组件外观。
    private func executeStyleWidget(
        call: AgentPlannedToolCall,
        args: AgentStyleWidgetArguments,
        context: inout AgentTurnExecutionContext
    ) async throws -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        guard let existing = snapshot.widgets.first(where: { $0.id == args.widgetId }) else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindNotFound,
                summary: "未在活跃桌面中找到目标组件 \(args.widgetId)"
            )
        }
        var appearance = mergeScalarAppearance(base: existing.appearance ?? WidgetAppearance(), args: args)
        let backdropResolution = try await resolveStyleBackdrop(
            appearance: &appearance,
            args: args,
            existing: existing,
            theme: snapshot.theme,
            turnDeadlineMs: context.turnDeadlineMs
        )
        if let failureReason = backdropResolution.failureReason {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStyleFailed,
                summary: failureReason,
                affectedWidgetIds: [existing.id]
            )
        }
        return await commitStyledAppearance(
            call: call,
            existing: existing,
            appearance: appearance,
            resolution: backdropResolution,
            context: &context
        )
    }

    /// 将非背景图层的预设、墨水、强调色、边框、圆角、密度与装饰开关合并至目标外观。
    private func mergeScalarAppearance(
        base: WidgetAppearance,
        args: AgentStyleWidgetArguments
    ) -> WidgetAppearance {
        var updated = base
        if let preset = args.preset {
            updated.preset = preset
        }
        if let inkMode = args.inkMode {
            updated.inkMode = inkMode
        }
        if let accent = args.accentOverride {
            updated.accentOverride = accent
        }
        if let border = args.borderStyle {
            updated.borderStyle = border
        }
        if let corner = args.cornerStyle {
            updated.cornerStyle = corner
        }
        if let density = args.density {
            updated.density = density
        }
        if let incoming = args.decorations {
            var merged = updated.decorations ?? WidgetDecorationsConfig()
            merged.showEyebrow = incoming.showEyebrow ?? merged.showEyebrow
            merged.topAccentBar = incoming.topAccentBar ?? merged.topAccentBar
            merged.grainOverlay = incoming.grainOverlay ?? merged.grainOverlay
            merged.cursorSpecular = incoming.cursorSpecular ?? merged.cursorSpecular
            updated.decorations = merged
        }
        return updated
    }

    /// 按清空、AI 生图、内置氛围图、类型切换与模糊重烘焙优先级更新背景图层配置。
    private func resolveStyleBackdrop(
        appearance: inout WidgetAppearance,
        args: AgentStyleWidgetArguments,
        existing: WidgetInstance,
        theme: ThemeState,
        turnDeadlineMs: Int64?
    ) async throws -> StyleBackdropResolution {
        if args.clearBackdrop == true {
            appearance.backdrop = WidgetBackdropConfig(kind: .none)
            return StyleBackdropResolution()
        }
        if let aiPrompt = args.aiBackdropPrompt {
            return try await applyAIGeneratedBackdrop(
                appearance: &appearance,
                args: args,
                aiPrompt: aiPrompt,
                existing: existing,
                theme: theme,
                turnDeadlineMs: turnDeadlineMs
            )
        }
        if let builtinId = args.builtinAssetId {
            applyBuiltinBackdrop(appearance: &appearance, args: args, builtinAssetId: builtinId)
            return StyleBackdropResolution()
        }
        return await updateExistingOrTypedBackdrop(appearance: &appearance, args: args)
    }

    /// 调用三通道生图与资产预烘焙生成氛围底图，遇到离线或无生图通道时优雅降级为重彩磨砂染。
    private func applyAIGeneratedBackdrop(
        appearance: inout WidgetAppearance,
        args: AgentStyleWidgetArguments,
        aiPrompt: String,
        existing: WidgetInstance,
        theme: ThemeState,
        turnDeadlineMs: Int64?
    ) async throws -> StyleBackdropResolution {
        let blur = args.blurRadiusPx
            ?? appearance.backdrop?.image?.blurRadiusPx
            ?? CoreConstants.widgetBackdropDefaultBlurRadiusPx
        guard let assetStore else {
            return degradeToTintedFrost(
                appearance: &appearance,
                args: args,
                theme: theme,
                reason: "当前环境未启用背景图资产库"
            )
        }
        let redactedPrompt = redactor.redactText(aiPrompt)
        let aspectRatio = Self.aspectRatio(for: existing.grid)
        let request = LLMImageGenerationRequest(
            prompt: "\(redactedPrompt). \(LLMConstants.styleBackdropPromptGuardSuffix)",
            aspectRatio: aspectRatio,
            appearance: theme.appearance,
            accentColor: args.accentOverride ?? appearance.accentOverride ?? theme.accentColor,
            timeoutSeconds: LLMConstants.wallpaperImageGenTimeoutSeconds
        )
        let deadlineMs = await gateway.resolvedDeadlineMs(from: turnDeadlineMs, localClock: clock)
        do {
            let generated = try await gateway.generateImage(request, deadlineMs: deadlineMs)
            let stored = try await assetStore.storeBackdropImage(data: generated.imageData, blurRadiusPx: blur)
            let imageConfig = makeAIBackdropImageConfig(
                stored: stored,
                existing: appearance.backdrop?.image,
                args: args,
                blur: blur,
                prompt: redactedPrompt
            )
            appearance.backdrop = WidgetBackdropConfig(kind: .image, image: imageConfig)
            if args.preset == nil, appearance.preset == nil {
                appearance.preset = .frostedPhoto
            }
            return StyleBackdropResolution(generatedAssetRef: stored.assetRef, aspectRatio: aspectRatio)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as SmartDesktopError where error.code == .llmUnavailable {
            return degradeToTintedFrost(
                appearance: &appearance,
                args: args,
                theme: theme,
                reason: error.userMessage
            )
        } catch {
            let reason = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
            return StyleBackdropResolution(failureReason: "生成组件氛围背景图失败：\(reason)")
        }
    }

    /// 组装 AI 氛围背景图预烘焙落盘后的强类型图片配置与光学元数据。
    private func makeAIBackdropImageConfig(
        stored: StoredWidgetBackdropAsset,
        existing: WidgetBackdropImageConfig?,
        args: AgentStyleWidgetArguments,
        blur: Double,
        prompt: String
    ) -> WidgetBackdropImageConfig {
        WidgetBackdropImageConfig(
            source: .aiGenerated,
            assetRef: stored.assetRef,
            focalPoint: existing?.focalPoint,
            blurRadiusPx: blur,
            opacity: args.opacity ?? existing?.opacity ?? CoreConstants.widgetBackdropDefaultOpacity,
            scrimStrength: args.scrimStrength ?? existing?.scrimStrength ?? .auto,
            scrimOpacityFloor: args.scrimOpacityFloor
                ?? existing?.scrimOpacityFloor
                ?? CoreConstants.widgetBackdropMinScrimOpacityFloor,
            vignette: existing?.vignette ?? CoreConstants.widgetBackdropDefaultVignette,
            dominantColor: stored.dominantColor,
            avgLuminance: stored.avgLuminance,
            p90Luminance: stored.p90Luminance,
            prompt: String(prompt.prefix(CoreConstants.widgetAssetMaxPromptLength))
        )
    }

    /// 在生图通道不可用或离线模式下优雅降级为 tinted_frost 预设并保留推荐强调色。
    private func degradeToTintedFrost(
        appearance: inout WidgetAppearance,
        args: AgentStyleWidgetArguments,
        theme: ThemeState,
        reason: String
    ) -> StyleBackdropResolution {
        if args.preset == nil || args.preset == .frostedPhoto {
            appearance.preset = .tintedFrost
        }
        appearance.accentOverride = args.accentOverride ?? appearance.accentOverride ?? theme.accentColor
        if appearance.backdrop?.kind == .image, appearance.backdrop?.image == nil {
            appearance.backdrop = WidgetBackdropConfig(kind: .none)
        }
        logger.info("Degraded style_widget AI backdrop to tinted_frost: \(reason, privacy: .public)")
        return StyleBackdropResolution(degradedNote: "当前通道不支持生图，已优雅降级为重彩磨砂染（tinted_frost）")
    }

    /// 为目标组件装配内置低频氛围图配置并在未显式指定预设时切至朦胧氛围图风格。
    private func applyBuiltinBackdrop(
        appearance: inout WidgetAppearance,
        args: AgentStyleWidgetArguments,
        builtinAssetId: String
    ) {
        let existingImage = appearance.backdrop?.image
        let imageConfig = WidgetBackdropImageConfig(
            source: .builtin,
            assetRef: builtinAssetId,
            focalPoint: existingImage?.focalPoint,
            blurRadiusPx: args.blurRadiusPx ?? existingImage?.blurRadiusPx ?? CoreConstants.widgetBackdropDefaultBlurRadiusPx,
            opacity: args.opacity ?? existingImage?.opacity ?? CoreConstants.widgetBackdropDefaultOpacity,
            scrimStrength: args.scrimStrength ?? existingImage?.scrimStrength ?? .auto,
            scrimOpacityFloor: args.scrimOpacityFloor
                ?? existingImage?.scrimOpacityFloor
                ?? CoreConstants.widgetBackdropMinScrimOpacityFloor,
            vignette: existingImage?.vignette ?? CoreConstants.widgetBackdropDefaultVignette
        )
        appearance.backdrop = WidgetBackdropConfig(kind: .image, image: imageConfig)
        if args.preset == nil, appearance.preset == nil {
            appearance.preset = .frostedPhoto
        }
    }

    /// 更新背景类型或微调既有背景图模糊半径、不透明度与护盾参数并按需重烘焙托管资产。
    private func updateExistingOrTypedBackdrop(
        appearance: inout WidgetAppearance,
        args: AgentStyleWidgetArguments
    ) async -> StyleBackdropResolution {
        if let kind = args.backdropKind {
            var current = appearance.backdrop ?? WidgetBackdropConfig(kind: kind)
            current.kind = kind
            appearance.backdrop = current
        }
        guard var image = appearance.backdrop?.image else {
            return StyleBackdropResolution()
        }
        let oldBlur = image.blurRadiusPx
        if let blur = args.blurRadiusPx {
            image.blurRadiusPx = blur
        }
        if let opacity = args.opacity {
            image.opacity = opacity
        }
        if let scrimStrength = args.scrimStrength {
            image.scrimStrength = scrimStrength
        }
        if let floor = args.scrimOpacityFloor {
            image.scrimOpacityFloor = floor
        }
        if let newBlur = args.blurRadiusPx,
           newBlur != oldBlur,
           image.source == .userFile || image.source == .aiGenerated,
           let assetStore,
           let reblurred = try? await assetStore.reblurBackdropAsset(assetRef: image.assetRef, blurRadiusPx: newBlur) {
            image.assetRef = reblurred.assetRef
            image.dominantColor = reblurred.dominantColor
            image.avgLuminance = reblurred.avgLuminance
            image.p90Luminance = reblurred.p90Luminance
        }
        appearance.backdrop?.image = image
        return StyleBackdropResolution()
    }

    /// 校验合并后的外观配置、压入可撤销检查点并提交至权威存储返回结构化工具结果。
    private func commitStyledAppearance(
        call: AgentPlannedToolCall,
        existing: WidgetInstance,
        appearance: WidgetAppearance,
        resolution: StyleBackdropResolution,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let validated: WidgetAppearance
        do {
            validated = try WidgetAppearanceValidator.validated(appearance)
        } catch {
            let reason = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStyleFailed,
                summary: "外观参数校验失败：\(reason)",
                affectedWidgetIds: [existing.id]
            )
        }
        await ensureCheckpointSaved(context: &context)
        do {
            let updated = try await updateAppearanceOnMain(widgetId: existing.id, appearance: validated)
            let presetLabel = validated.preset?.rawValue ?? WidgetStylePreset.liquidGlass.rawValue
            let baseSummary = "已将「\(existing.title)」的外观调整为 \(presetLabel)"
            let summaryText = resolution.degradedNote.map { "\(baseSummary)（\($0)）" } ?? baseSummary
            let assetPart = resolution.generatedAssetRef.map { " assetRef=\($0)" } ?? ""
            let ratioPart = resolution.aspectRatio.map { " aspectRatio=\($0)" } ?? ""
            let degradedPart = resolution.degradedNote != nil ? " degraded=tinted_frost" : ""
            let obs = "[\(call.callId) style_widget OK] id=\(existing.id) preset=\(presetLabel)"
                + "\(assetPart)\(ratioPart)\(degradedPart)"
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .completed,
                    summary: summaryText,
                    affectedWidgetIds: [existing.id]
                ),
                observationForModel: clampedObservation(obs),
                mutatedSnapshot: updated.snapshot
            )
        } catch {
            let reason = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStoreFailed,
                summary: "保存组件外观失败：\(reason)",
                affectedWidgetIds: [existing.id]
            )
        }
    }

    /// 在主线程提交组件外观更新并返回最新组件与权威桌面快照。
    @MainActor
    private func updateAppearanceOnMain(
        widgetId: String,
        appearance: WidgetAppearance
    ) throws -> (widget: WidgetInstance, snapshot: StateSnapshot) {
        try store.updateWidgetAppearance(
            id: widgetId,
            appearance: appearance,
            applyToAll: false,
            setAsDefault: false
        )
    }
}

/// 封装 style_widget 背景图解析过程的生成资产、画幅、降级提示或失败原因。
private struct StyleBackdropResolution {
    var generatedAssetRef: String?
    var aspectRatio: String?
    var degradedNote: String?
    var failureReason: String?
}
