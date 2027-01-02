// 验证 RustToolchainDetector、RustPluginCompiler、NDJSON 单一信任边界与 RustPluginHost 状态机。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 覆盖 Rust 工具链探测、单文件/Cargo 编译、NDJSON 单一信任边界与宿主完整状态机的测试套件。
@Suite
struct RustPluginHostTests {
    /// 验证 RustToolchainDetector 按 PATH 优先于 ~/.cargo/bin 与 homebrew 的顺序探测并在缺失时返回 rustup 指引。
    @Test
    func toolchainDetectorRespectsSearchOrderAndReportsMissingHint() async throws {
        let cltFixture = try makeMockCLTDirectory()
        defer { try? FileManager.default.removeItem(at: cltFixture.devDir) }

        let customRustc = "\(CollectorsTestConstants.pluginCustomPathDir)/rustc"
        let cargoBinRustc = "\(CollectorsTestConstants.pluginFakeHomeDir)/.cargo/bin/rustc"
        let cargoBinCargo = "\(CollectorsTestConstants.pluginFakeHomeDir)/.cargo/bin/cargo"
        let runner = ScriptedPluginProcessRunner { path, _, _ in
            if path == CollectorsConstants.xcodeSelectExecutablePath {
                return ProcessOutput(exitCode: 0, stdout: "\(cltFixture.devDir.path)\n", stderr: "")
            }
            if path.hasSuffix("/rustc") {
                return ProcessOutput(exitCode: 0, stdout: "\(CollectorsTestConstants.pluginRustcVersionBanner)\n", stderr: "")
            }
            return ProcessOutput(exitCode: 0, stdout: "\(CollectorsTestConstants.pluginCargoVersionBanner)\n", stderr: "")
        }

        let orderedDetector = RustToolchainDetector(
            processRunner: runner,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            environment: ["PATH": CollectorsTestConstants.pluginCustomPathDir],
            isExecutable: { path in
                path == customRustc || path == cargoBinRustc || path == cargoBinCargo || path == cltFixture.clangPath
            },
            bundledToolchainDirectoryURL: nil
        )
        let detected = await orderedDetector.detect()
        #expect(detected.available)
        #expect(detected.source == .system)
        #expect(detected.diagnostic == nil)
        #expect(detected.rustcPath == customRustc)
        #expect(detected.rustcVersion == CollectorsTestConstants.pluginRustcVersionBanner)
        #expect(detected.cargoPath == cargoBinCargo)
        #expect(detected.cargoVersion == CollectorsTestConstants.pluginCargoVersionBanner)
        #expect(detected.checkedAt == CollectorsTestConstants.pluginClockMs)

        let missingDetector = RustToolchainDetector(
            processRunner: runner,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            environment: ["PATH": ""],
            isExecutable: { _ in false },
            bundledToolchainDirectoryURL: nil
        )
        let missing = await missingDetector.detect()
        #expect(!missing.available)
        #expect(missing.source == RustToolchainSource.none)
        #expect(missing.rustcPath == nil)
        #expect(missing.cargoPath == nil)
        #expect(missing.installHint.contains("rustup"))
    }

