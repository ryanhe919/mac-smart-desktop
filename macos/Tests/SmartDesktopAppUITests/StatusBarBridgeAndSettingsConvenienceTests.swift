// 验证 StatusBarController 图标与菜单闭环、BridgeRouter.pushCanvasCommand 契约及 SettingsViewModel 偏好与自启状态机。
import AppKit
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 捕获 BridgeRouter 推送的全部原始 JSON 字符串的轻量测试出口。
@MainActor
private final class CommandRecordingSink: BridgeMessageSink {
    private(set) var rawMessages: [String] = []

    /// 记录原生桥接路由器序列化的 JSON 文本。
    func sendBridgeJSON(_ json: String) {
        rawMessages.append(json)
    }
}

/// 替代真实 SMAppService 登录项管理接口以验证开关切换、待批准引导与幂等注销的线程安全桩。
private final class MockLaunchAtLoginService: LaunchAtLoginManaging, @unchecked Sendable {
    private let lock = NSLock()
    private var currentStatus: LaunchAtLoginStatus
    private var nextEnableStatus: LaunchAtLoginStatus
    private var nextError: Error?
    private var requestedValues: [Bool] = []
    private var openSettingsCalls: Int = 0

    /// 使用初始登录项状态、启用返回状态与可选预设异常初始化登录项管理桩。
    init(
        initialStatus: LaunchAtLoginStatus = .notRegistered,
        nextEnableStatus: LaunchAtLoginStatus = .enabled,
        nextError: Error? = nil
    ) {
        currentStatus = initialStatus
        self.nextEnableStatus = nextEnableStatus
        self.nextError = nextError
    }

    /// 返回当前模拟的系统登录项注册与审批真实状态。
    var status: LaunchAtLoginStatus {
        lock.withLock { currentStatus }
    }

    /// 更新外部预设的系统登录项状态以测试被动刷新同步。
    func setExternalStatus(_ nextStatus: LaunchAtLoginStatus) {
        lock.withLock { currentStatus = nextStatus }
    }

    /// 配置下次开启开机自启时应返回的目标状态（如 .enabled 或 .requiresApproval）。
    func setNextEnableStatus(_ nextStatus: LaunchAtLoginStatus) {
        lock.withLock { nextEnableStatus = nextStatus }
    }

    /// 配置下一次调用 setEnabled 时应抛出的错误，置空则恢复正常。
    func setNextError(_ error: Error?) {
        lock.withLock { nextError = error }
    }

    /// 记录目标开关值，在存在预设错误时抛出且保持原状态不变，否则返回更新后的状态。
    @discardableResult
    func setEnabled(_ enabled: Bool) throws -> LaunchAtLoginStatus {
        try lock.withLock {
            requestedValues.append(enabled)
            if let error = nextError {
                throw error
            }
            currentStatus = enabled ? nextEnableStatus : .notRegistered
            return currentStatus
        }
    }

    /// 记录打开 macOS 系统设置登录项页面的调用次数。
    func openSystemSettingsLoginItems() {
        lock.withLock { openSettingsCalls += 1 }
    }

    /// 返回迄今全部调用 setEnabled 的目标布尔值记录。
    func recordedRequests() -> [Bool] {
        lock.withLock { requestedValues }
    }

    /// 返回迄今调用打开系统登录项设置的累计次数。
    func recordedOpenSettingsCount() -> Int {
        lock.withLock { openSettingsCalls }
    }
}

/// 覆盖状态栏图标优先级、菜单回调、canvas.command 路由及设置视图模型新增偏好的测试套件。
@Suite(.serialized)
@MainActor
struct StatusBarBridgeAndSettingsConvenienceTests {
    /// 验证 StatusBarController 图标优先级、隐身热键文案（含关闭无括号）及菜单抽屉与编辑回调。
    @Test
    func statusBarControllerEnforcesIconPriorityStealthTitlesAndMenuCallbacks() throws {
        _ = NSApplication.shared
        let controller = StatusBarController()
        let statusItem = try extractStatusItem(from: controller)
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        #expect(controller.currentStatusSymbolName == AppConstants.statusBarSymbolActive)
        #expect(controller.visibilityMenuTitle == AppUITestConstants.expectedStealthHideOptionShiftH)

        controller.updateSensingPaused(true)
        #expect(controller.currentStatusSymbolName == AppConstants.statusBarSymbolPaused)

        controller.updateCanvasVisibility(false)
        #expect(controller.currentStatusSymbolName == AppConstants.statusBarSymbolHidden)

        controller.updateSensingPaused(false)
        #expect(controller.currentStatusSymbolName == AppConstants.statusBarSymbolHidden)

        controller.updateCanvasVisibility(true)
        #expect(controller.currentStatusSymbolName == AppConstants.statusBarSymbolActive)

        verifyStealthHotKeyMenuTitles(controller: controller)
        try verifyDrawerAndEditModeMenuCallbacks(controller: controller, statusItem: statusItem)
    }

