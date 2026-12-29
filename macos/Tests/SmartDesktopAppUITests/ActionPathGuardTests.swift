// 验证 ActionPathGuard 的能力白名单、URL 协议拦截、路径越界守卫与脚本转义逻辑。
import Foundation
import SmartDesktopActions
import SmartDesktopCore
import Testing

/// 覆盖安全动作单一信任边界全部放行与拦截用例的单元测试套件。
@Suite
struct ActionPathGuardTests {
    /// 验证未在能力白名单声明的动作类型直接抛出 capabilityDenied 错误。
    @Test
    func rejectsActionsMissingFromWidgetCapabilities() {
        let guardChecker = ActionPathGuard()
        let copyOnly = WidgetCapabilities(subscriptions: [], actions: [.copyText], storage: false)

        #expect {
            _ = try guardChecker.validate(
                action: .openInChrome(url: AppUITestConstants.validHTTPSURL),
                capabilities: copyOnly
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .capabilityDenied
        }
    }

    /// 验证浏览器跳转守卫放行 HTTP 与 HTTPS 并拦截 file、javascript 与控制字符网址。
    @Test
    func validatesHTTPURLsAndBlocksUnsafeSchemes() throws {
        let guardChecker = ActionPathGuard()
        let caps = WidgetCapabilities(subscriptions: [], actions: [.openInChrome], storage: false)

        let httpAction = try guardChecker.validate(
            action: .openInChrome(url: AppUITestConstants.validHTTPURL),
            capabilities: caps
        )
        let httpsAction = try guardChecker.validate(
            action: .openInChrome(url: AppUITestConstants.validHTTPSURL),
            capabilities: caps
        )
        let expectedHTTPURL = try #require(URL(string: AppUITestConstants.validHTTPURL))
        let expectedHTTPSURL = try #require(URL(string: AppUITestConstants.validHTTPSURL))
        #expect(httpAction == .openInChrome(url: expectedHTTPURL))
        #expect(httpsAction == .openInChrome(url: expectedHTTPSURL))

        let blockedURLs = [
            AppUITestConstants.forbiddenFileURL,
            AppUITestConstants.forbiddenJavascriptURL,
            AppUITestConstants.forbiddenMissingHostURL,
            AppUITestConstants.forbiddenNewlineURL,
            "",
        ]
        for candidate in blockedURLs {
            #expect {
                _ = try guardChecker.validateHTTPURL(candidate)
            } throws: { error in
                (error as? SmartDesktopError)?.code == .actionForbidden
            }
        }
    }

    /// 验证路径守卫放行授权根目录内的目录与文件并拦截越界、相对路径、空字节与错类型条目。
    @Test
    func validatesAuthorizedDirectoriesAndFilesWhileBlockingEscapes() throws {
        let sandbox = try createActionSandbox()
        defer { try? FileManager.default.removeItem(at: sandbox.root) }
        let guardChecker = ActionPathGuard(authorizedRoots: [sandbox.authorizedDir])
        let allCaps = WidgetCapabilities(subscriptions: [], actions: ActionType.allCases, storage: false)

        try verifyAllowedDirectoryAndFileActions(guardChecker: guardChecker, sandbox: sandbox, caps: allCaps)
        verifyBlockedPathActions(guardChecker: guardChecker, sandbox: sandbox, caps: allCaps)
    }

    /// 验证 POSIX 单引号包裹与 AppleScript 字符串转义彻底消除注入字符。
    @Test
    func escapesPosixSingleQuotesAndAppleScriptStringsSafely() {
        let posixEscaped = ActionPathGuard.posixShellSingleQuoted(AppUITestConstants.shellQuoteRawPath)
        #expect(posixEscaped == AppUITestConstants.shellQuoteExpected)

        let scriptEscaped = ActionPathGuard.appleScriptStringEscaped(AppUITestConstants.appleScriptRawText)
        #expect(scriptEscaped == AppUITestConstants.appleScriptExpected)
    }

    /// 核验授权根目录内的合法目录、常规文件与剪贴板文本全部转换为强类型已校验动作。
    private func verifyAllowedDirectoryAndFileActions(
        guardChecker: ActionPathGuard,
        sandbox: ActionSandboxPaths,
        caps: WidgetCapabilities
    ) throws {
        let canonicalProject = sandbox.projectDir.standardizedFileURL.resolvingSymlinksInPath()
        let canonicalFile = sandbox.regularFile.standardizedFileURL.resolvingSymlinksInPath()

        let editor = try guardChecker.validate(
            action: .openProjectEditor(projectPath: sandbox.projectDir.path, editorId: AppUITestConstants.sampleEditorId),
            capabilities: caps
        )
        let iterm = try guardChecker.validate(
            action: .openInITerm2(directoryPath: sandbox.projectDir.path),
            capabilities: caps
        )
        let revealDir = try guardChecker.validate(
            action: .revealInFinder(filePath: sandbox.projectDir.path),
            capabilities: caps
        )
        let revealFile = try guardChecker.validate(
            action: .revealInFinder(filePath: sandbox.regularFile.path),
            capabilities: caps
        )
        let quickLook = try guardChecker.validate(
            action: .quickLookFile(filePath: sandbox.regularFile.path),
            capabilities: caps
        )
        let copy = try guardChecker.validate(
            action: .copyText(text: AppUITestConstants.sampleCopyText),
            capabilities: caps
        )

        #expect(editor == .openProjectEditor(directoryURL: canonicalProject, editorId: AppUITestConstants.sampleEditorId))
        #expect(iterm == .openInITerm2(directoryURL: canonicalProject))
        #expect(revealDir == .revealInFinder(targetURL: canonicalProject, isDirectory: true))
        #expect(revealFile == .revealInFinder(targetURL: canonicalFile, isDirectory: false))
        #expect(quickLook == .quickLookFile(fileURL: canonicalFile))
        #expect(copy == .copyText(text: AppUITestConstants.sampleCopyText))
    }

    /// 核验相对路径、控制字符、授权根目录外越界、类型不匹配与超长剪贴板文本均被拒绝。
    private func verifyBlockedPathActions(
        guardChecker: ActionPathGuard,
        sandbox: ActionSandboxPaths,
        caps: WidgetCapabilities
    ) {
        let traversalEscape = "\(sandbox.authorizedDir.path)/../\(AppUITestConstants.outsideSubdirName)"
        let forbiddenPaths = [
            AppUITestConstants.forbiddenRelativePath,
            AppUITestConstants.forbiddenNullBytePath,
            AppUITestConstants.forbiddenNewlinePath,
            sandbox.outsideDir.path,
            traversalEscape,
        ]
        for path in forbiddenPaths {
            #expect {
                _ = try guardChecker.validatePath(path, expectedKind: .fileOrDirectory)
            } throws: { error in
                (error as? SmartDesktopError)?.code == .actionForbidden
            }
        }

        #expect {
            _ = try guardChecker.validate(action: .openInITerm2(directoryPath: sandbox.regularFile.path), capabilities: caps)
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionForbidden
        }
        #expect {
            _ = try guardChecker.validate(action: .quickLookFile(filePath: sandbox.projectDir.path), capabilities: caps)
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionForbidden
        }
        let overlongText = String(repeating: "x", count: ActionsConstants.maxClipboardTextLength + 1)
        #expect {
            _ = try guardChecker.validate(action: .copyText(text: overlongText), capabilities: caps)
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionForbidden
        }
    }

    /// 创建包含授权子目录、合法项目目录、常规文件与外部越界目录的临时测试文件系统。
    private func createActionSandbox() throws -> ActionSandboxPaths {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.actionTempPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        let authorizedDir = root.appendingPathComponent(AppUITestConstants.authorizedSubdirName, isDirectory: true)
        let projectDir = authorizedDir.appendingPathComponent(AppUITestConstants.nestedProjectName, isDirectory: true)
        let outsideDir = root.appendingPathComponent(AppUITestConstants.outsideSubdirName, isDirectory: true)
        let regularFile = projectDir.appendingPathComponent(AppUITestConstants.sampleFileName)
        try fm.createDirectory(at: projectDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: outsideDir, withIntermediateDirectories: true)
        try AppUITestConstants.sampleFileBody.write(to: regularFile, atomically: true, encoding: .utf8)
        return ActionSandboxPaths(
            root: root,
            authorizedDir: authorizedDir,
            projectDir: projectDir,
            outsideDir: outsideDir,
            regularFile: regularFile
        )
    }
}

/// 封装路径守卫测试使用的临时文件系统目录与文件路径集合。
private struct ActionSandboxPaths {
    let root: URL
    let authorizedDir: URL
    let projectDir: URL
    let outsideDir: URL
    let regularFile: URL
}
