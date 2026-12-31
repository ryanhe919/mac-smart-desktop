// 扩展 BridgeRouter 处理组件外观更新、受控背景图选图生图 RPC 与孤儿背景图资产回收。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM

/// 为 BridgeRouter 扩展 widget.updateAppearance 与 widget.pickBackdropAsset 两条异步外观 RPC。
extension BridgeRouter {
    /// 识别并异步分发两条组件外观与背景图资产 RPC，命中时返回 true。
    func handleAppearanceMethodAsync(_ request: BridgeRequest, startMs: Int64) -> Bool {
        switch request.method {
        case BridgeMethod.widgetUpdateAppearance.rawValue:
            dispatchUpdateAppearanceRPC(request, startMs: startMs)
            return true
        case BridgeMethod.widgetPickBackdropAsset.rawValue:
            dispatchPickBackdropAssetRPC(request, startMs: startMs)
            return true
        default:
            return false
        }
    }

    /// 汇总权威存储与撤销检查点栈中的存活资产引用并异步清理孤儿背景图文件。
    func scheduleOrphanAssetCleanup() {
        guard let assetStore else {
            return
        }
        let storeRefs = store.referencedWidgetAssetRefs()
        let extraProvider = extraReferencedAssetRefsProvider
        Task {
            let extraRefs = await extraProvider?() ?? []
            _ = await assetStore.pruneOrphanAssets(referencedAssetRefs: storeRefs.union(extraRefs))
        }
    }

