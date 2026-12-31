// 验证组件外观模型边界校验、WidgetRepository appearance_json 读写及 DesktopStateService 换肤与资产引用汇总。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 Stage 3 组件外观校验器、SQLite 仓储与状态服务换肤闭环的核心测试套件。
@Suite
struct WidgetAppearanceCoreTests {
    /// 验证全部 7 套视觉预设、完整模糊背景图与极光网格配置均通过边界校验及 Codable 往返。
    @Test
    func validatorAcceptsAllSevenPresetsAndValidBackdropConfigs() throws {
        #expect(WidgetStylePreset.allCases.count == CoreTestConstants.expectedWidgetStylePresetCount)
        for preset in WidgetStylePreset.allCases {
            let validated = try WidgetAppearanceValidator.validated(WidgetAppearance(preset: preset))
            #expect(validated.preset == preset)
        }
        let fullFrosted = makeFrostedPhotoAppearance(assetRef: CoreTestConstants.appearanceActiveAssetRef)
        let validatedFrosted = try WidgetAppearanceValidator.validated(fullFrosted)
        let encoded = try JSONEncoder().encode(validatedFrosted)
        let decoded = try JSONDecoder().decode(WidgetAppearance.self, from: encoded)
        #expect(decoded == validatedFrosted)
        #expect(decoded.referencedBackdropAssetRef == CoreTestConstants.appearanceActiveAssetRef)

        let aurora = WidgetAppearance(
            preset: .auroraMesh,
            backdrop: WidgetBackdropConfig(
                kind: .mesh,
                mesh: WidgetBackdropMeshConfig(
                    colors: CoreTestConstants.appearanceMeshColorsValid,
                    angleDeg: 135,
                    intensity: 0.7
                )
            )
        )
        #expect(try WidgetAppearanceValidator.validated(aurora) == aurora)
    }

