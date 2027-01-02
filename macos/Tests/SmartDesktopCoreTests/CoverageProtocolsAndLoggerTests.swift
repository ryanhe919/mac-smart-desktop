// 覆盖 LocalFileSystem、ProcessRunnerProtocol、RustPluginProtocols、VisualVerifying、WidgetAssetStoring 与 AppLogger。
import Foundation
import SmartDesktopCore
import Testing

/// 定义协议默认扩展与日志覆盖测试使用的集中常量。
private enum CoverageProtocolConstants {
    static let tempDirPrefix: String = "sd-cov-proto-" // 临时文件系统测试根目录前缀
    static let nestedDirName: String = "sub/nested" // 递归创建目录测试相对路径
    static let visibleFileName: String = "visible.txt" // 可见测试文件名
    static let hiddenFileName: String = ".hidden-file" // 隐藏测试文件名
    static let fileContent: String = "hello utf8 content" // 文件读取验证文本内容
    static let samplePluginId: String = "proto-plugin" // 插件协议默认测试标识
    static let sampleTopic: String = "plugin.proto-plugin.tick" // 插件协议测试信号主题
    static let sampleCommand: String = "ping" // 插件指令测试名称
    static let sampleStreamOutput: String = "line1\r\nline2\n\r\nline3\n" // 包含 CRLF、LF 与空行的流式输出回归测试样本
    static let expectedCRLFStreamLines: [String] = ["line1", "line2", "", "line3"] // 期望默认流式扩展切分后的精准行数组
    static let sampleCarriageReturnLine: String = "line1\nline2\r" // 验证末尾单独回车剥离的测试样本
    static let sampleAssetRef: String = "asset-proto-01" // 背景图资产协议模型测试引用
    static let sampleDominantColor: String = "#224466" // 背景图资产测试主色值
    static let sampleTimestampMs: Int64 = 1_700_000_000_000 // 测试基准毫秒时间戳
}

/// 仅实现基础四参数 run 的最小 ProcessRunnerProtocol 测试桩以验证协议扩展默认实现。
private final class MinimalProcessRunnerStub: ProcessRunnerProtocol, @unchecked Sendable {
    private let output: ProcessOutput

    /// 使用预设进程输出初始化最小子进程测试桩。
    init(output: ProcessOutput) {
        self.output = output
    }

    /// 直接返回预设输出以供协议默认重载转发验证。
    func run(
        executablePath _: String,
        arguments _: [String],
        currentDirectoryURL _: URL?,
        timeoutSeconds _: TimeInterval
    ) async throws -> ProcessOutput {
        output
    }
}

/// 仅实现基础 v1 生命周期方法的最小 RustPluginHosting 桩以验证 v2 默认扩展错误抛出。
private struct MinimalRustPluginHostStub: RustPluginHosting {
    let pluginsDirectoryURL: URL

    /// 返回不可用工具链状态占位。
    func currentToolchainStatus() async -> RustToolchainStatus { .unavailable() }
    /// 返回空插件列表占位。
    func listPlugins() async -> [RustPluginSummary] { [] }
    /// 返回空扫描结果占位。
    func scanLocalPlugins() async -> (plugins: [RustPluginSummary], toolchain: RustToolchainStatus) { ([], .unavailable()) }
    /// 抛出插件未找到错误占位。
    func registerCompiledPlugin(_ output: RustPluginCompileOutput, autoApprove _: Bool) async throws -> RustPluginSummary {
        throw SmartDesktopError.pluginNotFound(output.manifest.id)
    }

    /// 抛出插件未找到错误占位。
    func approvePlugin(id: String) async throws -> RustPluginSummary { throw SmartDesktopError.pluginNotFound(id) }
    /// 抛出插件未找到错误占位。
    func setPluginEnabled(id: String, enabled _: Bool) async throws -> RustPluginSummary { throw SmartDesktopError.pluginNotFound(id) }
    /// 空实现移除占位。
    func removePlugin(id _: String) async throws {}
    /// 空实现休眠暂停占位。
    func setPaused(_: Bool) async {}
    /// 空实现全部停止占位。
    func stopAll() async {}
}

/// 仅实现整桌校验接口的最小 VisualVerifying 桩以验证单组件参数向后兼容默认转发。
private struct MinimalVisualVerifierStub: VisualVerifying {
    /// 返回携带一条模拟 DOM 缺陷的捕获结果。
    func verify(snapshot _: StateSnapshot) async -> VisualCaptureResult {
        VisualCaptureResult(
            pngData: Data([0x89, 0x50]),
            domIssues: [DOMVisualIssue(widgetId: "w1", kind: .blankRender, detail: "blank")],
            captureLatencyMs: 12
        )
    }
}

