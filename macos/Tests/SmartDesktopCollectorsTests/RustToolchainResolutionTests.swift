// 验证 B5 真实 Xcode CLT 假阳性回归、四级 Rust 工具链解析优先级与五件套缺项自动降级。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 覆盖 B5 链接器假阳性回归、Bundled/Managed/Custom/System 四级解析链与便携五件套降级的测试套件。
@Suite
struct RustToolchainResolutionTests {
    /// 验证系统 rustc 存在但 xcode-select 非零、目录不存在或缺少可执行 clang 时严格判定不可用并附带诊断。
    @Test
    func b5RegressionRejectsSystemRustcWhenCLTMissingOrInvalid() async throws {
        let rootDir = try makeStage2TempRoot()
        let emptyCLTDir = rootDir.appendingPathComponent("empty-clt", isDirectory: true)
        try FileManager.default.createDirectory(at: emptyCLTDir, withIntermediateDirectories: true)
        let nonExecCLT = try makeMockCLTDirectory(withExecutableClang: false)
        let xcodeCLT = try makeMockCLTDirectory(withExecutableClang: true, useXcodeToolchainSubpath: true)
        defer {
            try? FileManager.default.removeItem(at: rootDir)
            try? FileManager.default.removeItem(at: nonExecCLT.devDir)
            try? FileManager.default.removeItem(at: xcodeCLT.devDir)
        }

        let systemRustc = rootDir.appendingPathComponent("sys-bin/rustc")
        try writeMockExecutableFile(at: systemRustc)
        let sysBinDir = systemRustc.deletingLastPathComponent().path
        let failingOutputs = [
            ProcessOutput(exitCode: CollectorsTestConstants.stage2XcodeSelectExitMissing, stdout: "", stderr: "missing"),
            ProcessOutput(exitCode: 0, stdout: "\(CollectorsTestConstants.stage2MissingCLTDirPath)\n", stderr: ""),
            ProcessOutput(exitCode: 0, stdout: "\(emptyCLTDir.path)\n", stderr: ""),
            ProcessOutput(exitCode: 0, stdout: "\(nonExecCLT.devDir.path)\n", stderr: ""),
        ]
        for output in failingOutputs {
            let status = await detectSystemWithCLTOutput(sysBinDir: sysBinDir, xcodeSelectOutput: output)
            assertUnavailableWithMissingCLTDiagnostic(status)
        }

        let xcodeStatus = await detectSystemWithCLTOutput(
            sysBinDir: sysBinDir,
            xcodeSelectOutput: ProcessOutput(exitCode: 0, stdout: "\(xcodeCLT.devDir.path)\n", stderr: "")
        )
        #expect(xcodeStatus.available)
        #expect(xcodeStatus.source == .system)
        #expect(xcodeStatus.diagnostic == nil)
    }

