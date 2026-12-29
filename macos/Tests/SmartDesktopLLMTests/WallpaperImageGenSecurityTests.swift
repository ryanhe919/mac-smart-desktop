// 验证 CLI 壁纸生图受控根目录白名单、常规文件与体积预检及 Codex thread_id 防穿越安全边界。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 Antigravity 与 Codex CLI 生图路径白名单、软链接逃逸、目录与小文件预检及 thread_id 防穿越的测试套件。
struct WallpaperImageGenSecurityTests {
    /// 验证 AntigravityCLIProvider 拒绝受控目录外路径、路径穿越、反斜杠、目录外软链、目录路径及小于 1024B 文件。
    @Test
    func antigravityRejectsDisallowedPathsSymlinksDirectoriesAndTinyFiles() async throws {
        let sandbox = try makeSecuritySandboxDirs()
        defer { try? FileManager.default.removeItem(at: sandbox.root) }
        let outsideFile = sandbox.outsideDir.appendingPathComponent(LLMTestConstants.wallpaperAgySuccessFileName)
        try makeValidWallpaperBytes().write(to: outsideFile)
        let escapeSymlink = sandbox.allowedDir.appendingPathComponent(LLMTestConstants.wallpaperSymlinkEscapeName)
        try FileManager.default.createSymbolicLink(at: escapeSymlink, withDestinationURL: outsideFile)
        let tinyFile = sandbox.allowedDir.appendingPathComponent(LLMTestConstants.wallpaperTinyFileName)
        try makeValidWallpaperBytes(size: LLMTestConstants.wallpaperTinyFileBytes).write(to: tinyFile)

        let disallowedPaths = [
            LLMTestConstants.wallpaperDisallowedHomePicturesPath, LLMTestConstants.wallpaperDisallowedEtcPasswdPath,
            LLMTestConstants.wallpaperTraversalRelativePath, LLMTestConstants.wallpaperBackslashRelativePath,
            escapeSymlink.path, sandbox.allowedDir.path,
        ]
        for candidatePath in disallowedPaths {
            let provider = try makeAntigravityProvider(
                imagePath: candidatePath, summary: LLMTestConstants.wallpaperSummarySample,
                allowedRoots: [sandbox.allowedDir]
            )
            await assertThrowsWallpaperError(.llmUnavailable) {
                _ = try await provider.generateImage(makeSampleWallpaperImageRequest())
            }
        }
        let tinyProvider = try makeAntigravityProvider(
            imagePath: tinyFile.path, summary: LLMTestConstants.wallpaperSummarySample,
            allowedRoots: [sandbox.allowedDir]
        )
        await assertThrowsWallpaperError(.llmInvalidOutput) {
            _ = try await tinyProvider.generateImage(makeSampleWallpaperImageRequest())
        }
    }

    /// 验证 AntigravityCLIProvider 放行受控注入目录下的合法 PNG 并将纯空白 summary 规范化为 nil。
    @Test
    func antigravityAllowsInjectedRootAndNormalizesWhitespaceSummary() async throws {
        let sandbox = try makeSecuritySandboxDirs()
        defer { try? FileManager.default.removeItem(at: sandbox.root) }
        let validURL = sandbox.allowedDir.appendingPathComponent(LLMTestConstants.wallpaperAgySuccessFileName)
        let expectedBytes = makeValidWallpaperBytes()
        try expectedBytes.write(to: validURL)

        let provider = try makeAntigravityProvider(
            imagePath: validURL.path,
            summary: LLMTestConstants.wallpaperWhitespaceSummary,
            allowedRoots: [sandbox.allowedDir]
        )
        let response = try await provider.generateImage(makeSampleWallpaperImageRequest())
        #expect(response.imageData == expectedBytes)
        #expect(response.summary == nil)
    }

    /// 验证 CodexCLIProvider 拒绝 -o 声明目录外路径、正确展开含 ~ 的 codexHomePath 且空白 summary 归一为 nil。
    @Test
    func codexRejectsDisallowedOutputPathsAndExpandsTildeHome() async throws {
        let codexHome = try makeWallpaperTempDir()
        defer { try? FileManager.default.removeItem(at: codexHome) }
        let rootPNG = codexHome.appendingPathComponent(LLMTestConstants.wallpaperCodexFallbackOutFileName)
        try makeValidWallpaperBytes().write(to: rootPNG)
        let locator = makeWallpaperCLILocator(executablePaths: [LLMTestConstants.fakeCodexBinaryPath])

        for forbiddenPath in [rootPNG.path, LLMTestConstants.wallpaperDisallowedEtcHostsPath] {
            let runner = MultimodalProcessRunner { args, _ in
                try writeCodexImageOutputJSON(
                    args: args,
                    imagePath: forbiddenPath,
                    summary: LLMTestConstants.wallpaperSummarySample
                )
                return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
            }
            let provider = CodexCLIProvider(
                processRunner: runner,
                binaryLocator: locator,
                codexHomePath: codexHome.path
            )
            await assertThrowsWallpaperError(.llmUnavailable) {
                _ = try await provider.generateImage(makeSampleWallpaperImageRequest())
            }
        }

        try await assertCodexExpandsTildeHomeAndNormalizesBlankSummary(locator: locator)
    }