    /// 验证 BridgeRouter.pushCanvasCommand 输出严格符合 events.schema.json 契约的事件 JSON。
    @Test
    func bridgeRouterPushCanvasCommandEmitsContractCompliantJSON() throws {
        let fixedDate = Date(timeIntervalSince1970: AppUITestConstants.clockSeconds)
        let utc = try #require(TimeZone(identifier: AppUITestConstants.utcTimeZoneIdentifier))
        let store = try DesktopStateService(
            database: SQLiteDatabase.inMemory(),
            clock: PresetFixedClock(timestampMs: SystemClock.timestampMs(from: fixedDate)),
            timeZoneProvider: { utc }
        )
        let router = BridgeRouter(store: store, nowProvider: { fixedDate })
        let sink = CommandRecordingSink()
        router.messageSink = sink

        for command in CanvasCommandName.allCases {
            router.pushCanvasCommand(command)
        }

        #expect(sink.rawMessages.count == CanvasCommandName.allCases.count)
        for (index, command) in CanvasCommandName.allCases.enumerated() {
            try assertCanvasCommandEventJSON(sink.rawMessages[index], expectedCommand: command)
        }
    }

    /// 验证 SettingsViewModel 开机自启正常切换、领域与系统错误回滚提示以及隐身与多屏偏好提交。
    @Test
    func settingsViewModelHandlesLaunchAtLoginRollbackAndConveniencePreferences() {
        let loginMock = MockLaunchAtLoginService(initialStatus: .notRegistered)
        let viewModel = makeSettingsViewModel(loginMock: loginMock)

        verifyLaunchAtLoginEnableAndErrorRollback(viewModel: viewModel, loginMock: loginMock)
        verifyStealthMirroringAndDisplayPreferenceCommits(viewModel: viewModel)
    }

    /// 验证开机自启返回 requiresApproval 时展示审批提示、支持跳转设置、获批后自动清除及 notRegistered 幂等关闭。
    @Test
    func settingsViewModelHandlesRequiresApprovalRefreshClearAndNotRegisteredIdempotency() {
        let loginMock = MockLaunchAtLoginService(
            initialStatus: .notRegistered,
            nextEnableStatus: .requiresApproval
        )
        let viewModel = makeSettingsViewModel(loginMock: loginMock)

        viewModel.setLaunchAtLogin(false)
        #expect(viewModel.isLaunchAtLoginEnabled == false)
        #expect(viewModel.isLaunchAtLoginApprovalRequired == false)
        #expect(viewModel.launchAtLoginNotice == nil)

        viewModel.setLaunchAtLogin(true)
        #expect(viewModel.isLaunchAtLoginEnabled == false)
        #expect(viewModel.isLaunchAtLoginApprovalRequired == true)
        #expect(viewModel.launchAtLoginNotice == AppConstants.launchAtLoginRequiresApprovalMessage)

        viewModel.openLoginItemsSettings()
        #expect(loginMock.recordedOpenSettingsCount() == 1)

        loginMock.setExternalStatus(.enabled)
        viewModel.refreshLaunchAtLoginStatus()
        #expect(viewModel.isLaunchAtLoginEnabled == true)
        #expect(viewModel.isLaunchAtLoginApprovalRequired == false)
        #expect(viewModel.launchAtLoginNotice == nil)
        #expect(loginMock.isEnabled == true)
    }

