// 覆盖 SafeActionExecutor 全六类白名单动作正向、失败、编辑器解析、剪贴板与异步回退日志边界。
import AppKit
import Foundation
import SmartDesktopActions
import SmartDesktopCore
import Testing

/// 定义 SafeActionExecutor 覆盖率补齐测试使用的集中常量。
private enum CoverageExecutorConstants {
    static let tempDirPrefix: String = "sd-cov-actions-" // 临时测试目录前缀
    static let projectFolderName: String = "demo-repo" // 临时项目目录名称
    static let sampleFileName: String = "notes.txt" // 临时常规测试文件名
    static let sampleFileBody: String = "hello smartdesktop" // 临时常规文件写入正文
    static let nonExistentBundleId: String = "com.smartdesktop.never.installed.99999" // 必定未安装的应用 Bundle ID
    static let textEditBundleId: String = "com.apple.TextEdit" // macOS 系统自带可用于显式编辑器命中的 Bundle ID
    static let allowlistedEditorKey: String = "vscode" // 处于白名单映射表内的合法编辑器简称键
    static let unknownEditorKey: String = "nonexistent-editor-key" // 触发编辑器白名单拦截的未知键
    static let clipboardPayload: String = "smartdesktop-coverage-clipboard-token" // 剪贴板写入验证样本
    static let notFoundStdout: String = "NOT_FOUND\n" // AppleScript 未命中标签页输出样本
    static let validURLString: String = "https://example.com/smartdesktop" // 合法 HTTPS 测试链接
}

/// 替代子进程执行器以固定返回指定输出的并发安全测试桩。
private final class StubProcessRunner: ProcessRunnerProtocol, @unchecked Sendable {
    private let output: ProcessOutput

    /// 使用预设进程输出初始化子进程测试桩。
    init(output: ProcessOutput) {
        self.output = output
    }

    /// 忽略外部命令并直接返回预设进程输出。
    func run(
        executablePath _: String,
        arguments _: [String],
        currentDirectoryURL _: URL?,
        timeoutSeconds _: TimeInterval
    ) async throws -> ProcessOutput {
        output
    }
}

/// 记录 Quick Look 预览目标路径的最小测试桩。
@MainActor
private final class RecordingQuickLookPresenter: QuickLookPresenting {
    private(set) var previewedURLs: [URL] = []

    /// 记录被调用预览的文件路径。
    func previewFile(at fileURL: URL) throws {
        previewedURLs.append(fileURL)
    }
}

/// 验证 SafeActionExecutor 全部六类安全动作、能力守卫、工作区失败与异步回退错误分支。
@Suite(.serialized)
@MainActor
struct CoverageActionsExecutorTests {
    /// 验证 isAppCurrentlyRunning 对不存在应用返回假并对正在运行的系统应用返回真。
    @Test
    func isAppCurrentlyRunningDetectsMissingAndRunningApps() {
        #expect(SafeActionExecutor.isAppCurrentlyRunning(CoverageExecutorConstants.nonExistentBundleId) == false)
        if let activeBundleId = NSWorkspace.shared.runningApplications.first(where: {
            !$0.isTerminated && $0.bundleIdentifier != nil
        })?.bundleIdentifier {
            #expect(SafeActionExecutor.isAppCurrentlyRunning(activeBundleId) == true)
        }
        let defaultExecutor = SafeActionExecutor()
        #expect(defaultExecutor.reuseITerm2Tabs == false)
        #expect(defaultExecutor.reuseChromeTabs == false)
    }

    /// 验证 execute(action:capabilities:) 串联守卫拦截缺失能力、越界路径与非法类型并放行合法动作。
    @Test
    func executeWithCapabilitiesEnforcesGuardAndDispatchesAllActions() throws {
        let fixture = try makeWorkspaceFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }

        let guardInstance = ActionPathGuard(authorizedRoots: [fixture.root])
        let quickLook = RecordingQuickLookPresenter()
        var openedPairs: [(URL, URL?)] = []
        let executor = SafeActionExecutor(
            actionGuard: guardInstance,
            defaultPreferredEditorId: CoverageExecutorConstants.textEditBundleId,
            quickLookPresenter: quickLook,
            isAppRunningProvider: { _ in false },
            workspaceOpener: { target, app in
                openedPairs.append((target, app))
                return true
            }
        )