    /// 验证 RustPluginCompiler 单文件 rustc 编译成功落盘 source.sha256 与失败时脱敏截断 stderr。
    @Test
    func compilerHandlesSingleFileSuccessAndSanitizedStderrFailure() async throws {
        let rootDir = try makeTempPluginsRoot()
        let cltFixture = try makeMockCLTDirectory()
        defer {
            try? FileManager.default.removeItem(at: rootDir)
            try? FileManager.default.removeItem(at: cltFixture.devDir)
        }

        let rustcPath = "\(CollectorsTestConstants.pluginFakeHomeDir)/.cargo/bin/rustc"
        let okRunner = ScriptedPluginProcessRunner { path, args, _ in
            if path == CollectorsConstants.xcodeSelectExecutablePath {
                return ProcessOutput(exitCode: 0, stdout: "\(cltFixture.devDir.path)\n", stderr: "")
            }
            if args == ["--version"] {
                return ProcessOutput(exitCode: 0, stdout: "\(CollectorsTestConstants.pluginRustcVersionBanner)\n", stderr: "")
            }
            if let outIdx = args.firstIndex(of: "-o"), outIdx + 1 < args.count {
                try CollectorsTestConstants.pluginMockShellScript.write(
                    toFile: args[outIdx + 1],
                    atomically: true,
                    encoding: .utf8
                )
            }
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        }
        let detector = makeMockToolchainDetector(
            runner: okRunner,
            rustcPath: rustcPath,
            cargoPath: nil,
            cltDirectoryURL: cltFixture.devDir
        )
        let compiler = RustPluginCompiler(
            pluginsDirectoryURL: rootDir,
            detector: detector,
            processRunner: okRunner,
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir
        )
        let manifest = makeTestPluginManifest(
            id: CollectorsTestConstants.pluginId,
            buildKind: .rustcSingle,
            topic: CollectorsTestConstants.pluginTopic
        )
        let output = try await compiler.compile(
            RustPluginCompileRequest(manifest: manifest, rustSource: CollectorsTestConstants.pluginSourceBody)
        )

        #expect(FileManager.default.isExecutableFile(atPath: output.binaryURL.path))
        let pluginDir = rootDir.appendingPathComponent(manifest.id, isDirectory: true)
        let recordedHash = try String(contentsOf: pluginDir.appendingPathComponent("source.sha256"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(recordedHash == output.sourceHash)
        #expect(output.sourcePreview?.contains("fn main()") == true)

        let hugeStderr = "error in \(CollectorsTestConstants.pluginFakeHomeDir)/src/main.rs: "
            + String(repeating: "x", count: CollectorsTestConstants.pluginLongErrorRepeatCount)
        let failRunner = ScriptedPluginProcessRunner { path, args, _ in
            if path == CollectorsConstants.xcodeSelectExecutablePath {
                return ProcessOutput(exitCode: 0, stdout: "\(cltFixture.devDir.path)\n", stderr: "")
            }
            if args == ["--version"] {
                return ProcessOutput(exitCode: 0, stdout: "\(CollectorsTestConstants.pluginRustcVersionBanner)\n", stderr: "")
            }
            return ProcessOutput(exitCode: 1, stdout: "", stderr: hugeStderr)
        }
        let failCompiler = RustPluginCompiler(
            pluginsDirectoryURL: rootDir,
            detector: makeMockToolchainDetector(
                runner: failRunner,
                rustcPath: rustcPath,
                cargoPath: nil,
                cltDirectoryURL: cltFixture.devDir
            ),
            processRunner: failRunner,
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir
        )
        do {
            _ = try await failCompiler.compile(
                RustPluginCompileRequest(manifest: manifest, rustSource: CollectorsTestConstants.pluginSourceBody)
            )
            Issue.record("Expected pluginCompileFailed")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginCompileFailed)
            #expect(!error.userMessage.contains(CollectorsTestConstants.pluginFakeHomeDir))
            #expect(error.userMessage.contains("~/src/main.rs"))
            #expect(error.userMessage.count <= CoreConstants.pluginMaxLastErrorLength)
        }
    }

    /// 验证 RustPluginCompiler 支持本地 Cargo 项目构建复制 release 产物并在构建失败时报错。
    @Test
    func compilerHandlesLocalCargoProjectBuildSuccessAndFailure() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let pluginDir = rootDir.appendingPathComponent(CollectorsTestConstants.pluginCargoId, isDirectory: true)
        let srcDir = pluginDir.appendingPathComponent("src", isDirectory: true)
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try CollectorsTestConstants.pluginCargoTomlBody.write(
            to: pluginDir.appendingPathComponent("Cargo.toml"),
            atomically: true,
            encoding: .utf8
        )
        try CollectorsTestConstants.pluginSourceBody.write(
            to: srcDir.appendingPathComponent("main.rs"),
            atomically: true,
            encoding: .utf8
        )

        let cargoPath = "\(CollectorsTestConstants.pluginFakeHomeDir)/.cargo/bin/cargo"
        let okRunner = ScriptedPluginProcessRunner { _, args, workDir in
            if args == ["--version"] {
                return ProcessOutput(exitCode: 0, stdout: "\(CollectorsTestConstants.pluginCargoVersionBanner)\n", stderr: "")
            }
            if let dir = workDir {
                let releaseDir = dir.appendingPathComponent("target/release", isDirectory: true)
                try FileManager.default.createDirectory(at: releaseDir, withIntermediateDirectories: true)
                let built = releaseDir.appendingPathComponent(CollectorsTestConstants.pluginCargoId)
                try "#!/bin/sh\nexit 0\n".write(to: built, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: built.path)
            }
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        }
        let manifest = makeTestPluginManifest(
            id: CollectorsTestConstants.pluginCargoId,
            buildKind: .cargo,
            topic: CollectorsTestConstants.pluginCargoTopic
        )
        let compiler = RustPluginCompiler(
            pluginsDirectoryURL: rootDir,
            detector: makeMockToolchainDetector(runner: okRunner, rustcPath: nil, cargoPath: cargoPath),
            processRunner: okRunner,
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir
        )
        let output = try await compiler.compile(RustPluginCompileRequest(manifest: manifest, rustSource: nil))
        #expect(FileManager.default.isExecutableFile(atPath: output.binaryURL.path))
        #expect(PluginSignalTopicValidator.isValidSHA256Hex(output.sourceHash))

        let failRunner = ScriptedPluginProcessRunner { _, args, _ in
            if args == ["--version"] {
                return ProcessOutput(exitCode: 0, stdout: "\(CollectorsTestConstants.pluginCargoVersionBanner)\n", stderr: "")
            }
            return ProcessOutput(exitCode: 101, stdout: "", stderr: "cargo build failed: missing crate")
        }
        let failCompiler = RustPluginCompiler(
            pluginsDirectoryURL: rootDir,
            detector: makeMockToolchainDetector(runner: failRunner, rustcPath: nil, cargoPath: cargoPath),
            processRunner: failRunner,
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir
        )
        await #expect(throws: SmartDesktopError.self) {
            _ = try await failCompiler.compile(RustPluginCompileRequest(manifest: manifest, rustSource: nil))
        }
    }

    /// 验证 PluginNDJSONBoundaryParser 一次性拦截超长 64KB、非 JSON 对象、跨插件伪造与未声明主题。
    @Test
    func ndjsonBoundaryParserEnforcesSizeObjectPrefixAndAllowlist() {
        let allowed: Set<String> = [CollectorsTestConstants.pluginTopic]
        let validLine = Data(
            #"{"topic":"plugin.gpu-thermal.metrics","data":{"tempC":51.5},"ts":1798516960000}"#.utf8
        )
        let parsed = PluginNDJSONBoundaryParser.parseLine(
            validLine,
            pluginId: CollectorsTestConstants.pluginId,
            allowedTopics: allowed
        )
        #expect(parsed?.topic == CollectorsTestConstants.pluginTopic)
        #expect(parsed?.ts == CollectorsTestConstants.pluginClockMs)

        let oversized = Data(
            ("{\"topic\":\"plugin.gpu-thermal.metrics\",\"data\":{\"pad\":\""
                + String(repeating: "a", count: CollectorsTestConstants.pluginOversizedBytes)
                + "\"},\"ts\":1798516960000}").utf8
        )
        let badPayloads: [Data] = [
            Data(),
            oversized,
            Data("[1,2,3]".utf8),
            Data("\"plain-string\"".utf8),
            Data("not-json".utf8),
            Data(#"{"topic":"plugin.other-plugin.metrics","data":{"tempC":1},"ts":1798516960000}"#.utf8),
            Data(#"{"topic":"plugin.gpu-thermal.hidden","data":{"tempC":1},"ts":1798516960000}"#.utf8),
            Data(#"{"topic":"system.time","data":{"now":1},"ts":1798516960000}"#.utf8),
        ]
        for payload in badPayloads {
            #expect(
                PluginNDJSONBoundaryParser.parseLine(
                    payload,
                    pluginId: CollectorsTestConstants.pluginId,
                    allowedTopics: allowed
                ) == nil
            )
        }
    }

    /// 验证 RustPluginHost 完整状态机、NDJSON 过滤与令牌桶限流、磁盘篡改重置待批准及删除清理。
    @Test
    func pluginHostEnforcesStateMachineRateLimitAndTamperReset() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let signalBus = SignalBus()
        let collector = PluginSignalCollector()
        let stream = signalBus.subscribe()
        let readerTask = Task {
            for await event in stream {
                switch event {
                case let .pluginSignalUpdated(frame):
                    collector.appendSignal(frame)
                case let .pluginStateChanged(payload):
                    collector.appendStateChange(payload)
                default:
                    break
                }
            }
        }
        defer {
            readerTask.cancel()
            signalBus.finishAll()
        }

        let host = try RustPluginHost(
            pluginsDirectoryURL: rootDir,
            signalBus: signalBus,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
        let output = try seedRunnableMockPlugin(in: rootDir)

        let registered = try await host.registerCompiledPlugin(output, autoApprove: false)
        #expect(registered.approvalState == .pending)
        #expect(!registered.enabled)
        #expect(registered.status == .pendingApproval)

        do {
            _ = try await host.setPluginEnabled(id: CollectorsTestConstants.pluginId, enabled: true)
            Issue.record("Expected capabilityDenied before approval")
        } catch let error as SmartDesktopError {
            #expect(error.code == .capabilityDenied)
        }

        let approved = try await host.approvePlugin(id: CollectorsTestConstants.pluginId)
        #expect(approved.approvalState == .approved)
        #expect(approved.enabled)
        #expect(approved.status == .running)

        for _ in 0 ..< CollectorsTestConstants.pluginPollMaxSteps where collector.allSignals().isEmpty {
            try? await Task.sleep(nanoseconds: CollectorsTestConstants.pluginPollStepNanos)
        }
        try? await Task.sleep(nanoseconds: CollectorsTestConstants.pluginScriptWaitNanos)
        let received = collector.allSignals()
        #expect(!received.isEmpty)
        #expect(received.count <= Int(CollectorsConstants.pluginTokenBucketBurst))
        #expect(received.allSatisfy { $0.topic == CollectorsTestConstants.pluginTopic })

        let stopped = try await host.setPluginEnabled(id: CollectorsTestConstants.pluginId, enabled: false)
        #expect(!stopped.enabled)
        #expect(stopped.status == .stopped)

        let mainFile = rootDir
            .appendingPathComponent(CollectorsTestConstants.pluginId, isDirectory: true)
            .appendingPathComponent("src/main.rs")
        try CollectorsTestConstants.pluginTamperedSourceBody.write(to: mainFile, atomically: true, encoding: .utf8)

        do {
            _ = try await host.setPluginEnabled(id: CollectorsTestConstants.pluginId, enabled: true)
            Issue.record("Expected pluginAuditFailed after tampering src/main.rs")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginAuditFailed)
        }
        let afterTamper = try #require(await host.listPlugins().first)
        #expect(afterTamper.approvalState == .pending)
        #expect(!afterTamper.enabled)
        #expect(afterTamper.status == .pendingApproval)

        try await host.removePlugin(id: CollectorsTestConstants.pluginId)
        #expect(await host.listPlugins().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: rootDir.appendingPathComponent(CollectorsTestConstants.pluginId).path))
        await host.stopAll()
    }
}
