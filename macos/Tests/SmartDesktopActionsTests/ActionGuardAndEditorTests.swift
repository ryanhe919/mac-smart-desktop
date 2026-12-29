// 验证 ActionPathGuard 的越界与符号链接逃逸拦截、协议与剪贴板校验以及编辑器偏好优先级。
import Foundation
import SmartDesktopActions
import SmartDesktopCore
import Testing

/// 封装安全动作路径测试使用的临时目录、合法条目、外部目标与符号链接路径。
private struct GuardSandbox {
    let root: URL
    let authorizedDir: URL
    let projectDir: URL
    let regularFile: URL
    let outsideDir: URL
    let outsideFile: URL
    let escapeDirSymlink: URL
    let escapeFileSymlink: URL
}

/// 覆盖安全动作单一信任边界守卫与默认代码编辑器优先级决策的单元测试套件。
@Suite
struct ActionGuardAndEditorTests {
    /// 验证合法目录与常规文件放行，同时拦截相对路径、符号链接逃逸、控制字符与错类型条目。
    @Test
    func validatesAuthorizedPathsAndBlocksRelativeSymlinkEscapeAndControlChars() throws {
        let sandbox = try makeGuardSandbox()
        defer { try? FileManager.default.removeItem(at: sandbox.root) }
        let guardChecker = ActionPathGuard(authorizedRoots: [sandbox.authorizedDir])
        let allCaps = WidgetCapabilities(subscriptions: [], actions: ActionType.allCases, storage: false)

        try verifyAuthorizedActionsPass(guardChecker: guardChecker, sandbox: sandbox, caps: allCaps)
        verifyUnsafePathsBlocked(guardChecker: guardChecker, sandbox: sandbox, caps: allCaps)
    }

