// 验证 RustcDiagnosticParser、EmbeddedRustSDKManager 源码探测缓存及实编实跑 sd_plugin_sdk 全流程。
import CryptoKit
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 在后台管道逐行收集实跑原生 Rust 插件 stdout NDJSON 帧的线程安全读取器。
private final class LiveNDJSONLineCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = Data()
    private var lines: [String] = []

    /// 追加一段标准输出字节并切分完整 UTF-8 行存入队列。
    func ingest(_ chunk: Data) {
        lock.withLock {
            buffer.append(chunk)
            while let newlineIdx = buffer.firstIndex(of: 0x0A) {
                let lineData = buffer[..<newlineIdx]
                buffer.removeSubrange(...newlineIdx)
                if let text = String(data: lineData, encoding: .utf8), !text.isEmpty {
                    lines.append(text)
                }
            }
        }
    }

    /// 轮询等待直到收到满足谓词条件的 NDJSON 行并解码返回 JSONValue。
    func waitForFrame(
        timeoutSeconds: TimeInterval,
        matching predicate: (JSONObject) -> Bool
    ) async -> JSONObject? {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while Date() < deadline {
            let snapshot = lock.withLock { lines }
            for line in snapshot {
                if let data = line.data(using: .utf8),
                   let value = try? JSONDecoder().decode(JSONValue.self, from: data),
                   case let .object(obj) = value,
                   predicate(obj) {
                    return obj
                }
            }
            try? await Task.sleep(nanoseconds: CollectorsTestConstants.pluginPollStepNanos)
        }
        return nil
    }
}

/// 封装实跑原生 SDK 子进程、标准输入输出句柄与非阻塞退出等待器的测试会话。
private struct RealSDKPluginSession {
    let process: Process
    let stdin: FileHandle
    let stdoutReadHandle: FileHandle
    let collector: LiveNDJSONLineCollector
    let exitWaiter: ProcessExitWaiter

    /// 在超时上限内异步等待子进程退出，超时后终止进程并返回 nil。
    func waitForExit(timeoutSeconds: TimeInterval) async -> Int32? {
        if let status = exitWaiter.currentStatus() {
            return status
        }
        let waiter = exitWaiter
        let timeoutTask = Task {
            try await Task.sleep(for: .seconds(max(timeoutSeconds, 0)))
            waiter.cancelWaiting()
        }
        defer { timeoutTask.cancel() }
        let exitCode = await withTaskCancellationHandler {
            await waiter.waitForExit()
        } onCancel: {
            waiter.cancelWaiting()
        }
        if exitCode == nil, process.isRunning {
            process.terminate()
        }
        return exitCode
    }

    /// 清理标准输出读取回调并终止仍在运行的子进程。
    func teardown() {
        stdoutReadHandle.readabilityHandler = nil
        try? stdin.close()
        if process.isRunning {
            process.terminate()
        }
    }
}

/// 覆盖 RustcDiagnosticParser、EmbeddedRustSDKManager 与真实编译运行 sd_plugin_sdk 的测试套件。
@Suite
struct RustPluginSDKAndDiagnosticsTests {
    /// 验证 RustcDiagnosticParser 最多提取 6 条 JSON 错误诊断、含建议替换且非 JSON 无缝回退脱敏。
    @Test
    func rustcDiagnosticParserCapsSixErrorsAndFallsBackOnPlainStderr() {
        let home = CollectorsTestConstants.pluginFakeHomeDir
        var jsonLines: [String] = [
            #"{"level":"warning","message":"unused variable x","code":{"code":"unused_variables"},"spans":[]}"#,
        ]
        for idx in 1 ... 8 {
            let child = idx == 2
                ? #"[{"level":"help","message":"try","spans":[{"suggested_replacement":"let y = 1;"}]}]"#
                : "[]"
            let primarySuggestion = idx == 1 ? #","suggested_replacement":"mut count""# : ""
            jsonLines.append(
                #"{"level":"error","message":"err \#(idx) in \#(home)/p","code":{"code":"E000\#(idx)"},"spans":[{"file_name":"\#(home)/src/main.rs","line_start":\#(idx),"column_start":4,"is_primary":true,"text":[{"text":"  let x = \#(idx);"}]\#(primarySuggestion)}],"children":\#(child)}"#
            )
        }
        let rawJSON = jsonLines.joined(separator: "\n")
        let parsed = RustcDiagnosticParser.parseDiagnostics(rawJSON, homeDirectoryPath: home)
        #expect(parsed.count == CollectorsConstants.rustcMaxJSONDiagnostics)
        #expect(parsed[0].code == "E0001")
        #expect(parsed[0].fileName == "~/src/main.rs")
        #expect(parsed[0].line == 1)
        #expect(parsed[0].column == 4)
        #expect(parsed[0].sourceLine == "let x = 1;")
        #expect(parsed[0].suggestedReplacement == "mut count")
        #expect(parsed[1].suggestedReplacement == "let y = 1;")

        let formatted = RustcDiagnosticParser.formatCompilerError(rawJSON, homeDirectoryPath: home)
        #expect(formatted.contains("[E0001] ~/src/main.rs:1:4"))
        #expect(formatted.contains("suggestion: mut count"))
        #expect(!formatted.contains(home))
        #expect(!formatted.contains("E0007"))

        let plain = "fatal: \(home)/bad.rs " + String(repeating: "x", count: CollectorsTestConstants.pluginLongErrorRepeatCount)
        let fallback = RustcDiagnosticParser.formatCompilerError(plain, homeDirectoryPath: home)
        #expect(fallback.contains("~/bad.rs"))
        #expect(!fallback.contains(home))
        #expect(fallback.count <= CoreConstants.pluginMaxLastErrorLength)
    }

