// 验证 SEC-C2 只读 WASI 与预打开路径隔离、SEC-M1 插件产物与清单防篡改及 SEC-L1 Git 安全参数注入。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopCollectors

/// 覆盖只读 WASI 拦截、敏感预打开路径过滤、插件批准摘要防篡改与 Git 防钩子参数的回归测试套件。
@Suite
struct Phase1CollectorsSecurityTests {
    /// 验证只读 WASI 包装器以 EROFS 拦截变更系统调用、写标志 path_open 与非 stdio fd_write，同时放行只读与 stdout。
    @Test
    func wasmReadOnlyWASIBlocksMutationsAndAllowsReadOnlyAndStdio() async throws {
        let preopenDir = try makeTempSecDir()
        defer { try? FileManager.default.removeItem(at: preopenDir) }
        try CollectorsTestConstants.secWasiSampleFileBody.write(
            to: preopenDir.appendingPathComponent(CollectorsTestConstants.secWasiSampleFileName),
            atomically: true,
            encoding: .utf8
        )
        let config = WasmSandboxConfiguration(readFilesystemPaths: [preopenDir.path])

        let mkdirRes = try await WasmSandboxEvaluator.evaluate(
            wasmBytes: CollectorsTestConstants.secWasiMkdirModuleBytes,
            exportName: CollectorsTestConstants.secWasiExportMkdir,
            configuration: config
        )
        #expect(mkdirRes.i32Values == [CollectorsConstants.wasmWASIErrnoROFS])

        let fileWriteRes = try await WasmSandboxEvaluator.evaluate(
            wasmBytes: CollectorsTestConstants.secWasiFdWriteModuleBytes,
            exportName: CollectorsTestConstants.secWasiExportFdWrite,
            i32Arguments: [CollectorsConstants.wasmWASIFirstPreopenFD],
            configuration: config
        )
        #expect(fileWriteRes.i32Values == [CollectorsConstants.wasmWASIErrnoROFS])

        let stdoutRes = try await WasmSandboxEvaluator.evaluate(
            wasmBytes: CollectorsTestConstants.secWasiFdWriteModuleBytes,
            exportName: CollectorsTestConstants.secWasiExportFdWrite,
            i32Arguments: [CollectorsConstants.wasmWASIStdoutFD],
            configuration: config
        )
        #expect(stdoutRes.i32Values == [CollectorsConstants.wasmWASIErrnoSuccess])

        try await assertPathOpenReadOnlyEnforcement(configuration: config)
    }

    /// 验证 WasmWASICapabilityPolicy.validPreopenPaths 拒绝主目录、软链 /etc、敏感用户子路径与系统目录。
    @Test
    func wasiPreopenPolicyRejectsHomeSymlinksSensitiveSubpathsAndSystemDirs() throws {
        let tempRoot = try makeTempSecDir()
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let fakeHome = tempRoot.appendingPathComponent("home", isDirectory: true)
        let safeDir = tempRoot.appendingPathComponent("safe-data", isDirectory: true)
        let symlinkToEtc = tempRoot.appendingPathComponent("link-etc", isDirectory: true)
        try FileManager.default.createDirectory(at: fakeHome, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: safeDir, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: symlinkToEtc.path, withDestinationPath: "/etc")

        var deniedInputs = [
            "~",
            "~/",
            fakeHome.path,
            symlinkToEtc.path,
        ] + CollectorsTestConstants.secWasiDeniedSystemPaths
        for subpath in CollectorsTestConstants.secWasiDeniedHomeSubpaths {
            let subURL = fakeHome.appendingPathComponent(subpath, isDirectory: true)
            try FileManager.default.createDirectory(at: subURL, withIntermediateDirectories: true)
            deniedInputs.append(subURL.path)
            deniedInputs.append("~/\(subpath)")
        }

        for deniedPath in deniedInputs {
            let resolved = WasmWASICapabilityPolicy.validPreopenPaths(
                for: [deniedPath],
                homeDirectoryPath: fakeHome.path
            )
            #expect(resolved.isEmpty, "Expected denied WASI preopen path: \(deniedPath)")
        }

        let allowed = WasmWASICapabilityPolicy.validPreopenPaths(
            for: [safeDir.path],
            homeDirectoryPath: fakeHome.path
        )
        #expect(allowed == [safeDir.resolvingSymlinksInPath().path])
    }

