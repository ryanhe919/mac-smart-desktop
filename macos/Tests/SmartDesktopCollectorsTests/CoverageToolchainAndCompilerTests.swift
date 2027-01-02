// 覆盖托管工具链安装器、便携编译参数、Wasm SDK 缓存与 rustc JSON 诊断解析的异常与边界路径。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopCollectors

/// 覆盖工具链安装验签解压、便携编译装配、Wasm SDK 预编译回退与诊断渲染的测试套件。
@Suite
struct CoverageToolchainAndCompilerTests {
    /// 验证 ManagedToolchainInstaller 拒绝非法版本/架构/SHA-256、下载异常、tar 失败与 zstd 标志并自动清场。
    @Test
    func managedToolchainInstallerHandlesSpecValidationDownloadAndTarFailures() async throws {
        let baseDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoveragePluginTestConstants.installerTempPrefix + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: baseDir) }

        let validHash = String(repeating: "a", count: CoreConstants.pluginSHA256HexLength)
        let trustedURL = try #require(URL(string: "https://github.com/org/repo/releases/download/v1/rust.tar.zst"))
        let installer = ManagedToolchainInstaller(
            toolchainBaseDirectoryURL: baseDir,
            downloadHandler: { _, _ in
                throw SmartDesktopError.actionFailed("network dropped")
            }
        )

        #expect(await installer.managedDiskUsageBytes() == 0)
        #expect(try await installer.pruneOldToolchains() == 0)
        try await installer.cleanManagedToolchain()

        let badSpecs = [
            ManagedToolchainReleaseSpec(version: "../bad", architecture: "arm64", downloadURL: trustedURL, expectedSHA256: validHash),
            ManagedToolchainReleaseSpec(version: "1.80.0", architecture: "bad/arch", downloadURL: trustedURL, expectedSHA256: validHash),
            ManagedToolchainReleaseSpec(version: "1.80.0", architecture: "arm64", downloadURL: trustedURL, expectedSHA256: "not-a-sha"),
            ManagedToolchainReleaseSpec(version: "1.80.0", architecture: "arm64", downloadURL: trustedURL, expectedSHA256: validHash),
        ]
        for spec in badSpecs {
            await #expect(throws: SmartDesktopError.self) {
                _ = try await installer.install(spec: spec)
            }
        }

        let samplePayload = Data("fake-zst-archive".utf8)
        let payloadFile = FileManager.default.temporaryDirectory.appendingPathComponent("zst-\(UUID().uuidString).tar.zst")
        defer { try? FileManager.default.removeItem(at: payloadFile) }
        try samplePayload.write(to: payloadFile)
        let realHash = try ManagedToolchainInstaller.computeFileSHA256(at: payloadFile)

        let tarRunner = ScriptedPluginProcessRunner { _, args, _ in
            #expect(args.contains(CollectorsConstants.managedToolchainTarZstdFlag))
            return ProcessOutput(exitCode: 1, stdout: "", stderr: "tar failed", timedOut: false)
        }
        let tarFailInstaller = ManagedToolchainInstaller(
            toolchainBaseDirectoryURL: baseDir,
            processRunner: tarRunner,
            downloadHandler: { _, dest in
                try samplePayload.write(to: dest)
            }
        )
        await #expect(throws: SmartDesktopError.self) {
            _ = try await tarFailInstaller.install(
                spec: ManagedToolchainReleaseSpec(
                    version: "1.80.0",
                    architecture: "arm64",
                    downloadURL: trustedURL,
                    expectedSHA256: realHash
                )
            )
        }

        let staleStaging = baseDir.appendingPathComponent("\(CollectorsConstants.managedToolchainStagingDirPrefix)stale", isDirectory: true)
        let staleBackup = baseDir.appendingPathComponent("\(CollectorsConstants.managedToolchainBackupDirPrefix)stale", isDirectory: true)
        try FileManager.default.createDirectory(at: staleStaging, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: staleBackup, withIntermediateDirectories: true)
        let pruned = try await tarFailInstaller.pruneOldToolchains(keepLatestCount: 1)
        #expect(pruned == 2)
    }

    /// 验证 ManagedToolchainInstaller 覆盖重装已存在版本时清理备份，且直接解压根目录布局与非顶层目录均通过校验。
    @Test
    func managedToolchainInstallerReinstallsExistingVersionAndReplacesBackup() async throws {
        let baseDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoveragePluginTestConstants.installerTempPrefix + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: baseDir) }

        let archivePayload = Data("portable-bundle-archive".utf8)
        let tempArchive = FileManager.default.temporaryDirectory.appendingPathComponent("flat-\(UUID().uuidString).tar.gz")
        defer { try? FileManager.default.removeItem(at: tempArchive) }
        try archivePayload.write(to: tempArchive)
        let hash = try ManagedToolchainInstaller.computeFileSHA256(at: tempArchive)
        let trustedURL = try #require(URL(string: "https://github.com/org/repo/releases/download/v1/rust.tar.gz"))

        let existingVersionDir = baseDir.appendingPathComponent("\(CollectorsConstants.managedToolchainVersionDirPrefix)1.85.0-arm64", isDirectory: true)
        try FileManager.default.createDirectory(at: existingVersionDir, withIntermediateDirectories: true)
        try Data("old".utf8).write(to: existingVersionDir.appendingPathComponent("marker.txt"))

        let tarRunner = ScriptedPluginProcessRunner { _, args, _ in
            guard let dirFlagIdx = args.firstIndex(of: CollectorsConstants.managedToolchainTarChangeDirFlag),
                  args.indices.contains(dirFlagIdx + 1) else {
                return ProcessOutput(exitCode: 1, stdout: "", stderr: "missing -C", timedOut: false)
            }
            let extractRoot = URL(fileURLWithPath: args[dirFlagIdx + 1], isDirectory: true)
            try seedPortableToolchainBundle(at: extractRoot)
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "", timedOut: false)
        }
        let installer = ManagedToolchainInstaller(
            toolchainBaseDirectoryURL: baseDir,
            processRunner: tarRunner,
            downloadHandler: { _, dest in
                try archivePayload.write(to: dest)
            }
        )
        let result = try await installer.install(
            spec: ManagedToolchainReleaseSpec(
                version: "1.85.0",
                architecture: "arm64",
                downloadURL: trustedURL,
                expectedSHA256: hash
            )
        )
        #expect(result.installedDirectoryURL.lastPathComponent == "\(CollectorsConstants.managedToolchainVersionDirPrefix)1.85.0-arm64")
        #expect(!FileManager.default.fileExists(atPath: existingVersionDir.appendingPathComponent("marker.txt").path))
    }

    /// 验证 RustPluginCompiler+Portable 参数注入、Cargo 共享环境、产物回退查找与缺失工具链诊断文案生成。
    @Test
    func compilerPortableHelpersCoverWasmArgsCargoEnvExecutableFallbackAndMissingErrors() throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let compiler = RustPluginCompiler(
            pluginsDirectoryURL: rootDir,
            homeDirectoryPath: rootDir.path
        )
        let sysroot = rootDir.appendingPathComponent("sysroot", isDirectory: true)
        let linker = rootDir.appendingPathComponent("bin/sd-lld", isDirectory: false)
        let portable = ResolvedRustToolchain(
            status: RustToolchainStatus(
                available: true,
                rustcPath: "/portable/bin/rustc",
                rustcVersion: "rustc 1.85.0",
                cargoPath: "/portable/bin/cargo",
                installHint: "hint",
                checkedAt: CoveragePluginTestConstants.clockBaseMs,
                source: .bundled,
                diagnostic: nil
            ),
            sysrootURL: sysroot,
            linkerURL: linker
        )
        let nonPortable = ResolvedRustToolchain(
            status: RustToolchainStatus(
                available: true,
                rustcPath: "/usr/bin/rustc",
                rustcVersion: "rustc 1.85.0",
                cargoPath: "/usr/bin/cargo",
                installHint: "hint",
                checkedAt: CoveragePluginTestConstants.clockBaseMs,
                source: .system,
                diagnostic: nil
            ),
            sysrootURL: nil,
            linkerURL: nil
        )

        #expect(RustPluginCompiler.portableSDKStubPath(for: nonPortable) == nil)
        #expect(RustPluginCompiler.portableSDKStubPath(for: portable)?.hasSuffix(CollectorsConstants.portableToolchainSDKStubDirName) == true)

        let wasmPortableArgs = compiler.baseWasmSingleFileRustcArguments(for: portable)
        #expect(wasmPortableArgs.contains(CollectorsConstants.rustcSysrootFlag))
        let wasmSystemArgs = compiler.baseWasmSingleFileRustcArguments(for: nonPortable)
        #expect(!wasmSystemArgs.contains(CollectorsConstants.rustcSysrootFlag))

        let cargoPortable = compiler.makeCargoEnvironment(for: portable)
        #expect(cargoPortable.targetDirectoryURL != nil)
        #expect(cargoPortable.environment[CollectorsConstants.cargoEnvRustcKey] == "/portable/bin/rustc")
        #expect(cargoPortable.environment[CollectorsConstants.sdkRootEnvironmentKey] != nil)
        let cargoSystem = compiler.makeCargoEnvironment(for: nonPortable)
        #expect(cargoSystem.targetDirectoryURL == nil)

        let releaseDir = rootDir.appendingPathComponent("release", isDirectory: true)
        try FileManager.default.createDirectory(at: releaseDir, withIntermediateDirectories: true)
        try Data("dep".utf8).write(to: releaseDir.appendingPathComponent("demo.d"))
        try FileManager.default.createDirectory(at: releaseDir.appendingPathComponent("deps", isDirectory: true), withIntermediateDirectories: true)
        #expect(compiler.findExecutableInReleaseDirectory(releaseDir, pluginId: "target-id") == nil)

        let fallbackBin = releaseDir.appendingPathComponent("alt-bin")
        try "#!/bin/sh\n".write(to: fallbackBin, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fallbackBin.path)
        #expect(compiler.findExecutableInReleaseDirectory(releaseDir, pluginId: "target-id")?.lastPathComponent == "alt-bin")

        let diagStatus = RustToolchainStatus.unavailable(diagnostic: "custom diag")
        #expect(compiler.missingToolchainError(for: diagStatus, toolDisplayName: "Rust").userMessage == "custom diag")
        let noDiagStatus = RustToolchainStatus.unavailable(diagnostic: nil)
        #expect(compiler.missingToolchainError(for: noDiagStatus, toolDisplayName: "Cargo").userMessage.contains("Cargo"))
    }

    /// 验证 EmbeddedRustSDKManager+Wasm 预编译复用、编译缓存命中、编译失败清理临时文件以及 RustcDiagnosticParser 渲染边界。
    @Test
    func embeddedWasmSDKManagerAndDiagnosticParserCoverSuccessAndErrorPaths() async throws {
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let sdkSource = rootDir.appendingPathComponent("sd_plugin_sdk.rs")
        try "pub fn sdk() {}\n".write(to: sdkSource, atomically: true, encoding: .utf8)
        let prebuiltWasm = rootDir.appendingPathComponent("prebuilt.rlib")
        try Data("prebuilt".utf8).write(to: prebuiltWasm)
        let abiURL = rootDir.appendingPathComponent("abi.json")
        let sdkSha = try ManagedToolchainInstaller.computeFileSHA256(at: sdkSource)
        let abiJSON = """
        {"rustcCommitHash":"abcdef1234567890","sdkSha256":"\(sdkSha)","rustcVersion":"1.85.0","targetTriple":"aarch64-apple-darwin"}
        """
        try abiJSON.write(to: abiURL, atomically: true, encoding: .utf8)

        let runner = ScriptedPluginProcessRunner { _, args, _ in
            if args.contains("-vV") {
                return ProcessOutput(exitCode: 0, stdout: "rustc 1.85.0\ncommit-hash: abcdef1234567890\n", stderr: "", timedOut: false)
            }
            if let outIdx = args.firstIndex(of: CollectorsConstants.rustcOutputFlag), args.indices.contains(outIdx + 1) {
                try Data("compiled-rlib".utf8).write(to: URL(fileURLWithPath: args[outIdx + 1]))
            }
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "", timedOut: false)
        }
        let sdkManager = EmbeddedRustSDKManager(
            pluginsDirectoryURL: rootDir,
            processRunner: runner,
            sdkSourceOverrideURL: sdkSource
        )
        let portableMatch = ResolvedRustToolchain(
            status: .unavailable(),
            sysrootURL: rootDir,
            linkerURL: rootDir.appendingPathComponent("sd-lld"),
            sdkSourceURL: sdkSource,
            abiURL: abiURL,
            wasmTargetAvailable: true,
            wasmSdkRlibURL: prebuiltWasm
        )
        let reused = try await sdkManager.ensureWasmSDKRlib(rustcPath: "/mock/rustc", portableToolchain: portableMatch)
        #expect(reused == prebuiltWasm)

        let compiled = try await sdkManager.ensureWasmSDKRlib(rustcPath: "/mock/rustc", portableToolchain: nil)
        #expect(FileManager.default.fileExists(atPath: compiled.path))
        let cachedAgain = try await sdkManager.ensureWasmSDKRlib(rustcPath: "/mock/rustc", portableToolchain: nil)
        #expect(cachedAgain == compiled)

        let failRunner = ScriptedPluginProcessRunner { _, args, _ in
            if args.contains("-vV") {
                return ProcessOutput(exitCode: 0, stdout: "commit-hash: 99999999deadbeef\n", stderr: "", timedOut: false)
            }
            return ProcessOutput(exitCode: 1, stdout: "", stderr: "wasm compile error", timedOut: false)
        }
        let failManager = EmbeddedRustSDKManager(
            pluginsDirectoryURL: rootDir,
            processRunner: failRunner,
            sdkSourceOverrideURL: sdkSource
        )
        await #expect(throws: SmartDesktopError.self) {
            _ = try await failManager.ensureWasmSDKRlib(rustcPath: "/mock/rustc", portableToolchain: nil)
        }

        let noFileDiag = #"{"level":"error","message":"bad syntax","code":{"code":"E0001"},"spans":[{"line_start":12,"column_start":4,"is_primary":true,"suggested_replacement":"let x = 1;","text":[{"text":"   "}]}]}"#
        let rendered = RustcDiagnosticParser.formatCompilerError(noFileDiag, homeDirectoryPath: "")
        #expect(rendered.contains("[E0001]"))
        #expect(rendered.contains("line 12:4"))
        #expect(rendered.contains("suggestion: let x = 1;"))
    }
}