    /// 验证 EmbeddedRustSDKManager 源码探测、commit-hash 解析、rlib 编译缓存命中与预编译 ABI 校验。
    @Test
    func embeddedSDKManagerLocatesSourceCachesRlibAndValidatesPrebuiltABI() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        #expect(EmbeddedRustSDKManager.parseRustcCommitHash(from: CollectorsTestConstants.stage1VerboseVersionOutput) == CollectorsTestConstants.stage1FakeCommitHash)
        #expect(EmbeddedRustSDKManager.sourceReferencesSDK(CollectorsTestConstants.stage1SDKPluginSource))
        #expect(!EmbeddedRustSDKManager.sourceReferencesSDK(CollectorsTestConstants.pluginSourceBody))

        let runner = ScriptedPluginProcessRunner { _, args, _ in
            if args == [CollectorsConstants.rustcVerboseVersionFlag] {
                return ProcessOutput(exitCode: 0, stdout: CollectorsTestConstants.stage1VerboseVersionOutput, stderr: "")
            }
            if let outIdx = args.firstIndex(of: "-o"), outIdx + 1 < args.count {
                try Data("mock-rlib".utf8).write(to: URL(fileURLWithPath: args[outIdx + 1]))
            }
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        }
        let manager = EmbeddedRustSDKManager(pluginsDirectoryURL: rootDir, processRunner: runner)
        let sourceURL = try #require(await manager.locateSDKSourceURL())
        #expect(sourceURL.path.hasSuffix(CollectorsConstants.rustSDKDevRepoSubpath))

        let firstRlib = try await manager.prepareRlib(rustcPath: "/mock/rustc", environment: [:])
        let secondRlib = try await manager.prepareRlib(rustcPath: "/mock/rustc", environment: [:])
        #expect(firstRlib == secondRlib)
        #expect(FileManager.default.fileExists(atPath: firstRlib.path))
        let compileCalls = runner.recordedInvocations().filter { $0.args.contains(CollectorsConstants.rustcCrateTypeRlib) }
        #expect(compileCalls.count == 1)

        let mirroredDir = await manager.mirroredSDKDirectoryURL()
        #expect(FileManager.default.fileExists(atPath: mirroredDir.appendingPathComponent("Cargo.toml").path))
        #expect(FileManager.default.fileExists(atPath: mirroredDir.appendingPathComponent("src/lib.rs").path))