    /// 验证 RustPluginHost 将批准源码与产物哈希写入 SQLite approved_sha256，并在篡改 bin/<id> 或 manifest.json 时拦截降级。
    @Test
    func rustPluginHostRejectsTamperedBinaryAndManifestAndPersistsApprovedSHA256() async throws {
        let rootDir = try makeTempSecDir()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let db = try SQLiteDatabase.inMemory()
        let repo = PluginRepository(database: db)
        let output = try seedRunnableMockPlugin(in: rootDir)
        let host = RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: repo
        )
        await host.setPaused(true)
        _ = try await host.registerCompiledPlugin(output, autoApprove: false)
        _ = try await host.approvePlugin(id: CollectorsTestConstants.pluginId)

        let persisted = try #require(try repo.fetch(id: CollectorsTestConstants.pluginId))
        let token = try #require(persisted.approvedSHA256)
        let parts = token.split(separator: Character(CollectorsConstants.pluginApprovedHashSeparator))
        #expect(parts.count == 2)
        #expect(String(parts[0]) == output.sourceHash)
        #expect(PluginSignalTopicValidator.isValidSHA256Hex(String(parts[1])))

        try CollectorsTestConstants.secTamperedBinaryBody.write(
            to: output.binaryURL,
            atomically: true,
            encoding: .utf8
        )
        do {
            _ = try await host.setPluginEnabled(id: CollectorsTestConstants.pluginId, enabled: true)
            Issue.record("Expected pluginAuditFailed after tampering bin/<id>")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginAuditFailed)
        }
        let demoted = try #require(await host.listPlugins().first { $0.id == CollectorsTestConstants.pluginId })
        #expect(demoted.approvalState == .pending && !demoted.enabled)
        #expect(try repo.fetch(id: CollectorsTestConstants.pluginId)?.approvedSHA256 == nil)

        try await assertManifestTamperDowngradesOnReload(rootDir: rootDir, repo: repo, host: host)
        await host.stopAll()
    }

    /// 验证 ProjectGitCollector 执行每条只读 git 命令均强制传入 -c core.fsmonitor=false -c core.pager=cat。
    @Test
    func projectGitCollectorPassesSafeFsmonitorAndPagerConfigArgs() async throws {
        let workspaceDir = try makeTempSecDir()
        defer { try? FileManager.default.removeItem(at: workspaceDir) }

        let repoDir = workspaceDir.appendingPathComponent(CollectorsTestConstants.secGitRepoFolderName, isDirectory: true)
        try FileManager.default.createDirectory(
            at: repoDir.appendingPathComponent(CoreConstants.gitDirectoryName, isDirectory: true),
            withIntermediateDirectories: true
        )
        let runner = ScriptedPluginProcessRunner { _, _, _ in
            ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        }
        let collector = ProjectGitCollector(workspaceRoots: [workspaceDir], processRunner: runner)
        _ = await collector.scanWorkspaceRoots([workspaceDir])

        let invocations = runner.recordedInvocations()
        #expect(invocations.count == 2)
        for call in invocations {
            #expect(call.path == CollectorsConstants.gitExecutablePath)
            #expect(call.args.prefix(2) == [CollectorsConstants.gitDirectoryFlag, repoDir.standardizedFileURL.path])
            let configSlice = Array(call.args.dropFirst(2).prefix(CollectorsConstants.gitSafeConfigArgs.count))
            #expect(configSlice == ["-c", "core.fsmonitor=false", "-c", "core.pager=cat"])
        }
    }

    /// 验证单文件 rustcSingle 插件扫描期零编译、审批前篡改源码触发 TOCTOU 拦截刷新预览，二次审批才编译并落盘双摘要。
    @Test
    func deferredSingleFilePluginBlocksTOCTOUUntilReapprovalAndRecordsDualHash() async throws {
        let rootDir = try makeTempSecDir()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let pluginId = CollectorsTestConstants.secDeferredSinglePluginId
        let pluginDir = rootDir.appendingPathComponent(pluginId, isDirectory: true)
        let srcURL = pluginDir
            .appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginMainSourceFileName)
        try FileManager.default.createDirectory(at: srcURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try CollectorsTestConstants.secDeferredSourceV1.write(to: srcURL, atomically: true, encoding: .utf8)
        let manifest = makeTestPluginManifest(
            id: pluginId,
            buildKind: .rustcSingle,
            topic: CollectorsTestConstants.secDeferredSingleTopic
        )
        try JSONEncoder().encode(manifest).write(
            to: pluginDir.appendingPathComponent(CollectorsConstants.pluginManifestFileName),
            options: .atomic
        )

        let db = try SQLiteDatabase.inMemory()
        let repo = PluginRepository(database: db)
        let compiler = DeferredSingleFileStubCompiler(pluginsRoot: rootDir)
        let host = RustPluginHost(
            pluginsDirectoryURL: rootDir,
            compiler: compiler,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: repo
        )
        await host.setPaused(true)

        let scan = await host.scanLocalPlugins()
        let pendingV1 = try #require(scan.plugins.first { $0.id == pluginId })
        #expect(pendingV1.approvalState == .pending && !pendingV1.enabled && pendingV1.status == .pendingApproval)
        #expect(await compiler.compileCount == 0)

        try CollectorsTestConstants.secDeferredSourceV2.write(to: srcURL, atomically: true, encoding: .utf8)
        let v2Hash = try RustPluginCompiler.computeSourceHash(pluginDir: pluginDir, buildKind: .rustcSingle)
        do {
            _ = try await host.approvePlugin(id: pluginId)
            Issue.record("Expected pluginAuditFailed when single-file source mutated before approval")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginAuditFailed)
        }
        #expect(await compiler.compileCount == 0)
        let refreshed = try #require(await host.listPlugins().first { $0.id == pluginId })
        #expect(refreshed.approvalState == .pending && !refreshed.enabled)
        #expect(refreshed.sourceHash == v2Hash)
        #expect(refreshed.sourcePreview?.contains(CollectorsTestConstants.secDeferredSourceV2Marker) == true)

        let approved = try await host.approvePlugin(id: pluginId)
        #expect(await compiler.compileCount == 1)
        #expect(approved.approvalState == .approved && approved.enabled)

        let expectedArtifactHash = try RustPluginCompiler.computeArtifactHash(
            pluginDir: pluginDir,
            pluginId: pluginId,
            executionEngine: .native
        )
        let persisted = try #require(try repo.fetch(id: pluginId))
        #expect(persisted.approvedSHA256 == "\(v2Hash)\(CollectorsConstants.pluginApprovedHashSeparator)\(expectedArtifactHash)")
        await host.stopAll()
    }

    /// 断言 path_open 拒绝 O_CREAT/O_TRUNC/FD_WRITE/APPEND 并放行纯只读打开已有文件。
    private func assertPathOpenReadOnlyEnforcement(configuration: WasmSandboxConfiguration) async throws {
        let deniedCalls: [[UInt32]] = [
            [
                CollectorsTestConstants.secWasiOFlagCreat,
                CollectorsTestConstants.secWasiRightFdRead,
                CollectorsTestConstants.secWasiFdFlagNone,
            ],
            [
                CollectorsTestConstants.secWasiOFlagTrunc,
                CollectorsTestConstants.secWasiRightFdRead,
                CollectorsTestConstants.secWasiFdFlagNone,
            ],
            [
                CollectorsTestConstants.secWasiOFlagNone,
                CollectorsTestConstants.secWasiRightFdWrite,
                CollectorsTestConstants.secWasiFdFlagNone,
            ],
            [
                CollectorsTestConstants.secWasiOFlagNone,
                CollectorsTestConstants.secWasiRightFdRead,
                CollectorsTestConstants.secWasiFdFlagAppend,
            ],
        ]
        for args in deniedCalls {
            let denied = try await WasmSandboxEvaluator.evaluate(
                wasmBytes: CollectorsTestConstants.secWasiPathOpenModuleBytes,
                exportName: CollectorsTestConstants.secWasiExportPathOpen,
                i32Arguments: args,
                configuration: configuration
            )
            #expect(denied.i32Values == [CollectorsConstants.wasmWASIErrnoROFS])
        }
        let readOnlyOk = try await WasmSandboxEvaluator.evaluate(
            wasmBytes: CollectorsTestConstants.secWasiPathOpenModuleBytes,
            exportName: CollectorsTestConstants.secWasiExportPathOpen,
            i32Arguments: [
                CollectorsTestConstants.secWasiOFlagNone,
                CollectorsTestConstants.secWasiRightFdRead,
                CollectorsTestConstants.secWasiFdFlagNone,
            ],
            configuration: configuration
        )
        #expect(readOnlyOk.i32Values == [CollectorsConstants.wasmWASIErrnoSuccess])
    }

    /// 断言批准后篡改 manifest.json 会在宿主重载扫描时被防篡改基线检出并强制降级为待批准。
    private func assertManifestTamperDowngradesOnReload(
        rootDir: URL,
        repo: PluginRepository,
        host: RustPluginHost
    ) async throws {
        _ = try await host.approvePlugin(id: CollectorsTestConstants.pluginId)
        let manifestURL = rootDir
            .appendingPathComponent(CollectorsTestConstants.pluginId, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginManifestFileName)
        var tamperedManifest = makeTestPluginManifest(
            id: CollectorsTestConstants.pluginId,
            buildKind: .rustcSingle,
            topic: CollectorsTestConstants.pluginTopic
        )
        tamperedManifest = RustPluginManifest(
            id: tamperedManifest.id,
            name: tamperedManifest.name,
            description: tamperedManifest.description,
            buildKind: tamperedManifest.buildKind,
            source: tamperedManifest.source,
            topics: tamperedManifest.topics,
            permissions: PluginPermissions(readSystemMetrics: true, spawnSubprocess: true),
            intervalMs: tamperedManifest.intervalMs
        )
        try JSONEncoder().encode(tamperedManifest).write(to: manifestURL, options: .atomic)

        let reloaded = RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            pluginRepository: repo
        )
        await reloaded.setPaused(true)
        let scan = await reloaded.scanLocalPlugins()
        let summary = try #require(scan.plugins.first { $0.id == CollectorsTestConstants.pluginId })
        #expect(summary.approvalState == .pending && !summary.enabled)
        await reloaded.stopAll()
    }

    /// 创建单个安全回归测试独占使用的临时目录。
    private func makeTempSecDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            CollectorsTestConstants.secTempRootPrefix + UUID().uuidString,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}

