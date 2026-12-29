// 验证 UserPreferences 新字段向后兼容、StealthHotKeyPreset、DisplaySelectionResolver 与 canvas.command 编解码。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖偏好兼容、隐身热键属性、多屏与接缝边界解析及画布指令模型的单元测试套件。
struct ConvenienceAndDisplayTests {
    /// 验证不含新四字段的旧版偏好 JSON 正确回退默认值且含新字段偏好无损往返编解码与持久化。
    @Test
    func userPreferencesBackwardCompatibilityAndNewFieldsRoundTrip() throws {
        let legacyData = Data(CoreTestConstants.legacyPreConveniencePrefsJSON.utf8)
        let decodedLegacy = try JSONDecoder().decode(UserPreferences.self, from: legacyData)
        #expect(decodedLegacy.stealthHotKeyPreset == .optionShiftH)
        #expect(decodedLegacy.autoHideOnMirroring == true)
        #expect(decodedLegacy.hudFollowsMouseScreen == true)
        #expect(decodedLegacy.preferredDisplayId == nil)
        #expect(decodedLegacy.enableChrome == true)
        #expect(decodedLegacy.hasCompletedOnboarding == true)

        let custom = makeCustomPreferences()
        let encoded = try JSONEncoder().encode(custom)
        let roundTripped = try JSONDecoder().decode(UserPreferences.self, from: encoded)
        #expect(roundTripped == custom)

        let database = try SQLiteDatabase.inMemory()
        let repository = PreferencesRepository(database: database)
        try repository.save(custom, updatedAt: CoreTestConstants.initialClockMs)
        #expect(try repository.load() == custom)
    }

    /// 验证 StealthHotKeyPreset 全部四档枚举的标识、展示文案、键码与修饰键属性及关闭态空值语义。
    @Test
    func stealthHotKeyPresetCoversAllFourCasesAndDisabledReturnsNil() {
        #expect(StealthHotKeyPreset.allCases.count == CoreTestConstants.expectedStealthPresetCount)
        let expected: [(StealthHotKeyPreset, String, UInt32?, UInt32?)] = [
            (
                .optionShiftH,
                CoreConstants.hotKeyDisplayOptionShiftH,
                CoreConstants.hotKeyHKeyCode,
                CoreConstants.hotKeyOptionShiftModifier
            ),
            (
                .controlOptionH,
                CoreConstants.hotKeyDisplayControlOptionH,
                CoreConstants.hotKeyHKeyCode,
                CoreConstants.hotKeyControlOptionModifier
            ),
            (
                .commandShiftH,
                CoreConstants.hotKeyDisplayCommandShiftH,
                CoreConstants.hotKeyHKeyCode,
                CoreConstants.hotKeyCommandShiftModifier
            ),
            (.disabled, CoreConstants.hotKeyDisplayDisabled, nil, nil),
        ]
        #expect(StealthHotKeyPreset.allCases == expected.map(\.0))
        for (preset, displayName, expectedKeyCode, expectedModifiers) in expected {
            #expect(preset.id == preset.rawValue)
            #expect(preset.displayName == displayName)
            #expect(preset.carbonKeyCode == expectedKeyCode)
            #expect(preset.carbonModifiers == expectedModifiers)
        }
    }