/// 覆盖核心外部 I/O 协议默认实现、辅助数据模型与 AppLogger 全级别日志记录的测试套件。
struct CoverageProtocolsAndLoggerTests {
    /// 验证 LocalFileSystem 全部文件/目录读写、隐藏文件过滤、属性提取与缺失路径报错。
    @Test
    func localFileSystemCoversAllOperationsAndMissingPathErrors() throws {
        let fs = LocalFileSystem()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoverageProtocolConstants.tempDirPrefix + UUID().uuidString, isDirectory: true)
        let nested = root.appendingPathComponent(CoverageProtocolConstants.nestedDirName, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try fs.createDirectory(at: nested)
        #expect(fs.fileExists(atPath: nested.path) == true)
        #expect(fs.directoryExists(atPath: nested.path) == true)

        let visibleFile = nested.appendingPathComponent(CoverageProtocolConstants.visibleFileName)
        let hiddenFile = nested.appendingPathComponent(CoverageProtocolConstants.hiddenFileName)
        try Data(CoverageProtocolConstants.fileContent.utf8).write(to: visibleFile)
        try Data("secret".utf8).write(to: hiddenFile)

        #expect(fs.fileExists(atPath: visibleFile.path) == true)
        #expect(fs.directoryExists(atPath: visibleFile.path) == false)

        let withoutHidden = try fs.contentsOfDirectory(at: nested, includingHidden: false)
        let withHidden = try fs.contentsOfDirectory(at: nested, includingHidden: true)
        #expect(withoutHidden.count == 1)
        #expect(withHidden.count == 2)

        let attrs = try fs.attributes(at: visibleFile)
        #expect(attrs.isDirectory == false)
        #expect(attrs.sizeBytes == Int64(CoverageProtocolConstants.fileContent.utf8.count))
        #expect(attrs.modifiedAt != nil)
        #expect(try fs.readUTF8String(at: visibleFile) == CoverageProtocolConstants.fileContent)

        let missing = root.appendingPathComponent("does-not-exist.txt")
        #expect(fs.fileExists(atPath: missing.path) == false)
        #expect(fs.directoryExists(atPath: missing.path) == false)
        #expect(throws: Error.self) { _ = try fs.readUTF8String(at: missing) }
        #expect(throws: Error.self) { _ = try fs.attributes(at: missing) }
    }

    /// 验证 ProcessRunnerProtocol 四个默认重载与流式逐行回调换行剥离行为。
    @Test
    func processRunnerProtocolDefaultsForwardAndStreamLinesProperly() async throws {
        let expected = ProcessOutput(exitCode: 0, stdout: CoverageProtocolConstants.sampleCarriageReturnLine, stderr: "")
        let runner: any ProcessRunnerProtocol = MinimalProcessRunnerStub(output: expected)

        let outDefault = try await runner.run(executablePath: "/bin/echo", arguments: [])
        #expect(outDefault == expected)

        let outWithEnv = try await runner.run(
            executablePath: "/bin/echo",
            arguments: [],
            workingDirectory: nil,
            stdinData: Data(),
            environment: ["A": "B"],
            timeoutSeconds: 1
        )
        #expect(outWithEnv == expected)

        let outConvenience = try await runner.run(executablePath: "/bin/echo", arguments: [], workingDirectory: nil)
        #expect(outConvenience == expected)

        let collected = LockedLineBox()
        let streamOut = try await runner.runStreaming(
            executablePath: "/bin/echo",
            arguments: [],
            workingDirectory: nil,
            stdinData: nil,
            environment: nil,
            timeoutSeconds: 1
        ) { line in
            collected.append(line)
        }
        #expect(streamOut == expected)
        #expect(collected.lines() == ["line1", "line2"])

        let trailingNewlineRunner: any ProcessRunnerProtocol = MinimalProcessRunnerStub(
            output: ProcessOutput(exitCode: 0, stdout: "a\nb\n", stderr: "")
        )
        let collected2 = LockedLineBox()
        _ = try await trailingNewlineRunner.runStreaming(
            executablePath: "/bin/echo",
            arguments: [],
            workingDirectory: nil,
            stdinData: nil,
            environment: nil,
            timeoutSeconds: 1
        ) { line in
            collected2.append(line)
        }
        #expect(collected2.lines() == ["a", "b"])
    }

    /// 验证仅实现四参数 run 的桩在调用默认 runStreaming 扩展时能精准切分 CRLF 与空行。
    @Test
    func processRunnerDefaultRunStreamingSplitsCRLFAndEmptyLines() async throws {
        let crlfOutput = ProcessOutput(exitCode: 0, stdout: CoverageProtocolConstants.sampleStreamOutput, stderr: "")
        let runner: any ProcessRunnerProtocol = MinimalProcessRunnerStub(output: crlfOutput)
        let collected = LockedLineBox()
        let returned = try await runner.runStreaming(
            executablePath: "/bin/echo",
            arguments: [],
            workingDirectory: nil,
            stdinData: nil,
            environment: nil,
            timeoutSeconds: 1
        ) { line in
            collected.append(line)
        }
        #expect(returned == crlfOutput)
        #expect(collected.lines() == CoverageProtocolConstants.expectedCRLFStreamLines)
    }