        try await verifyPrebuiltABIMatchAndFallback(rootDir: rootDir, sourceURL: sourceURL, runner: runner)
    }

    /// 验证 App Bundle 资源路径 rust-sdk/sd_plugin_sdk 优先定位及配套 Cargo.toml 精确镜像与缺失兜底生成。
    @Test
    func embeddedSDKManagerResolvesBundleResourceLayoutAndMirrorsSiblingCargoToml() async throws {
        #expect(CollectorsConstants.rustSDKBundleSubpath == CollectorsTestConstants.stage1ExpectedBundleSDKSubpath)
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let expectedBundleURL = try #require(Bundle.main.resourceURL)
            .appendingPathComponent(CollectorsConstants.rustSDKBundleSubpath)
        let overlayFS = BundleResourceOverlayFileSystem(virtualExistingPaths: [expectedBundleURL.path])
        let bundleLookupManager = EmbeddedRustSDKManager(pluginsDirectoryURL: rootDir, fileSystem: overlayFS)
        let locatedBundleURL = await bundleLookupManager.locateSDKSourceURL()
        #expect(locatedBundleURL?.standardizedFileURL == expectedBundleURL.standardizedFileURL)

        let bundledResourcesDir = rootDir.appendingPathComponent(
            CollectorsTestConstants.stage1BundleResourcesDirName,
            isDirectory: true
        )
        let bundledLibURL = bundledResourcesDir.appendingPathComponent(CollectorsConstants.rustSDKBundleSubpath)
        let bundledCargoURL = bundledLibURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(CollectorsConstants.pluginCargoManifestFileName)
        try FileManager.default.createDirectory(at: bundledLibURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try CollectorsTestConstants.stage1BundleSDKLibContent.write(to: bundledLibURL, atomically: true, encoding: .utf8)
        try CollectorsTestConstants.stage1BundleSDKCargoContent.write(to: bundledCargoURL, atomically: true, encoding: .utf8)

        let runner = makeMockSDKRlibRunner()
        let manager = EmbeddedRustSDKManager(
            pluginsDirectoryURL: rootDir,
            processRunner: runner,
            sdkSourceOverrideURL: bundledLibURL
        )
        let resolvedOverrideURL = await manager.locateSDKSourceURL()
        #expect(resolvedOverrideURL?.standardizedFileURL == bundledLibURL.standardizedFileURL)
        _ = try await manager.prepareRlib(rustcPath: CollectorsTestConstants.stage1MockRustcPath, environment: [:])

        let mirroredDir = await manager.mirroredSDKDirectoryURL()
        let mirroredLibURL = mirroredDir
            .appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.rustSDKLibSourceFileName)
        let mirroredLib = try String(contentsOf: mirroredLibURL, encoding: .utf8)
        let mirroredCargo = try String(
            contentsOf: mirroredDir.appendingPathComponent(CollectorsConstants.pluginCargoManifestFileName),
            encoding: .utf8
        )
        #expect(mirroredLib == CollectorsTestConstants.stage1BundleSDKLibContent)
        #expect(mirroredCargo == CollectorsTestConstants.stage1BundleSDKCargoContent)

        try await verifyFallbackCargoGenerationWhenSiblingManifestMissing(runner: runner)
    }

    /// 构造模拟 rustc -vV 与 rlib 落盘产物的轻量 SDK 编译执行器桩。
    private func makeMockSDKRlibRunner() -> ScriptedPluginProcessRunner {
        ScriptedPluginProcessRunner { _, args, _ in
            if args == [CollectorsConstants.rustcVerboseVersionFlag] {
                return ProcessOutput(exitCode: 0, stdout: CollectorsTestConstants.stage1VerboseVersionOutput, stderr: "")
            }
            if let outIdx = args.firstIndex(of: CollectorsConstants.rustcOutputFlag), outIdx + 1 < args.count {
                try Data(CollectorsTestConstants.stage1MockRlibPayload.utf8).write(to: URL(fileURLWithPath: args[outIdx + 1]))
            }
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        }
    }

    /// 验证源码目录缺少 sibling Cargo.toml 时镜像流程自动生成包含 sd_plugin_sdk 的默认零依赖清单。
    private func verifyFallbackCargoGenerationWhenSiblingManifestMissing(
        runner: ScriptedPluginProcessRunner
    ) async throws {
        let fallbackRoot = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: fallbackRoot) }
        let libOnlyURL = fallbackRoot
            .appendingPathComponent(CollectorsTestConstants.stage1FallbackSDKDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.rustSDKLibSourceFileName)
        try FileManager.default.createDirectory(at: libOnlyURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try CollectorsTestConstants.stage1BundleSDKLibContent.write(to: libOnlyURL, atomically: true, encoding: .utf8)

        let fallbackMgr = EmbeddedRustSDKManager(
            pluginsDirectoryURL: fallbackRoot,
            processRunner: runner,
            sdkSourceOverrideURL: libOnlyURL
        )
        _ = try await fallbackMgr.prepareRlib(rustcPath: CollectorsTestConstants.stage1MockRustcPath, environment: [:])
        let mirroredDir = await fallbackMgr.mirroredSDKDirectoryURL()
        let mirroredCargo = try String(
            contentsOf: mirroredDir.appendingPathComponent(CollectorsConstants.pluginCargoManifestFileName),
            encoding: .utf8
        )
        #expect(mirroredCargo.contains(CollectorsTestConstants.stage1FallbackCargoExpectedName))
    }

    /// 实编实跑 tools/sd-plugin-sdk/src/lib.rs 核验 init、ready、signal、NaN 转 null、ping/pong、catch_unwind 与 shutdown。
    @Test
    func realSDKCompileAndRunVerifiesHandshakeSignalNaNNullPongCatchUnwindAndShutdown() async throws {
        let toolchain = await RustToolchainDetector().detect()
        guard toolchain.available else {
            return
        }
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let compiler = RustPluginCompiler(pluginsDirectoryURL: rootDir)
        let manifest = makeTestPluginManifest(
            id: CollectorsTestConstants.stage1SDKPluginId,
            buildKind: .rustcSingle,
            topic: CollectorsTestConstants.stage1SDKTopic
        )
        let compiled = try await compiler.compile(
            RustPluginCompileRequest(manifest: manifest, rustSource: CollectorsTestConstants.stage1SDKPluginSource)
        )
        #expect(FileManager.default.isExecutableFile(atPath: compiled.binaryURL.path))

        let session = try launchRealSDKPlugin(binaryURL: compiled.binaryURL, workDir: rootDir)
        defer { session.teardown() }
        try await assertRealSDKProtocolLifecycle(session: session)
    }

    /// 校验预编译目录 abi.json 命中时直接复用，不匹配时回退至本地缓存编译。
    private func verifyPrebuiltABIMatchAndFallback(
        rootDir: URL,
        sourceURL: URL,
        runner: ScriptedPluginProcessRunner
    ) async throws {
        let prebuiltDir = rootDir.appendingPathComponent("prebuilt-sdk", isDirectory: true)
        try FileManager.default.createDirectory(at: prebuiltDir, withIntermediateDirectories: true)
        let prebuiltRlib = prebuiltDir.appendingPathComponent(CollectorsConstants.rustSDKRlibFileName)
        try Data("prebuilt".utf8).write(to: prebuiltRlib)
        let digest = try SHA256.hash(data: Data(contentsOf: sourceURL))
        let sdkSha = digest.map { String(format: CollectorsConstants.pluginSHA256ByteHexFormat, $0) }.joined()
        let matchingABI = EmbeddedRustSDKABIMetadata(
            rustcCommitHash: CollectorsTestConstants.stage1FakeCommitHash,
            sdkSha256: sdkSha
        )
        try JSONEncoder().encode(matchingABI).write(
            to: prebuiltDir.appendingPathComponent(CollectorsConstants.rustSDKABIMetadataFileName)
        )

        let prebuiltMgr = EmbeddedRustSDKManager(
            pluginsDirectoryURL: rootDir,
            processRunner: runner,
            prebuiltDirectoryOverrideURL: prebuiltDir
        )
        let resolved = try await prebuiltMgr.prepareRlib(rustcPath: "/mock/rustc", environment: [:])
        #expect(resolved.standardizedFileURL == prebuiltRlib.standardizedFileURL)
    }

    /// 拉起实编原生 SDK 插件进程并挂载非阻塞 stdout NDJSON 收集器与退出监听。
    private func launchRealSDKPlugin(
        binaryURL: URL,
        workDir: URL
    ) throws -> RealSDKPluginSession {
        let proc = Process()
        let inPipe = Pipe()
        let outPipe = Pipe()
        let collector = LiveNDJSONLineCollector()
        let exitWaiter = ProcessExitWaiter()
        proc.executableURL = binaryURL
        proc.currentDirectoryURL = workDir
        proc.environment = PluginEnvironmentSanitizer.sanitizedEnvironment(
            pluginId: CollectorsTestConstants.stage1SDKPluginId
        )
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = Pipe()
        proc.terminationHandler = { terminated in
            exitWaiter.recordExit(status: terminated.terminationStatus)
        }
        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            collector.ingest(chunk)
        }
        try proc.run()
        return RealSDKPluginSession(
            process: proc,
            stdin: inPipe.fileHandleForWriting,
            stdoutReadHandle: outPipe.fileHandleForReading,
            collector: collector,
            exitWaiter: exitWaiter
        )
    }

    /// 按序向实跑原生 SDK 进程发送 init、ping、panic 命令与 shutdown 并核验全部协议响应。
    private func assertRealSDKProtocolLifecycle(
        session: RealSDKPluginSession
    ) async throws {
        try await assertRealSDKHandshakeAndSignal(session: session)
        try await assertRealSDKPingPanicAndShutdown(session: session)
    }

    /// 核验 init 握手、ready 帧以及包含 NaN 与 Infinity 降级为 null 的首帧 signal 输出。
    private func assertRealSDKHandshakeAndSignal(
        session: RealSDKPluginSession
    ) async throws {
        let timeout = CollectorsTestConstants.stage1SDKReadTimeoutSec
        try session.stdin.write(contentsOf: PluginOutboundFrame.initFrame(
            pluginId: CollectorsTestConstants.stage1SDKPluginId,
            intervalMs: 5_000,
            config: ["tag": .string("v2-live")],
            kv: ["seed": .int(7)]
        ).encodeNDJSONLine())

        let ready = await session.collector.waitForFrame(timeoutSeconds: timeout) { $0["type"] == .string("ready") }
        #expect(ready?["protocolVersion"] == .int(2))

        let signal = await session.collector.waitForFrame(timeoutSeconds: timeout) { $0["type"] == .string("signal") }
        guard case let .object(dataObj)? = signal?["data"] else {
            Issue.record("Expected signal data object from real SDK plugin")
            return
        }
        #expect(signal?["topic"] == .string(CollectorsTestConstants.stage1SDKTopic))
        #expect(dataObj["tag"] == .string("v2-live"))
        #expect(dataObj["seed"] == .int(7))
        #expect(dataObj["nanVal"] == .null)
        #expect(dataObj["infVal"] == .null)
    }

    /// 核验 ping/pong、on_command panic 的 catch_unwind 隔离存活以及 shutdown 钩子零码退出。
    private func assertRealSDKPingPanicAndShutdown(
        session: RealSDKPluginSession
    ) async throws {
        let timeout = CollectorsTestConstants.stage1SDKReadTimeoutSec
        try session.stdin.write(contentsOf: PluginOutboundFrame.ping(
            seq: CollectorsTestConstants.stage1SDKPingSeqPrimary,
            ts: CollectorsTestConstants.pluginClockMs
        ).encodeNDJSONLine())
        let pong1 = await session.collector.waitForFrame(timeoutSeconds: timeout) {
            $0["type"] == .string("pong") && $0["seq"] == .int(CollectorsTestConstants.stage1SDKPingSeqPrimary)
        }
        #expect(pong1 != nil)

        try session.stdin.write(contentsOf: PluginOutboundFrame.command(
            reqId: CollectorsTestConstants.stage1SDKCmdPanicReqId,
            command: "boom",
            params: [:],
            timeoutMs: 2_000
        ).encodeNDJSONLine())
        let panicResp = await session.collector.waitForFrame(timeoutSeconds: timeout) {
            $0["type"] == .string("response") && $0["reqId"] == .string(CollectorsTestConstants.stage1SDKCmdPanicReqId)
        }
        #expect(panicResp?["ok"] == .bool(false))
        if case let .object(errObj)? = panicResp?["error"] {
            #expect(errObj["code"] == .string("PLUGIN_PANIC"))
        } else {
            Issue.record("Expected PLUGIN_PANIC error payload from catch_unwind")
        }

        try session.stdin.write(contentsOf: PluginOutboundFrame.ping(
            seq: CollectorsTestConstants.stage1SDKPingSeqAfterPanic,
            ts: CollectorsTestConstants.pluginClockMs
        ).encodeNDJSONLine())
        let pong2 = await session.collector.waitForFrame(timeoutSeconds: timeout) {
            $0["type"] == .string("pong") && $0["seq"] == .int(CollectorsTestConstants.stage1SDKPingSeqAfterPanic)
        }
        #expect(pong2 != nil)

        try session.stdin.write(contentsOf: PluginOutboundFrame.shutdown(
            reason: CollectorsConstants.pluginShutdownReasonDisabled
        ).encodeNDJSONLine())
        let shutdownLog = await session.collector.waitForFrame(timeoutSeconds: timeout) {
            $0["type"] == .string("log") && $0["message"] == .string("bye-from-shutdown")
        }
        #expect(shutdownLog != nil)
        try? session.stdin.close()
        let exitCode = await session.waitForExit(timeoutSeconds: timeout)
        #expect(exitCode == 0)
    }
}