    /// 验证四级解析链严格遵守 Bundled 优于 Managed 优于 Custom 优于 System 的优先级顺序。
    @Test
    func fourTierResolutionChainFollowsStrictPriorityOrder() async throws {
        let rootDir = try makeStage2TempRoot()
        let cltFixture = try makeMockCLTDirectory()
        defer {
            try? FileManager.default.removeItem(at: rootDir)
            try? FileManager.default.removeItem(at: cltFixture.devDir)
        }

        let bundledDir = try seedPortableToolchainBundle(
            at: rootDir.appendingPathComponent(CollectorsTestConstants.stage2BundledDirName, isDirectory: true)
        )
        let managedDir = try seedPortableToolchainBundle(
            at: rootDir.appendingPathComponent(CollectorsTestConstants.stage2ManagedDirName, isDirectory: true)
        )
        let customDir = try seedPortableToolchainBundle(
            at: rootDir.appendingPathComponent(CollectorsTestConstants.stage2CustomDirName, isDirectory: true)
        )
        let sysRustc = rootDir.appendingPathComponent("sys/bin/rustc")
        try writeMockExecutableFile(at: sysRustc)
        let runner = makeResolutionProcessRunner(cltDevDir: cltFixture.devDir)
        let env = ["PATH": sysRustc.deletingLastPathComponent().path]

        let cases: [(URL?, URL?, URL?, RustToolchainSource, Bool, String)] = [
            (bundledDir, managedDir, customDir, .bundled, true, bundledDir.resolvingSymlinksInPath().path),
            (nil, managedDir, customDir, .managed, true, managedDir.resolvingSymlinksInPath().path),
            (nil, nil, customDir, .custom, true, customDir.resolvingSymlinksInPath().path),
            (nil, nil, nil, .system, false, sysRustc.path),
        ]
        for (bundled, managed, custom, expectedSource, expectedPortable, expectedPrefix) in cases {
            let resolved = await makeTierDetector(
                runner: runner,
                env: env,
                bundled: bundled,
                managed: managed,
                custom: custom
            ).resolveToolchain()
            #expect(resolved.status.available)
            #expect(resolved.status.source == expectedSource)
            #expect(resolved.isPortable == expectedPortable)
            #expect(resolved.status.rustcPath?.hasPrefix(expectedPrefix) == true)
        }
    }

    /// 验证 Custom 便携五件套可免 CLT 解析且支持环境变量注入，而非便携 Custom 强制校验真实 CLT。
    @Test
    func customTierExemptsPortableBundleFromCLTAndEnforcesCLTForNonPortable() async throws {
        let rootDir = try makeStage2TempRoot()
        let cltFixture = try makeMockCLTDirectory()
        defer {
            try? FileManager.default.removeItem(at: rootDir)
            try? FileManager.default.removeItem(at: cltFixture.devDir)
        }

        let portableCustom = try seedPortableToolchainBundle(
            at: rootDir.appendingPathComponent(CollectorsTestConstants.stage2CustomDirName, isDirectory: true)
        )
        let noCLTRunner = makeResolutionProcessRunner(cltDevDir: nil)
        let envCustomDetector = RustToolchainDetector(
            processRunner: noCLTRunner,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: rootDir.path,
            environment: [
                "PATH": "",
                CollectorsConstants.customRustToolchainEnvKey: portableCustom.path,
            ],
            bundledToolchainDirectoryURL: nil
        )
        let portableResolved = await envCustomDetector.resolveToolchain()
        #expect(portableResolved.status.available)
        #expect(portableResolved.status.source == .custom)
        #expect(portableResolved.isPortable)

        let nonPortableCustom = rootDir.appendingPathComponent(
            CollectorsTestConstants.stage2NonPortableCustomDirName,
            isDirectory: true
        )
        try writeMockExecutableFile(at: nonPortableCustom.appendingPathComponent("bin/rustc"))

        let rejected = await makeTierDetector(
            runner: noCLTRunner,
            env: ["PATH": ""],
            bundled: nil,
            managed: nil,
            custom: nonPortableCustom
        ).resolveToolchain()
        assertUnavailableWithMissingCLTDiagnostic(rejected.status)

        let accepted = await makeTierDetector(
            runner: makeResolutionProcessRunner(cltDevDir: cltFixture.devDir),
            env: ["PATH": ""],
            bundled: nil,
            managed: nil,
            custom: nonPortableCustom
        ).resolveToolchain()
        #expect(accepted.status.available)
        #expect(accepted.status.source == .custom)
        #expect(!accepted.isPortable)
    }