    /// 验证 RustPluginProtocols 模型初始化与 RustPluginHosting 全部五项默认 v2 降级方法。
    @Test
    func rustPluginProtocolsModelsAndHostingDefaultsBehaveAsExpected() async {
        let manifest = RustPluginManifest(
            id: CoverageProtocolConstants.samplePluginId,
            name: "Proto",
            description: "Desc",
            buildKind: .rustcSingle,
            source: .local,
            topics: [CoverageProtocolConstants.sampleTopic],
            permissions: PluginPermissions()
        )
        let req = RustPluginCompileRequest(manifest: manifest, rustSource: "fn main() {}")
        let out = RustPluginCompileOutput(
            manifest: manifest,
            sourceHash: "sha",
            binaryURL: URL(fileURLWithPath: "/tmp/bin"),
            sourcePreview: "fn main() {}"
        )
        let bundle = RustPluginSourceBundle(manifest: manifest, rustSource: "fn main() {}")
        #expect(req.manifest.id == out.manifest.id)
        #expect(bundle.rustSource == req.rustSource)

        let host: any RustPluginHosting = MinimalRustPluginHostStub(pluginsDirectoryURL: URL(fileURLWithPath: "/tmp"))
        await #expect {
            _ = try await host.invokeCommand(pluginId: manifest.id, command: CoverageProtocolConstants.sampleCommand, params: [:], timeoutMs: 100)
        } throws: { ($0 as? SmartDesktopError)?.code == .pluginNotRunning }

        await #expect {
            _ = try await host.updatePluginConfig(id: manifest.id, config: [:], intervalMs: nil)
        } throws: { ($0 as? SmartDesktopError)?.code == .pluginNotFound }

        await #expect {
            _ = try await host.getPluginLogs(id: manifest.id, limit: 10)
        } throws: { ($0 as? SmartDesktopError)?.code == .pluginNotFound }

        await #expect {
            _ = try await host.rollbackPlugin(id: manifest.id, snapshotId: nil)
        } throws: { ($0 as? SmartDesktopError)?.code == .pluginRollbackFailed }

        #expect(await host.readPluginSourceBundle(id: manifest.id) == nil)
    }

    /// 验证 VisualVerifying 默认单组件转发、审校报告瞬态字节排除、资产存储模型与 AppLogger 全级别入口。
    @Test
    @MainActor
    func visualVerifyingAssetModelAndAppLoggerAllLevelsWorkCorrectly() async throws {
        let store = try DesktopStateService(database: SQLiteDatabase.inMemory())
        let verifier: any VisualVerifying = MinimalVisualVerifierStub()
        let capture = await verifier.verify(snapshot: store.currentSnapshot(), targetWidgetId: "w1")
        #expect(capture.domIssues.count == 1)
        #expect(VisualCaptureResult.unavailable.pngData == nil)

        let report = VisualCritiqueReport(
            overallScore: 90,
            geometryScore: 92,
            visionScore: 88,
            passed: true,
            summary: "ok",
            defects: [VisualCritiqueDefect(widgetId: "w1", severity: "low", category: "align", description: "d", suggestion: "s")],
            rounds: 1,
            providerUsed: "mock",
            wallpaperHarmony: WallpaperHarmonyAssessment(score: 90, mismatch: false, reason: nil, recommendedPrompt: nil),
            capturedPNGData: Data([1, 2, 3])
        )
        let encoded = try JSONEncoder().encode(report)
        let decoded = try JSONDecoder().decode(VisualCritiqueReport.self, from: encoded)
        #expect(decoded.capturedPNGData == nil)
        #expect(decoded.overallScore == 90)

        let asset = StoredWidgetBackdropAsset(
            assetRef: CoverageProtocolConstants.sampleAssetRef,
            dominantColor: CoverageProtocolConstants.sampleDominantColor,
            avgLuminance: 0.4,
            p90Luminance: 0.7
        )
        let decodedAsset = try JSONDecoder().decode(StoredWidgetBackdropAsset.self, from: JSONEncoder().encode(asset))
        #expect(decodedAsset == asset)

        AppLogger.debug(category: .core, "debug msg", detail: "detail text")
        AppLogger.info(category: .bridge, "info msg")
        AppLogger.warning(category: .collectors, "warn msg", detail: "")
        AppLogger.error(category: .plugin, "error msg", detail: FileManager.default.homeDirectoryForCurrentUser.path)
        let recent = AppLogStore.shared.recentEntries(limit: 10)
        #expect(recent.contains { $0.message == "error msg" })
    }
}

/// 线程安全收集流式子进程回调行的轻量容器。
private final class LockedLineBox: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []

    /// 追加一行标准输出文本。
    func append(_ line: String) {
        lock.withLock { storage.append(line) }
    }

    /// 读取已收集的全部标准输出行副本。
    func lines() -> [String] {
        lock.withLock { storage }
    }
}
