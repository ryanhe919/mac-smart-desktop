// 验证 SEC-H2 与 SEC-M4 的应用包非目录判定、编辑器白名单、Finder 显式定向与默认关闭路径守卫。
import AppKit
import Foundation
import SmartDesktopActions
import SmartDesktopCore
import Testing

/// 覆盖阶段一动作安全边界加固规则的单元与集成回归测试套件。
@Suite(.serialized)
@MainActor
struct Phase1ActionsSecurityTests {
    /// 验证 .app 与 .scptd 应用包在路径守卫中被视为非目录，禁止作为目录传给编辑器或终端打开。
    @Test
    func treatsAppAndScptdPackageBundlesAsNonDirectories() throws {
        let fixture = try makeBundleFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }

        let guardChecker = ActionPathGuard(authorizedRoots: [fixture.root])
        for bundleURL in [fixture.appBundle, fixture.scriptBundle] {
            #expect {
                _ = try guardChecker.validatePath(bundleURL.path, expectedKind: .directory)
            } throws: { error in
                (error as? SmartDesktopError)?.code == .actionForbidden
            }
            let anyResult = try guardChecker.validatePath(bundleURL.path, expectedKind: .fileOrDirectory)
            #expect(anyResult.isDirectory == false)
            let fileResult = try guardChecker.validatePath(bundleURL.path, expectedKind: .regularFile)
            #expect(fileResult.isDirectory == false)
        }

        let dirResult = try guardChecker.validatePath(fixture.regularDir.path, expectedKind: .directory)
        #expect(dirResult.isDirectory == true)
    }

    /// 验证 validateEditorId 仅放行预设编辑器键、白名单包标识与显式附加集合并拦截终端与脚本编辑器。
    @Test
    func validateEditorIdRejectsTerminalAndArbitraryBundlesWhileAllowingWhitelist() throws {
        let guardChecker = ActionPathGuard()
        #expect(try guardChecker.validateEditorId("vscode") == ActionsConstants.defaultEditorBundleId)
        #expect(try guardChecker.validateEditorId("cursor") == ActionsConstants.editorBundleIdsByKey["cursor"])
        #expect(try guardChecker.validateEditorId(ActionsConstants.defaultEditorBundleId) == ActionsConstants.defaultEditorBundleId)
        #expect(
            try guardChecker.validateEditorId(
                ActionsTestConstants.secCustomAllowedEditorId,
                additionalAllowedIds: [ActionsTestConstants.secCustomAllowedEditorId]
            ) == ActionsTestConstants.secCustomAllowedEditorId
        )

        let rejectedIds = [
            ActionsConstants.terminalBundleId,
            ActionsTestConstants.secScriptEditorBundleId,
            ActionsTestConstants.secControlCharEditorId,
            "",
        ]
        for badId in rejectedIds {
            #expect {
                _ = try guardChecker.validateEditorId(badId)
            } throws: { error in
                (error as? SmartDesktopError)?.code == .actionFailed
            }
        }
    }

    /// 验证 revealInFinder 对常规目录显式定向 Finder 应用包，且默认 ActionPathGuard 严格 fail-closed。
    @Test
    func revealInFinderTargetsFinderBundleAndDefaultPathGuardFailsClosed() throws {
        let fixture = try makeBundleFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }

        let defaultGuard = ActionPathGuard()
        #expect {
            _ = try defaultGuard.validatePath(fixture.regularDir.path, expectedKind: .directory)
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionForbidden
        }
        let unrestricted = ActionPathGuard(allowUnrestrictedPaths: true)
        #expect(try unrestricted.validatePath(fixture.regularDir.path, expectedKind: .directory).isDirectory)

        var openedCalls: [(target: URL, app: URL?)] = []
        let executor = SafeActionExecutor(
            actionGuard: ActionPathGuard(authorizedRoots: [fixture.root]),
            workspaceOpener: { target, app in
                openedCalls.append((target, app))
                return true
            }
        )
        try executor.execute(
            action: .revealInFinder(filePath: fixture.regularDir.path),
            capabilities: WidgetCapabilities(subscriptions: [], actions: [.revealInFinder], storage: false)
        )
        #expect(openedCalls.count == 1)
        let expectedFinderURL = NSWorkspace.shared.urlForApplication(
            withBundleIdentifier: ActionsConstants.finderBundleId
        )
        #expect(openedCalls[0].app == expectedFinderURL)
        #expect(openedCalls[0].target == fixture.regularDir.resolvingSymlinksInPath())
    }

    /// 在系统临时目录中创建包含普通目录、.app 包与 .scptd 脚本包的测试夹具。
    private func makeBundleFixture() throws -> (
        root: URL,
        regularDir: URL,
        appBundle: URL,
        scriptBundle: URL
    ) {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(
            ActionsTestConstants.secTempDirPrefix + UUID().uuidString,
            isDirectory: true
        )
        let regularDir = root.appendingPathComponent(ActionsTestConstants.secRegularDirName, isDirectory: true)
        let appBundle = root.appendingPathComponent(ActionsTestConstants.secAppBundleName, isDirectory: true)
        let scriptBundle = root.appendingPathComponent(ActionsTestConstants.secScriptBundleName, isDirectory: true)
        try fm.createDirectory(at: regularDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: appBundle, withIntermediateDirectories: true)
        try fm.createDirectory(at: scriptBundle, withIntermediateDirectories: true)
        try Data(ActionsTestConstants.secSampleFileContent.utf8).write(
            to: regularDir.appendingPathComponent(ActionsTestConstants.secSampleFileName)
        )
        return (root, regularDir, appBundle, scriptBundle)
    }
}