    /// 验证浏览器 URL 守卫放行 HTTP/HTTPS 并拦截 file、javascript、控制字符与超长网址。
    @Test
    func validatesHTTPURLsAndRejectsUnsafeSchemesOrOverlongURLs() throws {
        let guardChecker = ActionPathGuard()
        let caps = WidgetCapabilities(subscriptions: [], actions: [.openInChrome], storage: false)

        let http = try guardChecker.validate(
            action: .openInChrome(url: ActionsTestConstants.validHTTPURL),
            capabilities: caps
        )
        let https = try guardChecker.validate(
            action: .openInChrome(url: ActionsTestConstants.validHTTPSURL),
            capabilities: caps
        )
        let expectedHTTPURL = try #require(URL(string: ActionsTestConstants.validHTTPURL))
        let expectedHTTPSURL = try #require(URL(string: ActionsTestConstants.validHTTPSURL))
        #expect(http == .openInChrome(url: expectedHTTPURL))
        #expect(https == .openInChrome(url: expectedHTTPSURL))

        let overlongURL = "https://example.com/" + String(
            repeating: ActionsTestConstants.urlOverflowPaddingChar,
            count: ActionsConstants.maxURLCharacterLength
        )
        let invalidURLs = [
            ActionsTestConstants.fileSchemeURL,
            ActionsTestConstants.javascriptSchemeURL,
            ActionsTestConstants.missingHostURL,
            ActionsTestConstants.newlineURL,
            overlongURL,
            "",
        ]
        for candidate in invalidURLs {
            #expect {
                _ = try guardChecker.validateHTTPURL(candidate)
            } throws: { error in
                (error as? SmartDesktopError)?.code == .actionForbidden
            }
        }
    }

    /// 验证未声明 capabilities 动作抛出 capabilityDenied，空文本与超长剪贴板文本抛出 actionForbidden。
    @Test
    func enforcesCapabilitiesAndClipboardLengthBounds() throws {
        let guardChecker = ActionPathGuard()
        let restrictedCaps = WidgetCapabilities(subscriptions: [], actions: [.copyText], storage: false)

        #expect {
            _ = try guardChecker.validate(
                action: .openInChrome(url: ActionsTestConstants.validHTTPSURL),
                capabilities: restrictedCaps
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .capabilityDenied
        }

        let copied = try guardChecker.validate(
            action: .copyText(text: ActionsTestConstants.sampleCopyText),
            capabilities: restrictedCaps
        )
        #expect(copied == .copyText(text: ActionsTestConstants.sampleCopyText))

        let overlong = String(
            repeating: ActionsTestConstants.clipboardOverflowChar,
            count: ActionsConstants.maxClipboardTextLength + 1
        )
        for badText in ["", overlong] {
            #expect {
                _ = try guardChecker.validate(action: .copyText(text: badText), capabilities: restrictedCaps)
            } throws: { error in
                (error as? SmartDesktopError)?.code == .actionForbidden
            }
        }
    }

    /// 验证 POSIX 单引号转义与 AppleScript 字符串转义正确中和特殊注入字符。
    @Test
    func escapesPosixAndAppleScriptLiteralsSafely() {
        #expect(
            ActionPathGuard.posixShellSingleQuoted(ActionsTestConstants.rawPosixPath)
                == ActionsTestConstants.expectedPosixPath
        )
        #expect(
            ActionPathGuard.appleScriptStringEscaped(ActionsTestConstants.rawAppleScriptText)
                == ActionsTestConstants.expectedAppleScriptText
        )
    }

    /// 验证 SafeActionExecutor.effectiveEditorId 遵守动作显式值优先于用户偏好且空串安全回退规则。
    @Test
    @MainActor
    func resolvesEffectiveEditorIdWithExpectedPrecedence() {
        #expect(
            SafeActionExecutor.effectiveEditorId(
                actionEditorId: ActionsTestConstants.explicitEditorId,
                preferredEditorId: ActionsTestConstants.preferredEditorId
            ) == ActionsTestConstants.explicitEditorId
        )
        #expect(
            SafeActionExecutor.effectiveEditorId(
                actionEditorId: nil,
                preferredEditorId: ActionsTestConstants.preferredEditorId
            ) == ActionsTestConstants.preferredEditorId
        )
        #expect(
            SafeActionExecutor.effectiveEditorId(
                actionEditorId: "",
                preferredEditorId: ActionsTestConstants.preferredEditorId
            ) == ActionsTestConstants.preferredEditorId
        )
        #expect(SafeActionExecutor.effectiveEditorId(actionEditorId: "", preferredEditorId: "") == nil)
        #expect(SafeActionExecutor.effectiveEditorId(actionEditorId: nil, preferredEditorId: nil) == nil)
    }

    /// 核验授权根目录内的合法目录与文件全部转换为对应已校验动作模型。
    private func verifyAuthorizedActionsPass(
        guardChecker: ActionPathGuard,
        sandbox: GuardSandbox,
        caps: WidgetCapabilities
    ) throws {
        let canonicalProject = sandbox.projectDir.standardizedFileURL.resolvingSymlinksInPath()
        let canonicalFile = sandbox.regularFile.standardizedFileURL.resolvingSymlinksInPath()

        let editor = try guardChecker.validate(
            action: .openProjectEditor(
                projectPath: sandbox.projectDir.path,
                editorId: ActionsTestConstants.explicitEditorId
            ),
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

        #expect(editor == .openProjectEditor(directoryURL: canonicalProject, editorId: ActionsTestConstants.explicitEditorId))
        #expect(iterm == .openInITerm2(directoryURL: canonicalProject))
        #expect(revealDir == .revealInFinder(targetURL: canonicalProject, isDirectory: true))
        #expect(revealFile == .revealInFinder(targetURL: canonicalFile, isDirectory: false))
        #expect(quickLook == .quickLookFile(fileURL: canonicalFile))
    }

    /// 核验相对路径、符号链接逃逸、控制字符、越界路径、缺失路径与类型错配均被精准拦截。
    private func verifyUnsafePathsBlocked(
        guardChecker: ActionPathGuard,
        sandbox: GuardSandbox,
        caps: WidgetCapabilities
    ) {
        let traversal = "\(sandbox.authorizedDir.path)/../\(ActionsTestConstants.outsideDirName)"
        let forbiddenPaths = [
            ActionsTestConstants.relativePath,
            ActionsTestConstants.dotDotRelativePath,
            ActionsTestConstants.nullBytePath,
            ActionsTestConstants.newlinePath,
            ActionsTestConstants.carriageReturnPath,
            sandbox.outsideDir.path,
            sandbox.outsideFile.path,
            traversal,
            sandbox.escapeDirSymlink.path,
            sandbox.escapeFileSymlink.path,
        ]
        for path in forbiddenPaths {
            #expect {
                _ = try guardChecker.validatePath(path, expectedKind: .fileOrDirectory)
            } throws: { error in
                (error as? SmartDesktopError)?.code == .actionForbidden
            }
        }

        #expect {
            _ = try guardChecker.validate(
                action: .openInITerm2(directoryPath: sandbox.escapeDirSymlink.path),
                capabilities: caps
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionForbidden
        }
        #expect {
            _ = try guardChecker.validate(
                action: .quickLookFile(filePath: sandbox.escapeFileSymlink.path),
                capabilities: caps
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionForbidden
        }
        #expect {
            _ = try guardChecker.validate(
                action: .openInITerm2(directoryPath: sandbox.regularFile.path),
                capabilities: caps
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionForbidden
        }
        #expect {
            _ = try guardChecker.validate(
                action: .quickLookFile(filePath: sandbox.projectDir.path),
                capabilities: caps
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionForbidden
        }
        #expect {
            _ = try guardChecker.validatePath(
                sandbox.authorizedDir.path + ActionsTestConstants.missingPathSuffix,
                expectedKind: .fileOrDirectory
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionFailed
        }
    }

    /// 创建包含授权工作区、合法条目、外部越界目录及指向外部目录与文件符号链接的临时沙箱。
    private func makeGuardSandbox() throws -> GuardSandbox {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(
            "\(ActionsTestConstants.tempSandboxPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        let authorizedDir = root.appendingPathComponent(ActionsTestConstants.authorizedDirName, isDirectory: true)
        let projectDir = authorizedDir.appendingPathComponent(ActionsTestConstants.nestedProjectName, isDirectory: true)
        let outsideDir = root.appendingPathComponent(ActionsTestConstants.outsideDirName, isDirectory: true)
        let regularFile = projectDir.appendingPathComponent(ActionsTestConstants.regularFileName)
        let outsideFile = outsideDir.appendingPathComponent(ActionsTestConstants.secretFileName)
        let escapeDirSymlink = authorizedDir.appendingPathComponent(ActionsTestConstants.symlinkDirName)
        let escapeFileSymlink = authorizedDir.appendingPathComponent(ActionsTestConstants.symlinkFileName)

        try fm.createDirectory(at: projectDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: outsideDir, withIntermediateDirectories: true)
        try ActionsTestConstants.sampleFileContent.write(to: regularFile, atomically: true, encoding: .utf8)
        try ActionsTestConstants.sampleFileContent.write(to: outsideFile, atomically: true, encoding: .utf8)
        try fm.createSymbolicLink(at: escapeDirSymlink, withDestinationURL: outsideDir)
        try fm.createSymbolicLink(at: escapeFileSymlink, withDestinationURL: outsideFile)

        return GuardSandbox(
            root: root,
            authorizedDir: authorizedDir,
            projectDir: projectDir,
            regularFile: regularFile,
            outsideDir: outsideDir,
            outsideFile: outsideFile,
            escapeDirSymlink: escapeDirSymlink,
            escapeFileSymlink: escapeFileSymlink
        )
    }
}