    /// 验证背景图越界护盾下限、模糊半径与不透明度在校验器与 JSON 解码边界均被拒绝。
    @Test
    func validatorRejectsInvalidBackdropImageBounds() {
        let invalidMutations: [(inout WidgetBackdropImageConfig) -> Void] = [
            { $0.scrimOpacityFloor = CoreTestConstants.appearanceScrimFloorTooLow },
            { $0.scrimOpacityFloor = CoreTestConstants.appearanceScrimFloorOverMax },
            { $0.blurRadiusPx = CoreTestConstants.appearanceBlurOverMaxPx },
            { $0.blurRadiusPx = CoreTestConstants.appearanceBlurNegativePx },
            { $0.opacity = CoreTestConstants.appearanceOpacityTooLow },
            { $0.opacity = CoreTestConstants.appearanceOpacityOverMax },
            { $0.focalPoint = WidgetBackdropFocalPoint(x: CoreTestConstants.appearanceFocalInvalidCoord, y: 50) },
            { $0.dominantColor = CoreTestConstants.appearanceInvalidHex },
            { $0.assetRef = "" },
        ]
        for mutate in invalidMutations {
            var candidate = makeFrostedPhotoAppearance(assetRef: CoreTestConstants.appearanceActiveAssetRef)
            if var image = candidate.backdrop?.image {
                mutate(&image)
                candidate.backdrop?.image = image
            }
            expectInvalidParams { _ = try WidgetAppearanceValidator.validated(candidate) }
        }
        let badJSON = #"{"preset":"frosted_photo","backdrop":{"kind":"image","image":{"source":"user_file","assetRef":"abc12345_b22.webp","scrimOpacityFloor":0.15}}}"#
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(WidgetAppearance.self, from: Data(badJSON.utf8))
        }
    }

    /// 验证极光网格越界色团数量、非法强调色与越界表面不透明度乘子均被校验器拒绝。
    @Test
    func validatorRejectsInvalidMeshAccentAndSurfaceOpacity() {
        let invalidAppearances: [WidgetAppearance] = [
            WidgetAppearance(
                preset: .auroraMesh,
                backdrop: WidgetBackdropConfig(
                    kind: .mesh,
                    mesh: WidgetBackdropMeshConfig(colors: CoreTestConstants.appearanceMeshColorsTooFew)
                )
            ),
            WidgetAppearance(
                preset: .auroraMesh,
                backdrop: WidgetBackdropConfig(
                    kind: .mesh,
                    mesh: WidgetBackdropMeshConfig(colors: CoreTestConstants.appearanceMeshColorsTooMany)
                )
            ),
            WidgetAppearance(preset: .tintedFrost, accentOverride: CoreTestConstants.appearanceInvalidHex),
            WidgetAppearance(surfaceOpacity: CoreTestConstants.appearanceSurfaceOpacityTooLow),
            WidgetAppearance(surfaceOpacity: CoreTestConstants.appearanceSurfaceOpacityOverMax),
            WidgetAppearance(backdrop: WidgetBackdropConfig(kind: .solid, solidColor: CoreTestConstants.appearanceInvalidHex)),
        ]
        for appearance in invalidAppearances {
            expectInvalidParams { _ = try WidgetAppearanceValidator.validated(appearance) }
        }
    }

    /// 验证 WidgetRepository 完整读写 SQLite widgets.appearance_json 并在重置为 nil 时清空列值。
    @Test
    func widgetRepositoryPersistsAndClearsAppearanceJSON() throws {
        let database = try SQLiteDatabase.inMemory()
        let repo = WidgetRepository(database: database)
        var widget = makeSampleWidget(appearance: nil)
        try repo.upsert(widget)
        #expect(try repo.fetch(id: widget.id)?.appearance == nil)

        let styled = makeFrostedPhotoAppearance(assetRef: CoreTestConstants.appearanceActiveAssetRef)
        widget.appearance = styled
        widget.version += 1
        try repo.upsert(widget)
        #expect(try repo.fetch(id: widget.id)?.appearance == styled)

        widget.appearance = nil
        widget.version += 1
        try repo.upsert(widget)
        #expect(try repo.fetch(id: widget.id)?.appearance == nil)
    }

    /// 验证 DesktopStateService 单卡换肤、全桌批量换肤、设为新建默认与未知组件拦截。
    @Test
    @MainActor
    func stateServiceUpdatesSingleAllAndDefaultAppearance() throws {
        let (service, database, utc) = try makeStateServiceFixture()
        let widgets = service.currentSnapshot().widgets
        #expect(widgets.count >= 2)
        let firstId = widgets[0].id
        let secondId = widgets[1].id

        let singleStyle = makeFrostedPhotoAppearance(assetRef: CoreTestConstants.appearanceActiveAssetRef)
        let singleRes = try service.updateWidgetAppearance(
            id: firstId,
            appearance: singleStyle,
            applyToAll: false,
            setAsDefault: false
        )
        #expect(singleRes.widget.appearance == singleStyle)
        #expect(service.widget(id: secondId)?.appearance == nil)
        #expect(service.currentPreferences().defaultWidgetAppearance == nil)

        let batchStyle = makeFrostedPhotoAppearance(assetRef: CoreTestConstants.appearanceDefaultAssetRef)
        let batchRes = try service.updateWidgetAppearance(
            id: firstId,
            appearance: batchStyle,
            applyToAll: true,
            setAsDefault: true
        )
        #expect(batchRes.snapshot.widgets.allSatisfy { $0.appearance == batchStyle })
        #expect(service.currentPreferences().defaultWidgetAppearance == batchStyle)

        let reloaded = try DesktopStateService(database: database, timeZoneProvider: { utc })
        #expect(reloaded.widget(id: firstId)?.appearance == batchStyle)
        #expect(reloaded.currentPreferences().defaultWidgetAppearance == batchStyle)

        expectWidgetNotFound {
            _ = try service.updateWidgetAppearance(
                id: CoreTestConstants.appearanceMissingWidgetId,
                appearance: batchStyle,
                applyToAll: false,
                setAsDefault: false
            )
        }
    }

    /// 验证 DesktopStateService.referencedWidgetAssetRefs 汇总活跃、归档与默认外观全部资产引用。
    @Test
    @MainActor
    func stateServiceCollectsReferencedAssetRefsAcrossActiveArchivedAndDefault() throws {
        let (service, _, _) = try makeStateServiceFixture()
        let widgets = service.currentSnapshot().widgets
        let firstId = widgets[0].id
        let secondId = widgets[1].id

        let archivedStyle = makeFrostedPhotoAppearance(assetRef: CoreTestConstants.appearanceArchivedAssetRef)
        _ = try service.updateWidgetAppearance(id: secondId, appearance: archivedStyle, applyToAll: false, setAsDefault: false)
        _ = try service.archiveWidget(widgetId: secondId)

        let defaultStyle = makeFrostedPhotoAppearance(assetRef: CoreTestConstants.appearanceDefaultAssetRef)
        _ = try service.updateWidgetAppearance(id: firstId, appearance: defaultStyle, applyToAll: false, setAsDefault: true)

        let activeStyle = makeFrostedPhotoAppearance(assetRef: CoreTestConstants.appearanceActiveAssetRef)
        _ = try service.updateWidgetAppearance(id: firstId, appearance: activeStyle, applyToAll: false, setAsDefault: false)

        let refs = service.referencedWidgetAssetRefs()
        #expect(refs.contains(CoreTestConstants.appearanceActiveAssetRef))
        #expect(refs.contains(CoreTestConstants.appearanceArchivedAssetRef))
        #expect(refs.contains(CoreTestConstants.appearanceDefaultAssetRef))
    }

    /// 构造带内存 SQLite 数据库与固定 UTC 时区的 DesktopStateService 测试夹具。
    @MainActor
    private func makeStateServiceFixture() throws -> (DesktopStateService, SQLiteDatabase, TimeZone) {
        let database = try SQLiteDatabase.inMemory()
        guard let utc = TimeZone(identifier: CoreTestConstants.appearanceUTCTimeZoneId) else {
            throw SmartDesktopError.internalError("Missing UTC timezone")
        }
        let service = try DesktopStateService(database: database, timeZoneProvider: { utc })
        return (service, database, utc)
    }

    /// 构造包含完整光学元数据与装饰开关的合法朦胧氛围图外观样本。
    private func makeFrostedPhotoAppearance(assetRef: String) -> WidgetAppearance {
        WidgetAppearance(
            preset: .frostedPhoto,
            backdrop: WidgetBackdropConfig(
                kind: .image,
                image: WidgetBackdropImageConfig(
                    source: .aiGenerated,
                    assetRef: assetRef,
                    focalPoint: WidgetBackdropFocalPoint(
                        x: CoreTestConstants.appearanceFocalValidX,
                        y: CoreTestConstants.appearanceFocalValidY
                    ),
                    blurRadiusPx: CoreTestConstants.appearanceValidBlurPx,
                    opacity: CoreTestConstants.appearanceValidOpacity,
                    scrimStrength: .auto,
                    scrimOpacityFloor: CoreTestConstants.appearanceValidScrimFloor,
                    vignette: CoreTestConstants.appearanceValidVignette,
                    dominantColor: CoreTestConstants.appearanceDominantHex,
                    avgLuminance: CoreTestConstants.appearanceValidAvgLuminance,
                    p90Luminance: CoreTestConstants.appearanceValidP90Luminance,
                    prompt: CoreTestConstants.appearancePromptValid
                )
            ),
            inkMode: .auto,
            accentOverride: CoreTestConstants.appearanceAccentHex,
            surfaceOpacity: CoreTestConstants.appearanceValidSurfaceOpacity,
            borderStyle: .specular,
            cornerStyle: .default,
            density: .comfortable,
            decorations: WidgetDecorationsConfig(
                showEyebrow: true,
                topAccentBar: false,
                grainOverlay: true,
                cursorSpecular: true
            )
        )
    }

    /// 构造用于仓储读写往返测试的最小声明式小组件实例。
    private func makeSampleWidget(appearance: WidgetAppearance?) -> WidgetInstance {
        WidgetInstance(
            id: CoreTestConstants.appearanceRepoWidgetId,
            title: CoreTestConstants.appearanceRepoWidgetTitle,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 0, y: 0, w: 4, h: 2),
            priorityScore: 0.8,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: true),
            state: [:],
            appearance: appearance,
            version: 1,
            createdAt: CoreTestConstants.appearanceFixedTimestampMs,
            updatedAt: CoreTestConstants.appearanceFixedTimestampMs,
            lastInteractedAt: CoreTestConstants.appearanceFixedTimestampMs,
            payload: .schema(.quickNote(QuickNoteConfig(placeholder: "note", monospace: false, copyable: true)))
        )
    }

    /// 断言被测闭包抛出 invalidParams 领域错误。
    private func expectInvalidParams(_ body: () throws -> Void) {
        do {
            try body()
            Issue.record("Expected SmartDesktopError.invalidParams")
        } catch let error as SmartDesktopError {
            #expect(error.code == .invalidParams)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    /// 断言被测闭包抛出 widgetNotFound 领域错误。
    private func expectWidgetNotFound(_ body: () throws -> Void) {
        do {
            try body()
            Issue.record("Expected SmartDesktopError.widgetNotFound")
        } catch let error as SmartDesktopError {
            #expect(error.code == .widgetNotFound)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}