/// 计数并模拟单文件 rustcSingle 延迟编译产物与 source.sha256 落盘的隔离编译器测试桩。
private actor DeferredSingleFileStubCompiler: RustPluginCompiling {
    private let pluginsRoot: URL
    private(set) var compileCount: Int = 0

    /// 使用插件根目录初始化延迟单文件编译器测试桩。
    init(pluginsRoot: URL) {
        self.pluginsRoot = pluginsRoot
    }

    /// 返回可用的本地工具链探测状态。
    func detectToolchain() async -> RustToolchainStatus {
        .unavailable()
    }

    /// 递增编译计数并将可执行脚本与真实源码哈希落盘至目标插件目录。
    func compile(_ request: RustPluginCompileRequest) async throws -> RustPluginCompileOutput {
        compileCount += 1
        let id = request.manifest.id
        let dir = pluginsRoot.appendingPathComponent(id, isDirectory: true)
        let binDir = dir.appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        let binaryURL = binDir.appendingPathComponent(id, isDirectory: false)
        try CollectorsTestConstants.secDeferredCompiledScript.write(to: binaryURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: CollectorsTestConstants.pluginExecutableMode],
            ofItemAtPath: binaryURL.path
        )
        let hash = try RustPluginCompiler.computeSourceHash(pluginDir: dir, buildKind: request.manifest.buildKind)
        try "\(hash)\n".write(
            to: dir.appendingPathComponent(CollectorsConstants.pluginSourceHashFileName),
            atomically: true,
            encoding: .utf8
        )
        return RustPluginCompileOutput(
            manifest: request.manifest,
            sourceHash: hash,
            binaryURL: binaryURL,
            sourcePreview: RustPluginCompiler.readSourcePreview(pluginDir: dir)
        )
    }
}
