// 验证便携 Rust 工具链单文件参数与环境注入、Cargo 隔离缓存环境变量以及预编译微 SDK abi.json 命中与失配回退。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 覆盖便携工具链单文件编译、Cargo 环境变量注入与预编译 SDK ABI 校验回退的测试套件。
@Suite
struct RustPortableCompilerAndABITests {
    /// 验证命中便携工具链时单文件 rustc 传入 --sysroot、-C linker=、SDKROOT 并清除 RUSTUP_TOOLCHAIN。
    @Test
    func portableSingleFileCompileInjectsSysrootLinkerAndSDKRoot() async throws {
        let rootDir = try makeStage2TempRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let portableDir = try seedPortableToolchainBundle(
            at: rootDir.appendingPathComponent(CollectorsTestConstants.stage2BundledDirName, isDirectory: true)
        )
        let resolvedPortable = portableDir.resolvingSymlinksInPath()
        let pluginsDir = rootDir.appendingPathComponent("plugins", isDirectory: true)
        let runner = makePortableCompileRunner(commitHash: CollectorsTestConstants.stage2ABIMatchCommit)
        let detector = makePortableDetector(runner: runner, portableDir: portableDir, homeDir: rootDir)
        let compiler = RustPluginCompiler(
            pluginsDirectoryURL: pluginsDir,
            detector: detector,
            processRunner: runner,
            homeDirectoryPath: rootDir.path
        )
        let manifest = makeTestPluginManifest(
            id: CollectorsTestConstants.pluginId,
            buildKind: .rustcSingle,
            topic: CollectorsTestConstants.pluginTopic
        )
        _ = try await compiler.compile(
            RustPluginCompileRequest(manifest: manifest, rustSource: CollectorsTestConstants.pluginSourceBody)
        )

        let compileCall = try #require(
            runner.recordedDetailedInvocations().first { $0.args.contains(CollectorsConstants.rustcOutputFlag) }
        )
        let expectedLinker = resolvedPortable
            .appendingPathComponent(CollectorsConstants.portableToolchainBinDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.portableToolchainLinkerBinaryName)
            .path
        let expectedSDKStub = resolvedPortable
            .appendingPathComponent(CollectorsConstants.portableToolchainSDKStubDirName, isDirectory: true)
            .path
        assertPortableFlagsPresent(in: compileCall.args, sysrootPath: resolvedPortable.path, linkerPath: expectedLinker)
        #expect(compileCall.environment?[CollectorsConstants.sdkRootEnvironmentKey] == expectedSDKStub)
        #expect(compileCall.environment?[CollectorsConstants.rustupToolchainEnvKey] == nil)
        let portableBin = resolvedPortable
            .appendingPathComponent(CollectorsConstants.portableToolchainBinDirName, isDirectory: true)
            .path
        #expect(compileCall.environment?[CollectorsConstants.pluginPathEnvironmentKey]?.hasPrefix(portableBin) == true)
    }

    /// 验证命中便携工具链时 Cargo 编译注入全部链接器与共享缓存环境变量、清除 RUSTUP_TOOLCHAIN 并复用共享产物。
    @Test
    func portableCargoCompileInjectsCargoEnvStripsRustupAndLocatesSharedArtifact() async throws {
        let rootDir = try makeStage2TempRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let portableDir = try seedPortableToolchainBundle(
            at: rootDir.appendingPathComponent(CollectorsTestConstants.stage2BundledDirName, isDirectory: true),
            includeCargo: true
        )
        let resolvedPortable = portableDir.resolvingSymlinksInPath()
        let pluginsDir = rootDir.appendingPathComponent("plugins", isDirectory: true)
        try seedCargoPluginDirectory(in: pluginsDir)

        let runner = makePortableCargoRunner()
        let detector = makePortableDetector(runner: runner, portableDir: portableDir, homeDir: rootDir)
        let compiler = RustPluginCompiler(
            pluginsDirectoryURL: pluginsDir,
            detector: detector,
            processRunner: runner,
            homeDirectoryPath: rootDir.path
        )
        let manifest = makeTestPluginManifest(
            id: CollectorsTestConstants.pluginCargoId,
            buildKind: .cargo,
            topic: CollectorsTestConstants.pluginCargoTopic
        )
        let output = try await compiler.compile(RustPluginCompileRequest(manifest: manifest, rustSource: nil))
        #expect(FileManager.default.isExecutableFile(atPath: output.binaryURL.path))

        let cargoCall = try #require(
            runner.recordedDetailedInvocations().first { $0.args.contains(CollectorsConstants.cargoBuildSubcommand) }
        )
        let env = try #require(cargoCall.environment)
        assertPortableCargoEnvironment(env, resolvedPortable: resolvedPortable, homeDir: rootDir)
    }

    /// 验证便携包预编译微 SDK 在 abi.json 命中时零重编直接复用，在 commit 失配时携带便携参数回退编译。
    @Test
    func portableSDKPrebuiltABIMatchReusesRlibAndMismatchFallsBackWithPortableFlags() async throws {
        let rootDir = try makeStage2TempRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let sdkSha = computeStage2SHA256Hex(CollectorsTestConstants.stage2FakeSDKSourceContent)
        let abi = EmbeddedRustSDKABIMetadata(
            rustcCommitHash: CollectorsTestConstants.stage2ABIMatchCommit,
            sdkSha256: sdkSha
        )
        let portableDir = try seedPortableToolchainBundle(
            at: rootDir.appendingPathComponent(CollectorsTestConstants.stage2BundledDirName, isDirectory: true),
            includeSDKSource: true,
            abiMetadata: abi
        )
        let resolvedPortable = portableDir.resolvingSymlinksInPath()
        let expectedPrebuiltRlib = resolvedPortable
            .appendingPathComponent(CollectorsConstants.portableToolchainSDKDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.rustSDKRlibFileName)
            .path

        try await verifyPortableABIMatch(
            rootDir: rootDir,
            portableDir: portableDir,
            expectedPrebuiltRlib: expectedPrebuiltRlib
        )
        try await verifyPortableABIMismatchFallback(
            rootDir: rootDir,
            portableDir: portableDir,
            resolvedPortable: resolvedPortable,
            expectedPrebuiltRlib: expectedPrebuiltRlib
        )
    }

    /// 校验 abi.json 匹配时单文件编译零 rlib 重编且 --extern 直接指向便携包预编译 rlib。
    private func verifyPortableABIMatch(
        rootDir: URL,
        portableDir: URL,
        expectedPrebuiltRlib: String
    ) async throws {
        let pluginsDir = rootDir.appendingPathComponent("plugins-match", isDirectory: true)
        let runner = makePortableCompileRunner(commitHash: CollectorsTestConstants.stage2ABIMatchCommit)
        let detector = makePortableDetector(runner: runner, portableDir: portableDir, homeDir: rootDir)
        let compiler = RustPluginCompiler(
            pluginsDirectoryURL: pluginsDir,
            detector: detector,
            processRunner: runner,
            homeDirectoryPath: rootDir.path
        )
        let manifest = makeTestPluginManifest(
            id: CollectorsTestConstants.pluginId,
            buildKind: .rustcSingle,
            topic: CollectorsTestConstants.pluginTopic
        )
        _ = try await compiler.compile(
            RustPluginCompileRequest(manifest: manifest, rustSource: CollectorsTestConstants.stage2PortableSDKPluginSource)
        )
        let rlibCalls = runner.recordedDetailedInvocations().filter {
            $0.args.contains(CollectorsConstants.rustcCrateTypeRlib)
        }
        #expect(rlibCalls.isEmpty)
        let pluginCompile = try #require(
            runner.recordedDetailedInvocations().first { $0.args.contains(CollectorsConstants.rustcExternFlag) }
        )
        #expect(pluginCompile.args.contains("\(CollectorsConstants.rustSDKCrateName)=\(expectedPrebuiltRlib)"))
    }

    /// 校验 abi.json commit 失配时自动回退编译缓存 rlib 并同样注入 --sysroot、-C linker= 与 SDKROOT。
    private func verifyPortableABIMismatchFallback(
        rootDir: URL,
        portableDir: URL,
        resolvedPortable: URL,
        expectedPrebuiltRlib: String
    ) async throws {
        let pluginsDir = rootDir.appendingPathComponent("plugins-mismatch", isDirectory: true)
        let runner = makePortableCompileRunner(commitHash: CollectorsTestConstants.stage2ABIMismatchCommit)
        let detector = makePortableDetector(runner: runner, portableDir: portableDir, homeDir: rootDir)
        let resolved = await detector.resolveToolchain()
        let rustcPath = try #require(resolved.status.rustcPath)
        let manager = EmbeddedRustSDKManager(pluginsDirectoryURL: pluginsDir, processRunner: runner)
        let baseEnv = [CollectorsConstants.rustupToolchainEnvKey: CollectorsTestConstants.stage2PollutedRustupToolchain]

        let fallbackRlib = try await manager.prepareRlib(
            rustcPath: rustcPath,
            environment: baseEnv,
            portableToolchain: resolved
        )
        #expect(fallbackRlib.path != expectedPrebuiltRlib)
        #expect(fallbackRlib.path.contains(CollectorsConstants.rustSDKCacheDirName))

        let rlibCompile = try #require(
            runner.recordedDetailedInvocations().first { $0.args.contains(CollectorsConstants.rustcCrateTypeRlib) }
        )
        let expectedLinker = resolvedPortable
            .appendingPathComponent(CollectorsConstants.portableToolchainBinDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.portableToolchainLinkerBinaryName)
            .path
        let expectedSDKStub = resolvedPortable
            .appendingPathComponent(CollectorsConstants.portableToolchainSDKStubDirName, isDirectory: true)
            .path
        assertPortableFlagsPresent(in: rlibCompile.args, sysrootPath: resolvedPortable.path, linkerPath: expectedLinker)
        #expect(rlibCompile.environment?[CollectorsConstants.sdkRootEnvironmentKey] == expectedSDKStub)
        #expect(rlibCompile.environment?[CollectorsConstants.rustupToolchainEnvKey] == nil)
    }

    /// 构造带污染 RUSTUP_TOOLCHAIN 环境变量并指向指定便携目录的探测器。
    private func makePortableDetector(
        runner: ScriptedPluginProcessRunner,
        portableDir: URL,
        homeDir: URL
    ) -> RustToolchainDetector {
        RustToolchainDetector(
            processRunner: runner,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: homeDir.path,
            environment: [
                "PATH": "",
                CollectorsConstants.rustupToolchainEnvKey: CollectorsTestConstants.stage2PollutedRustupToolchain,
            ],
            bundledToolchainDirectoryURL: portableDir
        )
    }

    /// 构造响应 --version、-vV 与 -o 产物写入的便携单文件编译进程执行器桩。
    private func makePortableCompileRunner(commitHash: String) -> ScriptedPluginProcessRunner {
        ScriptedPluginProcessRunner(detailedHandler: { _, args, _, _ in
            if args == [CollectorsConstants.rustToolchainVersionFlag] {
                return ProcessOutput(exitCode: 0, stdout: "\(CollectorsTestConstants.stage2PortableRustcBanner)\n", stderr: "")
            }
            if args == [CollectorsConstants.rustcVerboseVersionFlag] {
                let verbose = "rustc 1.85.0-portable\ncommit-hash: \(commitHash)\nhost: aarch64-apple-darwin\n"
                return ProcessOutput(exitCode: 0, stdout: verbose, stderr: "")
            }
            if let outIdx = args.firstIndex(of: CollectorsConstants.rustcOutputFlag), outIdx + 1 < args.count {
                try CollectorsTestConstants.pluginMockShellScript.write(
                    toFile: args[outIdx + 1],
                    atomically: true,
                    encoding: .utf8
                )
            }
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        })
    }

    /// 构造响应版本探测并在共享 CARGO_TARGET_DIR/release 下写入可执行产物的 Cargo 进程执行器桩。
    private func makePortableCargoRunner() -> ScriptedPluginProcessRunner {
        ScriptedPluginProcessRunner(detailedHandler: { path, args, _, env in
            if args == [CollectorsConstants.rustToolchainVersionFlag] {
                let banner = path.hasSuffix("/cargo")
                    ? CollectorsTestConstants.stage2PortableCargoBanner
                    : CollectorsTestConstants.stage2PortableRustcBanner
                return ProcessOutput(exitCode: 0, stdout: "\(banner)\n", stderr: "")
            }
            if let sharedTarget = env?[CollectorsConstants.cargoEnvTargetDirKey] {
                let releaseBinary = URL(fileURLWithPath: sharedTarget, isDirectory: true)
                    .appendingPathComponent(CollectorsConstants.pluginCargoReleaseDirName, isDirectory: true)
                    .appendingPathComponent(CollectorsTestConstants.pluginCargoId)
                try writeMockExecutableFile(at: releaseBinary)
            }
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        })
    }

    /// 在测试插件目录下创建最小 Cargo.toml 与 src/main.rs 项目骨架。
    private func seedCargoPluginDirectory(in pluginsDir: URL) throws {
        let pluginDir = pluginsDir.appendingPathComponent(CollectorsTestConstants.pluginCargoId, isDirectory: true)
        let srcDir = pluginDir.appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try CollectorsTestConstants.pluginCargoTomlBody.write(
            to: pluginDir.appendingPathComponent(CollectorsConstants.pluginCargoManifestFileName),
            atomically: true,
            encoding: .utf8
        )
        try CollectorsTestConstants.pluginSourceBody.write(
            to: srcDir.appendingPathComponent(CollectorsConstants.pluginMainSourceFileName),
            atomically: true,
            encoding: .utf8
        )
    }

    /// 断言参数数组中成对包含 --sysroot 与 -C linker= 便携编译参数。
    private func assertPortableFlagsPresent(in args: [String], sysrootPath: String, linkerPath: String) {
        let sysrootIdx = args.firstIndex(of: CollectorsConstants.rustcSysrootFlag)
        #expect(sysrootIdx != nil)
        if let idx = sysrootIdx, idx + 1 < args.count {
            #expect(args[idx + 1] == sysrootPath)
        }
        let codegenIdx = args.firstIndex(of: CollectorsConstants.rustcCodegenFlag)
        #expect(codegenIdx != nil)
        if let idx = codegenIdx, idx + 1 < args.count {
            #expect(args[idx + 1] == "\(CollectorsConstants.rustcLinkerCodegenPrefix)\(linkerPath)")
        }
    }

    /// 断言 Cargo 子进程环境变量完整注入便携链接器、共享缓存与 SDKROOT 且清除 RUSTUP_TOOLCHAIN。
    private func assertPortableCargoEnvironment(
        _ env: [String: String],
        resolvedPortable: URL,
        homeDir: URL
    ) {
        let expectedRustc = resolvedPortable
            .appendingPathComponent(CollectorsConstants.portableToolchainBinDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.rustcBinaryName)
            .path
        let expectedLinker = resolvedPortable
            .appendingPathComponent(CollectorsConstants.portableToolchainBinDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.portableToolchainLinkerBinaryName)
            .path
        let expectedSDKStub = resolvedPortable
            .appendingPathComponent(CollectorsConstants.portableToolchainSDKStubDirName, isDirectory: true)
            .path
        let toolchainBase = RustToolchainDetector.defaultToolchainBaseDirectoryURL(homeDirectoryPath: homeDir.path)
        let expectedCargoHome = toolchainBase
            .appendingPathComponent(CollectorsConstants.managedToolchainCargoHomeDirName, isDirectory: true)
            .path
        let expectedCargoTarget = toolchainBase
            .appendingPathComponent(CollectorsConstants.managedToolchainCargoTargetDirName, isDirectory: true)
            .path

        #expect(env[CollectorsConstants.cargoEnvRustcKey] == expectedRustc)
        #expect(env[CollectorsConstants.cargoEnvArm64LinkerKey] == expectedLinker)
        #expect(env[CollectorsConstants.cargoEnvX86LinkerKey] == expectedLinker)
        #expect(env[CollectorsConstants.cargoEnvHomeKey] == expectedCargoHome)
        #expect(env[CollectorsConstants.cargoEnvTargetDirKey] == expectedCargoTarget)
        #expect(env[CollectorsConstants.sdkRootEnvironmentKey] == expectedSDKStub)
        #expect(env[CollectorsConstants.rustupToolchainEnvKey] == nil)
    }
}