    /// 验证便携五件套缺失任意一项时校验失败并自动降级至下一优先级层级，同时支持 rustlib 三元组下的 rust-lld。
    @Test
    func missingAnyPortableBundleComponentFallsBackToNextTier() async throws {
        let rootDir = try makeStage2TempRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let managedDir = try seedPortableToolchainBundle(
            at: rootDir.appendingPathComponent(CollectorsTestConstants.stage2ManagedDirName, isDirectory: true),
            lldUnderTriple: true
        )
        let validatedManaged = RustToolchainDetector.validatePortableBundle(at: managedDir)
        #expect(validatedManaged != nil)
        #expect(validatedManaged?.lldURL.path.contains(CollectorsTestConstants.stage2PortableArm64Triple) == true)

        let runner = makeResolutionProcessRunner(cltDevDir: nil)
        for (index, omitted) in PortableBundleComponent.allCases.enumerated() {
            let brokenBundled = try seedPortableToolchainBundle(
                at: rootDir.appendingPathComponent("broken-\(index)", isDirectory: true),
                omitting: omitted
            )
            #expect(RustToolchainDetector.validatePortableBundle(at: brokenBundled) == nil)
            let resolved = await makeTierDetector(
                runner: runner,
                env: ["PATH": ""],
                bundled: brokenBundled,
                managed: managedDir,
                custom: nil
            ).resolveToolchain()
            #expect(resolved.status.available)
            #expect(resolved.status.source == .managed)
        }
    }

    /// 使用给定 xcode-select 输出执行系统层级探测并返回状态结果。
    private func detectSystemWithCLTOutput(
        sysBinDir: String,
        xcodeSelectOutput: ProcessOutput
    ) async -> RustToolchainStatus {
        let runner = ScriptedPluginProcessRunner { path, _, _ in
            if path == CollectorsConstants.xcodeSelectExecutablePath {
                return xcodeSelectOutput
            }
            return ProcessOutput(
                exitCode: 0,
                stdout: "\(CollectorsTestConstants.pluginRustcVersionBanner)\n",
                stderr: ""
            )
        }
        let detector = RustToolchainDetector(
            processRunner: runner,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            environment: ["PATH": sysBinDir],
            bundledToolchainDirectoryURL: nil
        )
        return await detector.detect()
    }

    /// 断言工具链状态不可用、来源为 none 且携带非空诊断信息。
    private func assertUnavailableWithMissingCLTDiagnostic(_ status: RustToolchainStatus) {
        #expect(!status.available)
        #expect(status.source == RustToolchainSource.none)
        #expect(status.diagnostic?.isEmpty == false)
    }

    /// 构造返回便携版本横幅与可选 CLT 开发者目录的脚本化进程执行器。
    private func makeResolutionProcessRunner(cltDevDir: URL?) -> ScriptedPluginProcessRunner {
        ScriptedPluginProcessRunner { path, _, _ in
            if path == CollectorsConstants.xcodeSelectExecutablePath {
                if let cltDevDir {
                    return ProcessOutput(exitCode: 0, stdout: "\(cltDevDir.path)\n", stderr: "")
                }
                return ProcessOutput(
                    exitCode: CollectorsTestConstants.stage2XcodeSelectExitMissing,
                    stdout: "",
                    stderr: "clt missing"
                )
            }
            if path.hasSuffix("/cargo") {
                return ProcessOutput(
                    exitCode: 0,
                    stdout: "\(CollectorsTestConstants.stage2PortableCargoBanner)\n",
                    stderr: ""
                )
            }
            return ProcessOutput(
                exitCode: 0,
                stdout: "\(CollectorsTestConstants.stage2PortableRustcBanner)\n",
                stderr: ""
            )
        }
    }

    /// 按显式传入的三级目录配置构造隔离主目录的 RustToolchainDetector 实例。
    private func makeTierDetector(
        runner: ScriptedPluginProcessRunner,
        env: [String: String],
        bundled: URL?,
        managed: URL?,
        custom: URL?
    ) -> RustToolchainDetector {
        RustToolchainDetector(
            processRunner: runner,
            clock: FixedPluginClock(seconds: CollectorsTestConstants.pluginClockSeconds),
            homeDirectoryPath: CollectorsTestConstants.pluginFakeHomeDir,
            environment: env,
            bundledToolchainDirectoryURL: bundled,
            managedToolchainDirectoryURL: managed,
            customToolchainDirectoryURL: custom
        )
    }
}