    /// 在单一信任边界解码校验 widget.updateAppearance 参数并异步完成重模糊与落盘。
    private func dispatchUpdateAppearanceRPC(_ request: BridgeRequest, startMs: Int64) {
        let params: WidgetUpdateAppearanceParams
        do {
            params = try decodeAndValidateUpdateAppearance(request.params)
        } catch let domainError as SmartDesktopError {
            sendResponse(.failure(id: request.id, error: domainError.bridgeError), methodName: request.method, startMs: startMs)
            return
        } catch {
            let invalid = SmartDesktopError.invalidParams("Invalid appearance params").bridgeError
            sendResponse(.failure(id: request.id, error: invalid), methodName: request.method, startMs: startMs)
            return
        }
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            await runUpdateAppearanceTask(requestId: request.id, methodName: request.method, startMs: startMs, params: params)
        }
    }

    /// 执行组件外观更新、按需异步重烘焙托管背景图、落盘并广播权威状态快照。
    private func runUpdateAppearanceTask(
        requestId: String,
        methodName: String,
        startMs: Int64,
        params: WidgetUpdateAppearanceParams
    ) async {
        do {
            guard let existing = store.widget(id: params.widgetId) else {
                throw SmartDesktopError.widgetNotFound("Widget '\(params.widgetId)' not found")
            }
            let resolved = try await reblurManagedBackdropIfNeeded(
                incoming: params.appearance,
                existing: existing.appearance
            )
            let mutation = try store.updateWidgetAppearance(
                id: params.widgetId,
                appearance: resolved,
                applyToAll: params.applyToAll ?? false,
                setAsDefault: params.setAsDefault ?? false
            )
            pushStateSnapshot(mutation.snapshot)
            scheduleOrphanAssetCleanup()
            let result = WidgetUpdateAppearanceResult(widget: mutation.widget, snapshot: mutation.snapshot)
            try sendResponse(BridgeResponse.success(id: requestId, payload: result), methodName: methodName, startMs: startMs)
            performHapticFeedback(.levelChange)
        } catch let domainError as SmartDesktopError {
            sendResponse(.failure(id: requestId, error: domainError.bridgeError), methodName: methodName, startMs: startMs)
        } catch {
            let fallback = SmartDesktopError.internalError("Failed updating widget appearance")
            sendResponse(.failure(id: requestId, error: fallback.bridgeError), methodName: methodName, startMs: startMs)
        }
    }

    /// 当托管背景图模糊半径相对既有配置发生变化时在后台快速重烘焙模糊位图。
    private func reblurManagedBackdropIfNeeded(
        incoming: WidgetAppearance?,
        existing: WidgetAppearance?
    ) async throws -> WidgetAppearance? {
        guard var appearance = incoming,
              appearance.backdrop?.kind == .image,
              var image = appearance.backdrop?.image,
              image.source == .userFile || image.source == .aiGenerated,
              let newBlur = image.blurRadiusPx,
              let assetStore
        else {
            return incoming
        }
        let existingImage = existing?.backdrop?.image
        let sameAsset = existingImage?.assetRef == image.assetRef
        let sameBlur = existingImage?.blurRadiusPx == newBlur
        guard !(sameAsset && sameBlur) else {
            return incoming
        }
        let reblurred = try await assetStore.reblurBackdropAsset(assetRef: image.assetRef, blurRadiusPx: newBlur)
        image.assetRef = reblurred.assetRef
        image.dominantColor = reblurred.dominantColor
        image.avgLuminance = reblurred.avgLuminance
        image.p90Luminance = reblurred.p90Luminance
        appearance.backdrop?.image = image
        return appearance
    }

    /// 在单一信任边界解码校验 widget.pickBackdropAsset 参数并异步调度选图或生图流程。
    private func dispatchPickBackdropAssetRPC(_ request: BridgeRequest, startMs: Int64) {
        let params: WidgetPickBackdropAssetParams
        do {
            params = try decodeAndValidatePickBackdrop(request.params)
        } catch let domainError as SmartDesktopError {
            sendResponse(.failure(id: request.id, error: domainError.bridgeError), methodName: request.method, startMs: startMs)
            return
        } catch {
            let invalid = SmartDesktopError.invalidParams("Invalid pickBackdropAsset params").bridgeError
            sendResponse(.failure(id: request.id, error: invalid), methodName: request.method, startMs: startMs)
            return
        }
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            await runPickBackdropAssetTask(requestId: request.id, methodName: request.method, startMs: startMs, params: params)
        }
    }

    /// 执行受控本地选图或 AI 氛围图生成、预烘焙落盘、更新目标组件并广播最新快照。
    private func runPickBackdropAssetTask(
        requestId: String,
        methodName: String,
        startMs: Int64,
        params: WidgetPickBackdropAssetParams
    ) async {
        do {
            guard let target = store.widget(id: params.widgetId) else {
                throw SmartDesktopError.widgetNotFound("Widget '\(params.widgetId)' not found")
            }
            guard let assetStore else {
                throw SmartDesktopError.internalError(AppConstants.widgetAssetStoreUnavailableMessage)
            }
            let blur = params.blurRadiusPx ?? CoreConstants.widgetBackdropDefaultBlurRadiusPx
            let ingested = try await ingestBackdropAsset(params: params, target: target, blur: blur, assetStore: assetStore)
            guard let ingested else {
                let cancelledResult = WidgetPickBackdropAssetResult(cancelled: true)
                try sendResponse(
                    BridgeResponse.success(id: requestId, payload: cancelledResult),
                    methodName: methodName,
                    startMs: startMs
                )
                return
            }
            let result = try commitPickedBackdropAsset(target: target, ingested: ingested, blur: blur)
            try sendResponse(BridgeResponse.success(id: requestId, payload: result), methodName: methodName, startMs: startMs)
            performHapticFeedback(.levelChange)
        } catch let domainError as SmartDesktopError {
            sendResponse(.failure(id: requestId, error: domainError.bridgeError), methodName: methodName, startMs: startMs)
        } catch {
            let fallback = SmartDesktopError.internalError("Failed picking widget backdrop asset")
            sendResponse(.failure(id: requestId, error: fallback.bridgeError), methodName: methodName, startMs: startMs)
        }
    }

    /// 持久化选图或生图得到的背景图外观、广播快照、触发孤儿清理并组装结果。
    private func commitPickedBackdropAsset(
        target: WidgetInstance,
        ingested: IngestedBackdropAsset,
        blur: Double
    ) throws -> WidgetPickBackdropAssetResult {
        let updatedAppearance = buildPickedAppearance(
            existing: target.appearance,
            stored: ingested.stored,
            source: ingested.source,
            blur: blur,
            prompt: ingested.prompt
        )
        let mutation = try store.updateWidgetAppearance(
            id: target.id,
            appearance: updatedAppearance,
            applyToAll: false,
            setAsDefault: false
        )
        pushStateSnapshot(mutation.snapshot)
        scheduleOrphanAssetCleanup()
        return WidgetPickBackdropAssetResult(
            cancelled: false,
            assetRef: ingested.stored.assetRef,
            dominantColor: ingested.stored.dominantColor,
            avgLuminance: ingested.stored.avgLuminance,
            p90Luminance: ingested.stored.p90Luminance,
            widget: mutation.widget,
            snapshot: mutation.snapshot
        )
    }

    /// 按模式执行原生 NSOpenPanel 选图或三通道 AI 生图并经资产库预烘焙落盘。
    private func ingestBackdropAsset(
        params: WidgetPickBackdropAssetParams,
        target: WidgetInstance,
        blur: Double,
        assetStore: any WidgetAssetStoring
    ) async throws -> IngestedBackdropAsset? {
        switch params.mode {
        case .filePicker:
            guard let stored = try await assetStore.pickLocalBackdropImage(blurRadiusPx: blur) else {
                return nil
            }
            return IngestedBackdropAsset(stored: stored, source: .userFile, prompt: nil)
        case .aiGenerate:
            guard let gateway = llmGateway else {
                throw SmartDesktopError.llmUnavailable(AppConstants.widgetAssetAIUnavailableMessage)
            }
            let theme = store.currentSnapshot().theme
            let rawPrompt = params.prompt?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let basePrompt = rawPrompt.isEmpty ? "Calm atmospheric frosted backdrop for \(target.title)" : rawPrompt
            let redacted = PrivacyRedactor().redactText(basePrompt)
            let aspectRatio = AgentToolExecutor.aspectRatio(for: target.grid)
            let request = LLMImageGenerationRequest(
                prompt: "\(redacted). \(LLMConstants.styleBackdropPromptGuardSuffix)",
                aspectRatio: aspectRatio,
                appearance: theme.appearance,
                accentColor: target.appearance?.accentOverride ?? theme.accentColor,
                timeoutSeconds: LLMConstants.wallpaperImageGenTimeoutSeconds
            )
            let generated = try await gateway.generateImage(request)
            let stored = try await assetStore.storeBackdropImage(data: generated.imageData, blurRadiusPx: blur)
            let savedPrompt = rawPrompt.isEmpty ? nil : String(redacted.prefix(CoreConstants.widgetAssetMaxPromptLength))
            return IngestedBackdropAsset(stored: stored, source: .aiGenerated, prompt: savedPrompt)
        }
    }

    /// 将新摄取的预烘焙背景图与光学元数据合并为完整的朦胧氛围图外观配置。
    private func buildPickedAppearance(
        existing: WidgetAppearance?,
        stored: StoredWidgetBackdropAsset,
        source: WidgetBackdropImageSource,
        blur: Double,
        prompt: String?
    ) -> WidgetAppearance {
        var appearance = existing ?? WidgetAppearance()
        let prevImage = appearance.backdrop?.image
        let imageConfig = WidgetBackdropImageConfig(
            source: source,
            assetRef: stored.assetRef,
            focalPoint: prevImage?.focalPoint,
            blurRadiusPx: blur,
            opacity: prevImage?.opacity ?? CoreConstants.widgetBackdropDefaultOpacity,
            scrimStrength: prevImage?.scrimStrength ?? .auto,
            scrimOpacityFloor: prevImage?.scrimOpacityFloor ?? CoreConstants.widgetBackdropMinScrimOpacityFloor,
            vignette: prevImage?.vignette ?? CoreConstants.widgetBackdropDefaultVignette,
            dominantColor: stored.dominantColor,
            avgLuminance: stored.avgLuminance,
            p90Luminance: stored.p90Luminance,
            prompt: prompt
        )
        appearance.preset = .frostedPhoto
        appearance.backdrop = WidgetBackdropConfig(kind: .image, image: imageConfig)
        return appearance
    }

    /// 解码并校验 widget.updateAppearance 入参标识与可选外观契约约束。
    private func decodeAndValidateUpdateAppearance(_ rawParams: JSONObject?) throws -> WidgetUpdateAppearanceParams {
        let params: WidgetUpdateAppearanceParams = try decodeRequiredParams(rawParams)
        try validateWidgetId(params.widgetId)
        let validated = try params.appearance.map(WidgetAppearanceValidator.validated)
        return WidgetUpdateAppearanceParams(
            widgetId: params.widgetId,
            appearance: validated,
            applyToAll: params.applyToAll,
            setAsDefault: params.setAsDefault
        )
    }

    /// 解码并校验 widget.pickBackdropAsset 入参标识、模糊半径与提示词长度约束。
    private func decodeAndValidatePickBackdrop(_ rawParams: JSONObject?) throws -> WidgetPickBackdropAssetParams {
        let params: WidgetPickBackdropAssetParams = try decodeRequiredParams(rawParams)
        try validateWidgetId(params.widgetId)
        if let blur = params.blurRadiusPx,
           !WidgetAppearanceValidator.isInRange(
               blur,
               min: CoreConstants.widgetBackdropMinBlurRadiusPx,
               max: CoreConstants.widgetBackdropMaxBlurRadiusPx
           ) {
            throw SmartDesktopError.invalidParams("blurRadiusPx must be within 0...40")
        }
        if let prompt = params.prompt, prompt.count > CoreConstants.widgetAssetMaxPromptLength {
            throw SmartDesktopError.invalidParams("prompt exceeds maximum length of 400 characters")
        }
        return params
    }
}

/// 暂存单次背景图资产摄取完成后的落盘资产、来源与留存提示词。
private struct IngestedBackdropAsset {
    let stored: StoredWidgetBackdropAsset
    let source: WidgetBackdropImageSource
    let prompt: String?
}
