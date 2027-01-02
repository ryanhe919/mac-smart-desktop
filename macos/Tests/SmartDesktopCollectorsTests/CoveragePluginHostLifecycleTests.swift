// 覆盖 RustPluginHost 全生命周期、延迟 Cargo 编译、SQLite 持久化、暂停恢复与故障降级边界。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopCollectors

/// 为宿主生命周期测试提供可编程成功或失败行为的模拟插件编译器。
private actor StubPluginCompiler: RustPluginCompiling {
    private var toolchain: RustToolchainStatus
    private var failingIds: Set<String>
    private let pluginsRoot: URL
    private(set) var compileCount: Int = 0

    /// 使用预设工具链状态、插件根目录与失败插件集合初始化模拟编译器。
    init(toolchain: RustToolchainStatus, pluginsRoot: URL, failingIds: Set<String> = []) {
        self.toolchain = toolchain
        self.pluginsRoot = pluginsRoot
        self.failingIds = failingIds
    }

    /// 切换指定插件是否模拟编译失败。
    func setShouldFail(_ shouldFail: Bool, for pluginId: String) {
        if shouldFail {
            failingIds.insert(pluginId)
        } else {
            failingIds.remove(pluginId)
        }
    }

    /// 返回预设的本机工具链探测状态。
    func detectToolchain() async -> RustToolchainStatus {
        toolchain
    }

    /// 按失败集合抛出编译错误或在磁盘写入可执行占位脚本与哈希模拟编译成功。
    func compile(_ request: RustPluginCompileRequest) async throws -> RustPluginCompileOutput {
        compileCount += 1
        let id = request.manifest.id
        if failingIds.contains(id) {
            throw SmartDesktopError.pluginCompileFailed(CoveragePluginTestConstants.compileErrorMessage)
        }
        let dir = pluginsRoot.appendingPathComponent(id, isDirectory: true)
        let binDir = dir.appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        let binaryURL = binDir.appendingPathComponent(id, isDirectory: false)
        try CoveragePluginTestConstants.sleepScript.write(to: binaryURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binaryURL.path)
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

/// 覆盖 RustPluginHost 注册、扫描、延迟 Cargo 审批、启停暂停、SQLite 持久化与心跳故障恢复的测试套件。
@Suite
struct CoveragePluginHostLifecycleTests {
    /// 验证全部宿主生命周期接口对缺失插件 ID 返回 pluginNotFound 且基础查询接口返回正确初始状态。
    @Test
    func hostRejectsMissingPluginIdsAcrossLifecycleEndpoints() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let host = try RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CoveragePluginTestConstants.clockBaseSeconds),
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
        let status = await host.currentToolchainStatus()
        #expect(!status.available)
        #expect(await host.listPlugins().isEmpty)

        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.approvePlugin(id: CoveragePluginTestConstants.missingPluginId)
        }
        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.setPluginEnabled(id: CoveragePluginTestConstants.missingPluginId, enabled: true)
        }
        await #expect(throws: SmartDesktopError.self) {
            try await host.removePlugin(id: CoveragePluginTestConstants.missingPluginId)
        }
        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.readPluginLogs(id: CoveragePluginTestConstants.missingPluginId)
        }
        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.rollbackPlugin(id: CoveragePluginTestConstants.missingPluginId)
        }
        await host.stopAll()
    }

    /// 验证 scanLocalPlugins 跳过非法目录、处理单文件编译成功与失败、自动清理已删目录并支持磁盘孤儿移除。
    @Test
    func hostScanLocalPluginsHandlesInvalidDirsCompileOutcomesAndPruning() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        try Data("stray".utf8).write(to: rootDir.appendingPathComponent("stray.txt"))
        try FileManager.default.createDirectory(
            at: rootDir.appendingPathComponent(CoveragePluginTestConstants.invalidDirName, isDirectory: true),
            withIntermediateDirectories: true
        )
        try writeUnbuiltPluginDir(
            in: rootDir,
            dirName: CoveragePluginTestConstants.mismatchDirName,
            manifestId: CoveragePluginTestConstants.singlePluginId,
            buildKind: .rustcSingle,
            topic: CoveragePluginTestConstants.singleTopic
        )
        try writeUnbuiltPluginDir(
            in: rootDir,
            dirName: CoveragePluginTestConstants.singlePluginId,
            manifestId: CoveragePluginTestConstants.singlePluginId,
            buildKind: .rustcSingle,
            topic: CoveragePluginTestConstants.singleTopic
        )
        try writeUnbuiltPluginDir(
            in: rootDir,
            dirName: CoveragePluginTestConstants.failSinglePluginId,
            manifestId: CoveragePluginTestConstants.failSinglePluginId,
            buildKind: .rustcSingle,
            topic: CoveragePluginTestConstants.failSingleTopic
        )

        let db = try SQLiteDatabase.inMemory()
        let repo = PluginRepository(database: db)
        let compiler = StubPluginCompiler(
            toolchain: .unavailable(),
            pluginsRoot: rootDir,
            failingIds: [CoveragePluginTestConstants.failSinglePluginId]
        )
        let host = RustPluginHost(
            pluginsDirectoryURL: rootDir,
            compiler: compiler,
            clock: FixedPluginClock(seconds: CoveragePluginTestConstants.clockBaseSeconds),
            pluginRepository: repo
        )

        let scan1 = await host.scanLocalPlugins()
        let byId = Dictionary(uniqueKeysWithValues: scan1.plugins.map { ($0.id, $0) })
        #expect(byId.count == 2)
        #expect(await compiler.compileCount == 0)
        #expect(byId[CoveragePluginTestConstants.singlePluginId]?.status == .pendingApproval)
        #expect(byId[CoveragePluginTestConstants.failSinglePluginId]?.status == .pendingApproval)

        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.approvePlugin(id: CoveragePluginTestConstants.failSinglePluginId)
        }
        #expect(await compiler.compileCount == 1)
        let failedSummary = await host.listPlugins().first { $0.id == CoveragePluginTestConstants.failSinglePluginId }
        #expect(failedSummary?.status == .compileError)
        #expect(failedSummary?.lastError?.contains(CoveragePluginTestConstants.compileErrorMessage) == true)

        try FileManager.default.removeItem(at: rootDir.appendingPathComponent(CoveragePluginTestConstants.failSinglePluginId))
        let scan2 = await host.scanLocalPlugins()
        #expect(scan2.plugins.map(\.id) == [CoveragePluginTestConstants.singlePluginId])

        let orphanDir = rootDir.appendingPathComponent(CoveragePluginTestConstants.orphanDiskPluginId, isDirectory: true)
        try FileManager.default.createDirectory(at: orphanDir, withIntermediateDirectories: true)
        try await host.removePlugin(id: CoveragePluginTestConstants.orphanDiskPluginId)
        #expect(!FileManager.default.fileExists(atPath: orphanDir.path))
        await host.stopAll()
    }

    /// 验证延迟编译 Cargo 插件在篡改源码时拒绝批准、编译失败落盘错误并在修复后批准成功。
    @Test
    func hostDeferredCargoPluginHandlesTamperCompileFailureAndApproval() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let cargoId = CoveragePluginTestConstants.cargoPluginId
        try writeUnbuiltPluginDir(
            in: rootDir,
            dirName: cargoId,
            manifestId: cargoId,
            buildKind: .cargo,
            topic: CoveragePluginTestConstants.cargoTopic
        )
        let compiler = StubPluginCompiler(toolchain: .unavailable(), pluginsRoot: rootDir, failingIds: [cargoId])
        let host = try RustPluginHost(
            pluginsDirectoryURL: rootDir,
            compiler: compiler,
            clock: FixedPluginClock(seconds: CoveragePluginTestConstants.clockBaseSeconds),
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )

        let scanned = await host.scanLocalPlugins()
        #expect(scanned.plugins.first?.status == .pendingApproval)

        let mainRs = rootDir.appendingPathComponent("\(cargoId)/src/main.rs")
        try CoveragePluginTestConstants.sampleRustSourceV2.write(to: mainRs, atomically: true, encoding: .utf8)
        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.approvePlugin(id: cargoId)
        }

        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.approvePlugin(id: cargoId)
        }
        let afterFail = await host.listPlugins().first { $0.id == cargoId }
        #expect(afterFail?.status == .compileError)

        await compiler.setShouldFail(false, for: cargoId)
        let approved = try await host.approvePlugin(id: cargoId)
        #expect(approved.approvalState == .approved)
        #expect(approved.status == .running)
        await host.stopAll()
    }

    /// 验证未批准启用被拒、暂停期间批准与启停保持 stopped、恢复失败降级以及可执行二进制缺失与损坏启动失败。
    @Test
    func hostHandlesPauseResumeCapabilityGuardMissingBinaryAndHeartbeatStall() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let db = try SQLiteDatabase.inMemory()
        let repo = PluginRepository(database: db)
        let output = try seedScriptPlugin(
            in: rootDir,
            id: CoveragePluginTestConstants.singlePluginId,
            topic: CoveragePluginTestConstants.singleTopic,
            script: CoveragePluginTestConstants.sleepScript
        )
        let host = RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CoveragePluginTestConstants.clockBaseSeconds),
            homeDirectoryPath: CoveragePluginTestConstants.fakeHomeDir,
            pluginRepository: repo
        )

        _ = try await host.registerCompiledPlugin(output, autoApprove: false)
        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.setPluginEnabled(id: output.manifest.id, enabled: true)
        }
        let disabledPending = try await host.setPluginEnabled(id: output.manifest.id, enabled: false)
        #expect(disabledPending.status == .pendingApproval)

        await host.setPaused(true)
        await host.setPaused(true)
        let approvedWhilePaused = try await host.approvePlugin(id: output.manifest.id)
        #expect(approvedWhilePaused.status == .stopped)

        let enabledWhilePaused = try await host.setPluginEnabled(id: output.manifest.id, enabled: true)
        #expect(enabledWhilePaused.status == .stopped)

        await host.setPaused(false)
        let resumed = await host.listPlugins().first { $0.id == output.manifest.id }
        #expect(resumed?.status == .running)

        let activeGen = await host.runnersById[output.manifest.id]?.generation ?? 0
        await host.handleHeartbeatStall(pluginId: output.manifest.id, generation: activeGen + 99, missedCount: 2)
        await host.handleHeartbeatStall(pluginId: output.manifest.id, generation: activeGen, missedCount: 2)
        #expect(await host.listPlugins().first { $0.id == output.manifest.id }?.status == .running)

        let genAfterRestart = await host.runnersById[output.manifest.id]?.generation ?? 0
        try FileManager.default.removeItem(at: output.binaryURL)
        await host.handleHeartbeatStall(pluginId: output.manifest.id, generation: genAfterRestart, missedCount: 2)
        #expect(await host.listPlugins().first { $0.id == output.manifest.id }?.status == .runtimeError)

        await host.setPaused(true)
        await host.setPaused(false)
        await host.stopAll()
    }

    /// 验证损坏不可执行二进制启动失败记录 runtimeError，以及 SQLite 仓储重载已批准插件与历史状态迁移。
    @Test
    func hostHandlesCorruptExecutableFailureAndRepositoryReload() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let id = CoveragePluginTestConstants.singlePluginId
        let output = try seedScriptPlugin(
            in: rootDir,
            id: id,
            topic: CoveragePluginTestConstants.singleTopic,
            script: CoveragePluginTestConstants.sleepScript
        )
        let db = try SQLiteDatabase.inMemory()
        let repo = PluginRepository(database: db)
        let host = RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CoveragePluginTestConstants.clockBaseSeconds),
            pluginRepository: repo
        )
        _ = try await host.registerCompiledPlugin(output, autoApprove: true)
        _ = try await host.updatePluginConfig(
            id: id,
            config: [CoveragePluginTestConstants.sampleConfigKey: .string(CoveragePluginTestConstants.sampleConfigValueA)],
            intervalMs: CoveragePluginTestConstants.validOverrideIntervalMs
        )
        await host.stopAll()

        let reloadedHost = RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CoveragePluginTestConstants.clockBaseSeconds),
            pluginRepository: repo
        )
        let scanned = await reloadedHost.scanLocalPlugins()
        #expect(scanned.plugins.first?.intervalMs == CoveragePluginTestConstants.validOverrideIntervalMs)
        #expect(scanned.plugins.first?.status == .running)
        await reloadedHost.stopAll()

        try Data([0x00, 0x01, 0x02, 0x03]).write(to: output.binaryURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: output.binaryURL.path)
        let failHost = try RustPluginHost(
            pluginsDirectoryURL: rootDir,
            clock: FixedPluginClock(seconds: CoveragePluginTestConstants.clockBaseSeconds),
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
        await #expect(throws: SmartDesktopError.self) {
            _ = try await failHost.registerCompiledPlugin(output, autoApprove: true)
        }
        #expect(await failHost.listPlugins().first?.status == .runtimeError)
        await failHost.stopAll()
    }

    /// 在插件根目录下写入尚未编译的清单、源码与可选 Cargo.toml 文件。
    private func writeUnbuiltPluginDir(
        in rootDir: URL,
        dirName: String,
        manifestId: String,
        buildKind: PluginBuildKind,
        topic: String
    ) throws {
        let dir = rootDir.appendingPathComponent(dirName, isDirectory: true)
        let srcDir = dir.appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try CoveragePluginTestConstants.sampleRustSourceV1.write(
            to: srcDir.appendingPathComponent(CollectorsConstants.pluginMainSourceFileName),
            atomically: true,
            encoding: .utf8
        )
        if buildKind == .cargo {
            try CoveragePluginTestConstants.sampleCargoToml.write(
                to: dir.appendingPathComponent(CollectorsConstants.pluginCargoManifestFileName),
                atomically: true,
                encoding: .utf8
            )
        }
        let manifest = makeTestPluginManifest(id: manifestId, buildKind: buildKind, topic: topic)
        try JSONEncoder().encode(manifest).write(to: dir.appendingPathComponent(CollectorsConstants.pluginManifestFileName))
    }

    /// 在插件根目录下写入含合法哈希与可执行脚本的测试插件并返回编译输出模型。
    private func seedScriptPlugin(
        in rootDir: URL,
        id: String,
        topic: String,
        script: String
    ) throws -> RustPluginCompileOutput {
        let dir = rootDir.appendingPathComponent(id, isDirectory: true)
        let srcDir = dir.appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
        let binDir = dir.appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        try CoveragePluginTestConstants.sampleRustSourceV1.write(
            to: srcDir.appendingPathComponent(CollectorsConstants.pluginMainSourceFileName),
            atomically: true,
            encoding: .utf8
        )
        let manifest = makeTestPluginManifest(id: id, buildKind: .rustcSingle, topic: topic)
        let hash = try RustPluginCompiler.computeSourceHash(pluginDir: dir, buildKind: .rustcSingle)
        try JSONEncoder().encode(manifest).write(to: dir.appendingPathComponent(CollectorsConstants.pluginManifestFileName))
        try "\(hash)\n".write(to: dir.appendingPathComponent(CollectorsConstants.pluginSourceHashFileName), atomically: true, encoding: .utf8)
        let binaryURL = binDir.appendingPathComponent(id, isDirectory: false)
        try script.write(to: binaryURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binaryURL.path)
        return RustPluginCompileOutput(
            manifest: manifest,
            sourceHash: hash,
            binaryURL: binaryURL,
            sourcePreview: CoveragePluginTestConstants.sampleRustSourceV1
        )
    }
}