    /// 验证 CodexCLIProvider.extractThreadId 严格拦截非法穿越字符并拒绝指向外部目录的线程目录软链接。
    @Test
    func codexExtractThreadIdRejectsTraversalAndSymlinkedThreadDir() async throws {
        for badId in LLMTestConstants.wallpaperCodexInvalidThreadIds {
            let jsonl = makeThreadStartedJSONL(threadId: badId)
            #expect(CodexCLIProvider.extractThreadId(fromJSONL: jsonl) == nil)
        }
        let validId = LLMTestConstants.wallpaperCodexValidUUIDThreadId
        #expect(CodexCLIProvider.extractThreadId(fromJSONL: makeThreadStartedJSONL(threadId: validId)) == validId)

        let sandbox = try makeSecuritySandboxDirs()
        defer { try? FileManager.default.removeItem(at: sandbox.root) }
        let stolenPNG = sandbox.outsideDir.appendingPathComponent(LLMTestConstants.wallpaperCodexNewerFileName)
        try makeValidWallpaperBytes().write(to: stolenPNG)
        let generatedRoot = sandbox.allowedDir.appendingPathComponent(
            LLMConstants.codexGeneratedImagesDirName,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: generatedRoot, withIntermediateDirectories: true)
        let symlinkThreadDir = generatedRoot.appendingPathComponent(validId)
        try FileManager.default.createSymbolicLink(at: symlinkThreadDir, withDestinationURL: sandbox.outsideDir)

        let runner = MultimodalProcessRunner { _, _ in
            ProcessOutput(exitCode: 0, stdout: makeThreadStartedJSONL(threadId: validId), stderr: "")
        }
        let provider = CodexCLIProvider(
            processRunner: runner,
            binaryLocator: makeWallpaperCLILocator(executablePaths: [LLMTestConstants.fakeCodexBinaryPath]),
            codexHomePath: sandbox.allowedDir.path
        )
        await assertThrowsWallpaperError(.llmUnavailable) {
            _ = try await provider.generateImage(makeSampleWallpaperImageRequest())
        }
    }

    /// 验证 codexHomePath 以波浪号开头时正确展开并读取线程目录壁纸，同时纯空白 summary 归一为 nil。
    private func assertCodexExpandsTildeHomeAndNormalizesBlankSummary(locator: CLIBinaryLocator) async throws {
        let relativeSubpath = "\(LLMTestConstants.wallpaperCodexTildeCachePrefix)\(UUID().uuidString)"
        let tildeHomeURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(relativeSubpath, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tildeHomeURL) }
        let threadId = LLMTestConstants.wallpaperCodexValidUUIDThreadId
        let threadDir = tildeHomeURL
            .appendingPathComponent(LLMConstants.codexGeneratedImagesDirName, isDirectory: true)
            .appendingPathComponent(threadId, isDirectory: true)
        try FileManager.default.createDirectory(at: threadDir, withIntermediateDirectories: true)
        let expectedBytes = makeValidWallpaperBytes()
        try expectedBytes.write(to: threadDir.appendingPathComponent(LLMTestConstants.wallpaperCodexNewerFileName))

        let runner = MultimodalProcessRunner { args, _ in
            try writeCodexImageOutputJSON(
                args: args,
                imagePath: nil,
                summary: LLMTestConstants.wallpaperWhitespaceSummary
            )
            return ProcessOutput(exitCode: 0, stdout: makeThreadStartedJSONL(threadId: threadId), stderr: "")
        }
        let provider = CodexCLIProvider(
            processRunner: runner,
            binaryLocator: locator,
            codexHomePath: "\(LLMConstants.homeTildePrefix)/\(relativeSubpath)"
        )
        let response = try await provider.generateImage(makeSampleWallpaperImageRequest())
        #expect(response.imageData == expectedBytes)
        #expect(response.summary == nil)
    }

    /// 构造返回指定 imagePath 与 summary 的隔离 AntigravityCLIProvider 测试实例。
    private func makeAntigravityProvider(
        imagePath: String,
        summary: String,
        allowedRoots: [URL]
    ) throws -> AntigravityCLIProvider {
        let stdout = try makeAgyImageEnvelope(imagePath: imagePath, summary: summary)
        let runner = MultimodalProcessRunner { _, _ in
            ProcessOutput(exitCode: 0, stdout: stdout, stderr: "")
        }
        return AntigravityCLIProvider(
            processRunner: runner,
            binaryLocator: makeWallpaperCLILocator(executablePaths: [LLMTestConstants.fakeAgyBinaryPath]),
            allowedImageRoots: allowedRoots
        )
    }

    /// 创建包含受控允许子目录与目录外敏感子目录的隔离安全测试临时环境。
    private func makeSecuritySandboxDirs() throws -> (root: URL, allowedDir: URL, outsideDir: URL) {
        let root = try makeWallpaperTempDir()
        let allowedDir = root.appendingPathComponent(LLMTestConstants.wallpaperAllowedSubdirName, isDirectory: true)
        let outsideDir = root.appendingPathComponent(LLMTestConstants.wallpaperOutsideSubdirName, isDirectory: true)
        try FileManager.default.createDirectory(at: allowedDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outsideDir, withIntermediateDirectories: true)
        return (root, allowedDir, outsideDir)
    }

    /// 构造包含单条 thread.started 事件的 Codex --json 标准输出文本。
    private func makeThreadStartedJSONL(threadId: String) -> String {
        let escaped = threadId.replacingOccurrences(of: "\\", with: "\\\\")
        return #"{"type":"thread.started","thread_id":"\#(escaped)"}"#
    }
}