    /// 验证 DisplaySelectionResolver 解析空列表、默认主屏、首选外接屏与外接屏断开回退规则。
    @Test
    func displaySelectionResolverResolvesDesktopScreenAndFallbackRules() {
        let primary = makePrimaryScreen()
        let secondary = makeSecondaryScreen()
        let screens = [secondary, primary]

        #expect(DisplaySelectionResolver.resolveDesktopScreen(screens: [], preferredDisplayId: nil) == nil)
        #expect(DisplaySelectionResolver.resolveDesktopScreen(screens: screens, preferredDisplayId: nil) == primary)
        #expect(
            DisplaySelectionResolver.resolveDesktopScreen(
                screens: screens,
                preferredDisplayId: CoreTestConstants.customPreferredDisplayId
            ) == secondary
        )
        #expect(
            DisplaySelectionResolver.resolveDesktopScreen(
                screens: screens,
                preferredDisplayId: CoreTestConstants.disconnectedDisplayId
            ) == primary
        )
    }

    /// 验证所有显示器均未标记主屏时 DisplaySelectionResolver 兜底返回列表首项。
    @Test
    func displaySelectionResolverFallsBackToFirstScreenWhenNoPrimaryMarked() {
        let primary = makePrimaryScreen()
        let noPrimaryA = makeSecondaryScreen(isPrimary: false)
        let noPrimaryB = ScreenDescriptor(
            displayId: CoreTestConstants.primaryDisplayId,
            name: CoreTestConstants.primaryDisplayName,
            frame: primary.frame,
            visibleFrame: primary.visibleFrame,
            isPrimary: false,
            isMirrored: false
        )
        #expect(
            DisplaySelectionResolver.resolveDesktopScreen(
                screens: [noPrimaryA, noPrimaryB],
                preferredDisplayId: nil
            ) == noPrimaryA
        )
    }

    /// 验证 HUD 光标跟随命中主副屏、双屏接缝半开去歧义、最外缘闭区间兜底与零面积过滤。
    @Test
    func displaySelectionResolverResolvesHUDScreenAcrossSeamAndOuterEdge() {
        let primary = makePrimaryScreen()
        let secondary = makeSecondaryScreen()
        let screens = [makeZeroAreaScreen(), primary, secondary]

        let insidePrimary = point(CoreTestConstants.mouseInsidePrimaryX, CoreTestConstants.mouseInsidePrimaryY)
        let insideSecondary = point(CoreTestConstants.mouseInsideSecondaryX, CoreTestConstants.mouseInsideSecondaryY)
        let beforeSeam = point(CoreTestConstants.mouseJustBeforeSeamX, CoreTestConstants.mouseInsidePrimaryY)
        let onSeam = point(CoreTestConstants.mouseOnSeamX, CoreTestConstants.mouseInsidePrimaryY)
        let outerEdge = point(CoreTestConstants.mouseOuterRightEdgeX, CoreTestConstants.mouseOuterTopEdgeY)

        #expect(resolveHUD(screens, point: insidePrimary, preferred: nil, follow: true) == primary)
        #expect(resolveHUD(screens, point: insideSecondary, preferred: nil, follow: true) == secondary)
        #expect(resolveHUD(screens, point: beforeSeam, preferred: nil, follow: true) == primary)
        #expect(resolveHUD(screens, point: onSeam, preferred: nil, follow: true) == secondary)
        #expect(resolveHUD(screens, point: outerEdge, preferred: nil, follow: true) == secondary)
    }

    /// 验证 HUD 光标越界回退主屏以及关闭跟随开关时回退主屏或首选外接屏策略。
    @Test
    func displaySelectionResolverHandlesOutsideBoundsAndDisabledHUDFollow() {
        let primary = makePrimaryScreen()
        let secondary = makeSecondaryScreen()
        let screens = [makeZeroAreaScreen(), primary, secondary]

        let insidePrimary = point(CoreTestConstants.mouseInsidePrimaryX, CoreTestConstants.mouseInsidePrimaryY)
        let insideSecondary = point(CoreTestConstants.mouseInsideSecondaryX, CoreTestConstants.mouseInsideSecondaryY)
        let outsideAll = point(CoreTestConstants.mouseOutsideAllScreensX, CoreTestConstants.mouseOutsideAllScreensY)

        #expect(resolveHUD(screens, point: outsideAll, preferred: nil, follow: true) == primary)
        #expect(resolveHUD(screens, point: insideSecondary, preferred: nil, follow: false) == primary)
        #expect(
            resolveHUD(
                screens,
                point: insidePrimary,
                preferred: CoreTestConstants.customPreferredDisplayId,
                follow: false
            ) == secondary
        )
    }

    /// 验证 DisplaySelectionResolver.hasMirroredDisplay 在空列表、非镜像与任意屏幕镜像下的判定结果。
    @Test
    func displaySelectionResolverDetectsMirroredDisplayState() {
        let primary = makePrimaryScreen()
        let secondary = makeSecondaryScreen()
        let mirroredSecondary = makeSecondaryScreen(isMirrored: true)

        #expect(DisplaySelectionResolver.hasMirroredDisplay(screens: []) == false)
        #expect(DisplaySelectionResolver.hasMirroredDisplay(screens: [primary, secondary]) == false)
        #expect(DisplaySelectionResolver.hasMirroredDisplay(screens: [primary, mirroredSecondary]) == true)
        #expect(DisplaySelectionResolver.hasMirroredDisplay(screens: [mirroredSecondary]) == true)
    }

    /// 验证 BridgeEventTopic.canvasCommand 与 CanvasCommandPayload 编解码往返及非法载荷解码拒绝。
    @Test
    func canvasCommandTopicAndPayloadEncodeDecodeAndRejectInvalidValues() throws {
        #expect(BridgeEventTopic.canvasCommand.rawValue == CoreTestConstants.expectedCanvasCommandTopic)
        #expect(CanvasCommandName.allCases.count == CoreTestConstants.expectedCanvasCommandCount)
        #expect(CanvasCommandName.openDrawer.rawValue == CoreTestConstants.expectedOpenDrawerRawValue)
        #expect(CanvasCommandName.enterEditMode.rawValue == CoreTestConstants.expectedEnterEditModeRawValue)

        for command in CanvasCommandName.allCases {
            try assertCanvasCommandRoundTrip(command)
        }
        let invalidJSONs = [
            CoreTestConstants.invalidCanvasCommandJSON,
            CoreTestConstants.missingCanvasCommandJSON,
        ]
        for raw in invalidJSONs {
            #expect(throws: DecodingError.self) {
                _ = try JSONDecoder().decode(CanvasCommandPayload.self, from: Data(raw.utf8))
            }
        }
    }

    /// 构造包含全部第一批便利性新增字段的自定义用户偏好夹具。
    private func makeCustomPreferences() -> UserPreferences {
        UserPreferences(
            workspaceRoots: [CoreTestConstants.customWorkspaceRootA],
            preferredEditorId: CoreTestConstants.customPreferredEditor,
            hudHotKeyPreset: .optionShiftSpace,
            enableChrome: true,
            hasCompletedOnboarding: true,
            stealthHotKeyPreset: .disabled,
            autoHideOnMirroring: false,
            hudFollowsMouseScreen: false,
            preferredDisplayId: CoreTestConstants.customPreferredDisplayId
        )
    }

    /// 验证单个 CanvasCommandName 在 BridgeEvent 中的序列化与反向解码无损一致。
    private func assertCanvasCommandRoundTrip(_ command: CanvasCommandName) throws {
        let payload = CanvasCommandPayload(command: command)
        let event = try BridgeEvent.make(
            topic: .canvasCommand,
            payload: payload,
            ts: CoreTestConstants.sampleEventTimestampMs
        )
        let encoded = try JSONEncoder().encode(event)
        let decodedEvent = try JSONDecoder().decode(BridgeEvent.self, from: encoded)
        #expect(decodedEvent == event)
        #expect(decodedEvent.topic == CoreTestConstants.expectedCanvasCommandTopic)
        #expect(decodedEvent.payload == [CoreTestConstants.canvasCommandFieldKey: .string(command.rawValue)])
        let decodedPayload = try JSONValue.decodeObject(CanvasCommandPayload.self, from: decodedEvent.payload)
        #expect(decodedPayload == payload)
    }

    /// 封装构造无头全局屏幕坐标点以保持多屏断言紧凑可读。
    private func point(_ x: Double, _ y: Double) -> ScreenPoint {
        ScreenPoint(x: x, y: y)
    }

    /// 封装调用 DisplaySelectionResolver.resolveHUDScreen 以保持断言简洁可读。
    private func resolveHUD(
        _ screens: [ScreenDescriptor],
        point: ScreenPoint,
        preferred: UInt32?,
        follow: Bool
    ) -> ScreenDescriptor? {
        DisplaySelectionResolver.resolveHUDScreen(
            screens: screens,
            mousePoint: point,
            preferredDisplayId: preferred,
            hudFollowsMouseScreen: follow
        )
    }

    /// 构造标准主显示器描述符夹具。
    private func makePrimaryScreen(isMirrored: Bool = false) -> ScreenDescriptor {
        ScreenDescriptor(
            displayId: CoreTestConstants.primaryDisplayId,
            name: CoreTestConstants.primaryDisplayName,
            frame: ScreenRect(
                minX: 0,
                minY: 0,
                width: CoreTestConstants.displayPrimaryWidth,
                height: CoreTestConstants.displayPrimaryHeight
            ),
            visibleFrame: ScreenRect(
                minX: 0,
                minY: CoreTestConstants.displayPrimaryVisibleY,
                width: CoreTestConstants.displayPrimaryWidth,
                height: CoreTestConstants.displayPrimaryVisibleH
            ),
            isPrimary: true,
            isMirrored: isMirrored
        )
    }

    /// 构造紧邻主显示器右侧的外接副屏描述符夹具。
    private func makeSecondaryScreen(
        isPrimary: Bool = false,
        isMirrored: Bool = false
    ) -> ScreenDescriptor {
        ScreenDescriptor(
            displayId: CoreTestConstants.customPreferredDisplayId,
            name: CoreTestConstants.secondaryDisplayName,
            frame: ScreenRect(
                minX: CoreTestConstants.displaySecondaryX,
                minY: 0,
                width: CoreTestConstants.displaySecondaryWidth,
                height: CoreTestConstants.displaySecondaryHeight
            ),
            visibleFrame: ScreenRect(
                minX: CoreTestConstants.displaySecondaryX,
                minY: 0,
                width: CoreTestConstants.displaySecondaryWidth,
                height: CoreTestConstants.displaySecondaryVisibleH
            ),
            isPrimary: isPrimary,
            isMirrored: isMirrored
        )
    }

    /// 构造零宽度退化显示器以验证半开与闭区间判定均忽略无效矩形。
    private func makeZeroAreaScreen() -> ScreenDescriptor {
        ScreenDescriptor(
            displayId: CoreTestConstants.zeroAreaDisplayId,
            name: CoreTestConstants.zeroAreaDisplayName,
            frame: ScreenRect(
                minX: CoreTestConstants.mouseOnSeamX,
                minY: CoreTestConstants.mouseInsidePrimaryY,
                width: 0,
                height: 0
            ),
            visibleFrame: ScreenRect(minX: 0, minY: 0, width: 0, height: 0),
            isPrimary: false,
            isMirrored: false
        )
    }
}
