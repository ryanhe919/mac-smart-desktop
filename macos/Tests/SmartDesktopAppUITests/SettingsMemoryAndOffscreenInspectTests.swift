// 验证 SettingsViewModel 本地偏好记忆拉取/单删/清空状态同步与离屏 DOM 探针沙箱健康属性映射。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 覆盖原生设置页 AI 记忆回调状态同步与离屏 DOM 体检脚本沙箱诊断映射的测试套件。
@Suite
@MainActor
struct SettingsMemoryAndOffscreenInspectTests {
    /// 验证 SettingsViewModel 的记忆拉取、单条删除、一键清空及异常提示与状态同步闭环。
    @Test
    func settingsViewModelSyncsMemoryFetchDeleteClearAndErrorNotices() {
        let initialItems = [
            UserMemoryItem(
                key: AppUITestConstants.memoryTestKeyA,
                value: AppUITestConstants.memoryTestValueA,
                updatedAt: AppUITestConstants.memoryTestTimestampMs
            ),
            UserMemoryItem(
                key: AppUITestConstants.memoryTestKeyB,
                value: AppUITestConstants.memoryTestValueB,
                updatedAt: AppUITestConstants.memoryTestTimestampMs - 1_000
            ),
        ]
        var backingStore = initialItems
        var deletedKeys: [String] = []
        var clearCallCount = 0

        let viewModel = SettingsViewModel(
            theme: ThemeState.defaultDark,
            windowMode: .desktop,
            permissionService: MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        )
        viewModel.onFetchUserMemories = { backingStore }
        viewModel.onDeleteUserMemory = { key in
            deletedKeys.append(key)
            backingStore.removeAll { $0.key == key }
            return backingStore
        }
        viewModel.onClearUserMemories = {
            clearCallCount += 1
            backingStore = []
            return []
        }

        viewModel.refreshUserMemories()
        #expect(viewModel.userMemories == initialItems)
        #expect(viewModel.userMemoryNotice == nil)

        viewModel.deleteUserMemory(key: AppUITestConstants.memoryTestKeyA)
        #expect(deletedKeys == [AppUITestConstants.memoryTestKeyA])
        #expect(viewModel.userMemories.map(\.key) == [AppUITestConstants.memoryTestKeyB])
        #expect(viewModel.userMemoryNotice == nil)

        viewModel.clearUserMemories()
        #expect(clearCallCount == 1)
        #expect(viewModel.userMemories.isEmpty)
        #expect(viewModel.userMemoryNotice == nil)

        viewModel.onDeleteUserMemory = { _ in
            throw SmartDesktopError.internalError(AppUITestConstants.memoryTestDeleteErrorMsg)
        }
        viewModel.deleteUserMemory(key: AppUITestConstants.memoryTestKeyB)
        #expect(viewModel.userMemoryNotice?.contains(AppUITestConstants.memoryTestDeleteErrorMsg) == true)

        viewModel.onClearUserMemories = {
            throw SmartDesktopError.internalError(AppUITestConstants.memoryTestClearErrorMsg)
        }
        viewModel.clearUserMemories()
        #expect(viewModel.userMemoryNotice?.contains(AppUITestConstants.memoryTestClearErrorMsg) == true)

        viewModel.refreshUserMemories()
        #expect(viewModel.userMemoryNotice == nil)
    }

    /// 验证未注册删除回调时 SettingsViewModel 本地回退移除指定键名且不报错。
    @Test
    func settingsViewModelFallsBackToLocalRemovalWhenDeleteCallbackNil() {
        let item = UserMemoryItem(
            key: AppUITestConstants.memoryTestKeyA,
            value: AppUITestConstants.memoryTestValueA,
            updatedAt: AppUITestConstants.memoryTestTimestampMs
        )
        let viewModel = SettingsViewModel(
            theme: ThemeState.defaultDark,
            windowMode: .desktop,
            permissionService: MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        )
        viewModel.userMemories = [item]
        viewModel.deleteUserMemory(key: AppUITestConstants.memoryTestKeyA)
        #expect(viewModel.userMemories.isEmpty)
        #expect(viewModel.userMemoryNotice == nil)
    }

    /// 验证 AppConstants.offscreenDOMInspectScript 完整包含 data-sandbox-host 及三类沙箱健康诊断映射。
    @Test
    func offscreenDOMInspectScriptMapsSandboxHostHealthAttributesToThreeDiagnosticKinds() {
        let script = AppConstants.offscreenDOMInspectScript
        #expect(script.contains(AppUITestConstants.inspectScriptSandboxHostSelector))
        #expect(script.contains(AppUITestConstants.inspectScriptSandboxErrorAttr))
        #expect(script.contains(AppUITestConstants.inspectScriptSandboxBlankAttr))
        #expect(script.contains(AppUITestConstants.inspectScriptSandboxOverflowAttr))
        #expect(script.contains(AppUITestConstants.inspectScriptRuntimeErrorKind))
        #expect(script.contains(AppUITestConstants.inspectScriptBlankRenderKind))
        #expect(script.contains(AppUITestConstants.inspectScriptOverflowKind))
    }
}