    /// 构造注入全授权权限桩与指定登录项服务桩的 SettingsViewModel 测试实例。
    private func makeSettingsViewModel(loginMock: MockLaunchAtLoginService) -> SettingsViewModel {
        let permissionMock = MockSystemPermissionService(
            baseStates: MockSystemPermissionService.allGrantedStates()
        )
        return SettingsViewModel(
            theme: .defaultDark,
            windowMode: .desktop,
            permissionService: permissionMock,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath,
            launchAtLoginService: loginMock
        )
    }

    /// 校验单条 canvas.command 序列化 JSON 的顶层字段白名单、时间戳与载荷往返解码结果。
    private func assertCanvasCommandEventJSON(
        _ rawJSON: String,
        expectedCommand: CanvasCommandName
    ) throws {
        let rawData = Data(rawJSON.utf8)
        let jsonObject = try JSONDecoder().decode(JSONObject.self, from: rawData)
        #expect(Set(jsonObject.keys) == AppUITestConstants.expectedCanvasCommandEventKeys)
        #expect(jsonObject[AppUITestConstants.bridgeEventKindKey] == .string(CoreConstants.bridgeEnvelopeEventKind))
        #expect(jsonObject[AppUITestConstants.bridgeEventTopicKey] == .string(BridgeEventTopic.canvasCommand.rawValue))
        #expect(
            jsonObject[AppUITestConstants.bridgeEventTimestampKey]
                == .int(AppUITestConstants.expectedClockTimestampMs)
        )
        #expect(
            jsonObject[AppUITestConstants.bridgeEventPayloadKey]
                == .object([AppUITestConstants.canvasCommandPayloadKey: .string(expectedCommand.rawValue)])
        )
        let event = try JSONDecoder().decode(BridgeEvent.self, from: rawData)
        let payload = try JSONValue.decodeObject(CanvasCommandPayload.self, from: event.payload)
        #expect(payload == CanvasCommandPayload(command: expectedCommand))
    }

    /// 核验隐身快捷键在全部档位与可见隐身双态下的菜单标题及关闭态无括号展示。
    private func verifyStealthHotKeyMenuTitles(controller: StatusBarController) {
        controller.updateCanvasVisibility(true)
        controller.updateStealthHotKeyPreset(.controlOptionH)
        #expect(controller.visibilityMenuTitle == AppUITestConstants.expectedStealthHideControlOptionH)

        controller.updateCanvasVisibility(false)
        controller.updateStealthHotKeyPreset(.commandShiftH)
        #expect(controller.visibilityMenuTitle == AppUITestConstants.expectedStealthShowCommandShiftH)

        controller.updateStealthHotKeyPreset(.disabled)
        #expect(controller.visibilityMenuTitle == AppUITestConstants.expectedStealthShowDisabled)
        #expect(!controller.visibilityMenuTitle.contains(AppUITestConstants.fullWidthOpenParenthesis))

        controller.updateCanvasVisibility(true)
        #expect(controller.visibilityMenuTitle == AppUITestConstants.expectedStealthHideDisabled)
        #expect(!controller.visibilityMenuTitle.contains(AppUITestConstants.fullWidthOpenParenthesis))
    }

    /// 核验状态栏下拉菜单挂载历史抽屉与编辑模式条目并在派发时准确触发对应回调。
    private func verifyDrawerAndEditModeMenuCallbacks(
        controller: StatusBarController,
        statusItem: NSStatusItem
    ) throws {
        var openDrawerCount = 0
        var enterEditModeCount = 0
        controller.onOpenDrawer = { openDrawerCount += 1 }
        controller.onEnterEditMode = { enterEditModeCount += 1 }

        let menu = try #require(statusItem.menu)
        let drawerIndex = try #require(menu.items.firstIndex { $0.title == AppConstants.menuTitleOpenDrawer })
        let editIndex = try #require(menu.items.firstIndex { $0.title == AppConstants.menuTitleEnterEditMode })

        menu.performActionForItem(at: drawerIndex)
        menu.performActionForItem(at: editIndex)
        #expect(openDrawerCount == 1)
        #expect(enterEditModeCount == 1)
    }

    /// 核验开机自启正常开启关闭、领域错误与系统错误失败回滚提示文案及外部状态同步刷新。
    private func verifyLaunchAtLoginEnableAndErrorRollback(
        viewModel: SettingsViewModel,
        loginMock: MockLaunchAtLoginService
    ) {
        #expect(viewModel.isLaunchAtLoginEnabled == false)
        #expect(viewModel.launchAtLoginNotice == nil)

        viewModel.setLaunchAtLogin(true)
        #expect(viewModel.isLaunchAtLoginEnabled == true)
        #expect(viewModel.launchAtLoginNotice == nil)

        loginMock.setNextError(SmartDesktopError.actionFailed(AppUITestConstants.launchAtLoginCustomFailureMsg))
        viewModel.setLaunchAtLogin(false)
        #expect(viewModel.isLaunchAtLoginEnabled == true)
        #expect(viewModel.launchAtLoginNotice == AppUITestConstants.launchAtLoginCustomFailureMsg)

        let nsError = NSError(
            domain: AppUITestConstants.launchAtLoginNSErrorDomain,
            code: AppUITestConstants.launchAtLoginNSErrorCode,
            userInfo: [NSLocalizedDescriptionKey: AppUITestConstants.launchAtLoginNSErrorDesc]
        )
        loginMock.setNextError(nsError)
        viewModel.setLaunchAtLogin(false)
        #expect(viewModel.isLaunchAtLoginEnabled == true)
        #expect(viewModel.launchAtLoginNotice == AppUITestConstants.launchAtLoginNSErrorDesc)

        loginMock.setNextError(nil)
        viewModel.setLaunchAtLogin(false)
        #expect(viewModel.isLaunchAtLoginEnabled == false)
        #expect(viewModel.launchAtLoginNotice == nil)
        #expect(loginMock.recordedRequests() == [true, false, false, false])
    }

    /// 核验隐身热键、镜像自动隐身、HUD 跟随光标、首选显示器变更提交与可用屏幕列表同步。
    private func verifyStealthMirroringAndDisplayPreferenceCommits(viewModel: SettingsViewModel) {
        var committed: [UserPreferences] = []
        viewModel.onCommitPreferences = { committed.append($0) }

        viewModel.setStealthHotKeyPreset(.commandShiftH)
        viewModel.setAutoHideOnMirroring(false)
        viewModel.setHUDFollowsMouseScreen(false)
        viewModel.setPreferredDisplayId(AppUITestConstants.externalScreenId)
        viewModel.setPreferredDisplayId(AppUITestConstants.externalScreenId)

        #expect(committed.count == AppUITestConstants.expectedPreferenceCommitCount)
        #expect(viewModel.preferences.stealthHotKeyPreset == .commandShiftH)
        #expect(viewModel.preferences.autoHideOnMirroring == false)
        #expect(viewModel.preferences.hudFollowsMouseScreen == false)
        #expect(viewModel.preferences.preferredDisplayId == AppUITestConstants.externalScreenId)
        #expect(committed.last == viewModel.preferences)

        let screen = makeExternalDisplayDescriptor()
        viewModel.updateAvailableDisplays(from: [screen])
        #expect(viewModel.availableDisplays.count == 1)
        #expect(viewModel.availableDisplays.first?.id == AppUITestConstants.externalScreenId)
        #expect(viewModel.availableDisplays.first?.name == AppUITestConstants.externalScreenName)
    }

    /// 构造用于校验多屏列表同步的外接显示器无头描述符夹具。
    private func makeExternalDisplayDescriptor() -> ScreenDescriptor {
        ScreenDescriptor(
            displayId: AppUITestConstants.externalScreenId,
            name: AppUITestConstants.externalScreenName,
            frame: ScreenRect(
                minX: 0,
                minY: 0,
                width: AppUITestConstants.externalFrameWidth,
                height: AppUITestConstants.externalFrameHeight
            ),
            visibleFrame: ScreenRect(
                minX: 0,
                minY: 0,
                width: AppUITestConstants.externalFrameWidth,
                height: AppUITestConstants.externalVisibleHeight
            )
        )
    }

    /// 通过反射从 StatusBarController 提取底层 NSStatusItem 以便核验菜单项与测试后清理。
    private func extractStatusItem(from controller: StatusBarController) throws -> NSStatusItem {
        let mirror = Mirror(reflecting: controller)
        let match = mirror.children.first { $0.label == AppUITestConstants.statusItemMirrorPropertyName }
        return try #require(match?.value as? NSStatusItem)
    }
}