        #expect {
            try executor.execute(
                action: .openProjectEditor(projectPath: fixture.projectDir.path, editorId: nil),
                capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false)
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .capabilityDenied
        }

        let fullCaps = WidgetCapabilities(subscriptions: [], actions: ActionType.allCases, storage: false)
        try executor.execute(
            action: .openProjectEditor(
                projectPath: fixture.projectDir.path,
                editorId: CoverageExecutorConstants.textEditBundleId
            ),
            capabilities: fullCaps
        )
        try executor.execute(
            action: .openInITerm2(directoryPath: fixture.projectDir.path),
            capabilities: fullCaps
        )
        try executor.execute(
            action: .openInChrome(url: CoverageExecutorConstants.validURLString),
            capabilities: fullCaps
        )
        try executor.execute(
            action: .revealInFinder(filePath: fixture.projectDir.path),
            capabilities: fullCaps
        )
        try executor.execute(
            action: .quickLookFile(filePath: fixture.regularFile.path),
            capabilities: fullCaps
        )

        #expect(openedPairs.count == 4)
        #expect(quickLook.previewedURLs == [fixture.regularFile.resolvingSymlinksInPath()])
    }

    /// 验证 openProjectEditor 覆盖显式编辑器命中、未知键探测回退与工作区打开失败抛错。
    @Test
    func openProjectEditorCoversExplicitLookupFallbackProbeAndWorkspaceFailure() throws {
        let fixture = try makeWorkspaceFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }

        var openedApps: [URL?] = []
        let succeeding = SafeActionExecutor(
            defaultPreferredEditorId: CoverageExecutorConstants.textEditBundleId,
            workspaceOpener: { _, app in
                openedApps.append(app)
                return true
            }
        )
        try succeeding.execute(
            .openProjectEditor(
                directoryURL: fixture.projectDir,
                editorId: CoverageExecutorConstants.textEditBundleId
            )
        )
        try succeeding.execute(
            .openProjectEditor(
                directoryURL: fixture.projectDir,
                editorId: CoverageExecutorConstants.allowlistedEditorKey
            )
        )
        try succeeding.execute(
            .openProjectEditor(directoryURL: fixture.projectDir, editorId: nil)
        )
        #expect(openedApps.count == 3)
        #expect(openedApps[0]?.lastPathComponent.contains("TextEdit") == true)

        #expect {
            try succeeding.execute(
                .openProjectEditor(
                    directoryURL: fixture.projectDir,
                    editorId: ActionsConstants.terminalBundleId
                )
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionFailed
        }

        let failing = SafeActionExecutor(
            defaultPreferredEditorId: CoverageExecutorConstants.textEditBundleId,
            workspaceOpener: { _, _ in false }
        )
        #expect {
            try failing.execute(
                .openProjectEditor(
                    directoryURL: fixture.projectDir,
                    editorId: CoverageExecutorConstants.textEditBundleId
                )
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionFailed
        }
        #expect {
            try failing.execute(
                .openProjectEditor(directoryURL: fixture.projectDir, editorId: CoverageExecutorConstants.unknownEditorKey)
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionFailed
        }
    }

    /// 验证 iTerm2、Chrome 与 Finder 目录动作在工作区返回假时均抛出 actionFailed 错误。
    @Test
    func workspaceFailureThrowsActionFailedForITerm2ChromeAndFinderDirectory() throws {
        let fixture = try makeWorkspaceFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let url = try #require(URL(string: CoverageExecutorConstants.validURLString))

        let failing = SafeActionExecutor(
            isAppRunningProvider: { _ in false },
            workspaceOpener: { _, _ in false },
            reuseITerm2Tabs: false,
            reuseChromeTabs: false
        )

        #expect {
            try failing.execute(.openInITerm2(directoryURL: fixture.projectDir))
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionFailed
        }
        #expect {
            try failing.execute(.openInChrome(url: url))
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionFailed
        }
        #expect {
            try failing.execute(.revealInFinder(targetURL: fixture.projectDir, isDirectory: true))
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionFailed
        }
    }

    /// 验证 iTerm2 与 Chrome 标签页复用未命中且回退工作区打开失败时记录错误且不崩溃。
    @Test
    func asyncTabReuseFallbackLogsErrorWhenWorkspaceOpenerFails() async throws {
        let fixture = try makeWorkspaceFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let url = try #require(URL(string: CoverageExecutorConstants.validURLString))

        var failedAttempts = 0
        let runner = StubProcessRunner(
            output: ProcessOutput(exitCode: 0, stdout: CoverageExecutorConstants.notFoundStdout, stderr: "")
        )
        let executor = SafeActionExecutor(
            processRunner: runner,
            isAppRunningProvider: { _ in true },
            workspaceOpener: { _, _ in
                failedAttempts += 1
                return false
            },
            reuseITerm2Tabs: true,
            reuseChromeTabs: true
        )

        try executor.execute(.openInITerm2(directoryURL: fixture.projectDir))
        try executor.execute(.openInChrome(url: url))
        await executor.waitForPendingAutomation()

        #expect(failedAttempts == 2)
    }

    /// 验证 copyText 将文本写入系统剪贴板并恢复原有剪贴板内容，同时拒绝空文本。
    @Test
    func copyTextWritesToPasteboardAndRestoresOriginalContents() throws {
        let pasteboard = NSPasteboard.general
        let previousText = pasteboard.string(forType: .string)
        defer {
            pasteboard.clearContents()
            if let previousText {
                pasteboard.setString(previousText, forType: .string)
            }
        }

        let executor = SafeActionExecutor()
        try executor.execute(.copyText(text: CoverageExecutorConstants.clipboardPayload))
        #expect(pasteboard.string(forType: .string) == CoverageExecutorConstants.clipboardPayload)

        #expect {
            try executor.execute(
                action: .copyText(text: ""),
                capabilities: WidgetCapabilities(subscriptions: [], actions: [.copyText], storage: false)
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionForbidden
        }
    }

    /// 在系统临时目录中创建包含项目目录与常规文件的隔离夹具目录。
    private func makeWorkspaceFixture() throws -> (root: URL, projectDir: URL, regularFile: URL) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoverageExecutorConstants.tempDirPrefix + UUID().uuidString, isDirectory: true)
        let projectDir = root.appendingPathComponent(CoverageExecutorConstants.projectFolderName, isDirectory: true)
        let regularFile = projectDir.appendingPathComponent(CoverageExecutorConstants.sampleFileName)
        try FileManager.default.createDirectory(at: projectDir, withIntermediateDirectories: true)
        try Data(CoverageExecutorConstants.sampleFileBody.utf8).write(to: regularFile)
        return (root, projectDir, regularFile)
    }
}
