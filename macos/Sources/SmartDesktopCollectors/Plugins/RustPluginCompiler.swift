// 负责单文件 rustc 与本地 Cargo 插件的源码哈希计算、安全编译落盘与脱敏诊断报错。
import CryptoKit
import Foundation
import SmartDesktopCore

/// 实现 RustPluginCompiling 协议的本地 Rust 插件编译器与源码完整性校验器。
public struct RustPluginCompiler: RustPluginCompiling, Sendable {
    public let pluginsDirectoryURL: URL
    let detector: RustToolchainDetector
    private let processRunner: any ProcessRunnerProtocol
    let fileSystem: any FileSystemProtocol
    let homeDirectoryPath: String
    private let sdkManager: EmbeddedRustSDKManager
    private let clock: any ClockProtocol

    /// 使用插件根目录、工具链探测器、进程执行器、文件系统、内置 SDK 管理器与时钟初始化编译器。
    public init(
        pluginsDirectoryURL: URL = Self.defaultPluginsDirectoryURL(),
        detector: RustToolchainDetector = RustToolchainDetector(),
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        fileSystem: any FileSystemProtocol = LocalFileSystem(),
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path,
        sdkManager: EmbeddedRustSDKManager? = nil,
        clock: any ClockProtocol = SystemClock()
    ) {
        self.pluginsDirectoryURL = pluginsDirectoryURL
        self.detector = detector
        self.processRunner = processRunner
        self.fileSystem = fileSystem
        self.homeDirectoryPath = homeDirectoryPath
        self.sdkManager = sdkManager ?? EmbeddedRustSDKManager(
            pluginsDirectoryURL: pluginsDirectoryURL,
            processRunner: processRunner,
            fileSystem: fileSystem
        )
        self.clock = clock
    }

    /// 返回生产默认插件根目录 ~/Library/Application Support/SmartDesktop/Plugins。
    public static func defaultPluginsDirectoryURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent(CoreConstants.applicationSupportDirectoryName, isDirectory: true)
            .appendingPathComponent(CoreConstants.pluginsDirectoryName, isDirectory: true)
    }

    /// 只读探测本机 Rust 编译器与 Cargo 工具链状态。
    public func detectToolchain() async -> RustToolchainStatus {
        await detector.detect()
    }

    /// 校验插件清单、写入源码并调用 rustc 或 cargo 编译产出原子可执行二进制与哈希文件。
    public func compile(_ request: RustPluginCompileRequest) async throws -> RustPluginCompileOutput {
        try validateManifest(request.manifest)
        let resolvedToolchain = await detector.resolveToolchain()
        let pluginDir = pluginsDirectoryURL.appendingPathComponent(request.manifest.id, isDirectory: true)
        _ = try? Self.createSnapshotIfExisting(
            pluginDir: pluginDir,
            pluginId: request.manifest.id,
            timestampMs: clock.nowTimestampMs()
        )
        let srcDir = pluginDir.appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
        let binDir = pluginDir.appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        try fileSystem.createDirectory(at: srcDir)
        try fileSystem.createDirectory(at: binDir)

        let targetEngine = resolveTargetEngine(for: request.manifest, resolvedToolchain: resolvedToolchain)
        let nativeBinaryURL = binDir.appendingPathComponent(request.manifest.id, isDirectory: false)
        let wasmArtifactURL = Self.wasmArtifactURL(in: binDir, pluginId: request.manifest.id)
        let artifactURL = targetEngine == .wasm ? wasmArtifactURL : nativeBinaryURL
        switch request.manifest.buildKind {
        case .rustcSingle:
            try await compileSingleFile(
                request: request,
                resolvedToolchain: resolvedToolchain,
                targetEngine: targetEngine,
                pluginDir: pluginDir,
                srcDir: srcDir,
                artifactURL: artifactURL
            )
            let staleURL = targetEngine == .wasm ? nativeBinaryURL : wasmArtifactURL
            try? FileManager.default.removeItem(at: staleURL)
        case .cargo:
            try await compileCargoProject(
                request: request,
                resolvedToolchain: resolvedToolchain,
                pluginDir: pluginDir,
                binaryURL: nativeBinaryURL
            )
            try? FileManager.default.removeItem(at: wasmArtifactURL)
        }
        let effectiveManifest = request.manifest.withExecutionEngine(targetEngine)
        let sourceHash = try Self.computeSourceHash(pluginDir: pluginDir, buildKind: effectiveManifest.buildKind)
        try writeManifestAndHash(manifest: effectiveManifest, sourceHash: sourceHash, pluginDir: pluginDir)
        let preview = Self.readSourcePreview(pluginDir: pluginDir)
        return RustPluginCompileOutput(
            manifest: effectiveManifest,
            sourceHash: sourceHash,
            binaryURL: artifactURL,
            sourcePreview: preview
        )
    }

    /// 返回指定插件 bin 目录下对应 WASM 字节码产物的标准文件地址。
    public static func wasmArtifactURL(in binDir: URL, pluginId: String) -> URL {
        binDir.appendingPathComponent(
            "\(pluginId).\(CollectorsConstants.pluginWasmFileExtension)",
            isDirectory: false
        )
    }

    /// 确定性计算指定插件目录对应构建形态的源码 SHA-256 小写十六进制摘要。
    public static func computeSourceHash(pluginDir: URL, buildKind: PluginBuildKind) throws -> String {
        switch buildKind {
        case .rustcSingle:
            let mainFile = pluginDir
                .appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
                .appendingPathComponent(CollectorsConstants.pluginMainSourceFileName, isDirectory: false)
            let data = try Data(contentsOf: mainFile)
            return sha256Hex(of: data)
        case .cargo:
            var hasher = SHA256()
            let files = try collectCargoSourceFiles(in: pluginDir)
            guard !files.isEmpty else {
                throw SmartDesktopError.pluginCompileFailed("Cargo 插件目录缺少 Cargo.toml 或 src/*.rs 源码文件")
            }
            for relativePath in files {
                let fileURL = pluginDir.appendingPathComponent(relativePath, isDirectory: false)
                let fileData = try Data(contentsOf: fileURL)
                hasher.update(data: Data(relativePath.utf8))
                hasher.update(data: Data([0]))
                hasher.update(data: fileData)
                hasher.update(data: Data([0]))
            }
            let digest = hasher.finalize()
            return digest.map { String(format: CollectorsConstants.pluginSHA256ByteHexFormat, $0) }.joined()
        }
    }

    /// 读取截断后的入口源码预览文本供画布待授权审查面板展示。
    public static func readSourcePreview(pluginDir: URL) -> String? {
        let mainFile = pluginDir
            .appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginMainSourceFileName, isDirectory: false)
        guard let raw = try? String(contentsOf: mainFile, encoding: .utf8) else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }
        return String(raw.prefix(CoreConstants.pluginMaxSourcePreviewLength))
    }

    /// 脱敏用户主目录路径并将编译器错误输出裁剪至协议 500 字符上限。
    public static func sanitizeCompilerError(_ raw: String, homeDirectoryPath: String) -> String {
        let replaced = homeDirectoryPath.isEmpty
            ? raw
            : raw.replacingOccurrences(of: homeDirectoryPath, with: "~")
        let trimmed = replaced.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return "Rust 编译失败，请检查源码语法与类型定义"
        }
        return String(trimmed.prefix(CoreConstants.pluginMaxLastErrorLength))
    }

    /// 校验插件清单的标识格式、声明主题前缀与采样间隔合法性。
    private func validateManifest(_ manifest: RustPluginManifest) throws {
        guard PluginSignalTopicValidator.isValidPluginId(manifest.id) else {
            throw SmartDesktopError.invalidParams("Invalid Rust pluginId '\(manifest.id)'")
        }
        guard !manifest.topics.isEmpty else {
            throw SmartDesktopError.invalidParams("Rust plugin manifest requires at least one topic")
        }
        for topic in manifest.topics {
            guard PluginSignalTopicValidator.isTopic(topic, ownedBy: manifest.id) else {
                throw SmartDesktopError.invalidParams("Plugin topic '\(topic)' must start with 'plugin.\(manifest.id).'")
            }
        }
    }

    /// 依据构建形态与纯领域双模路由策略确定当前插件的编译目标执行引擎。
    private func resolveTargetEngine(
        for manifest: RustPluginManifest,
        resolvedToolchain: ResolvedRustToolchain
    ) -> PluginExecutionEngine {
        guard manifest.buildKind == .rustcSingle else {
            return .native
        }
        return PluginExecutionEngineResolver.resolve(
            permissions: manifest.permissions,
            preferred: manifest.executionEngine,
            wasmTargetAvailable: resolvedToolchain.wasmTargetAvailable
        )
    }

    /// 写入单文件 main.rs 并按目标引擎调用 rustc 原子编译产出原生可执行文件或 WASM 字节码产物。
    private func compileSingleFile(
        request: RustPluginCompileRequest,
        resolvedToolchain: ResolvedRustToolchain,
        targetEngine: PluginExecutionEngine,
        pluginDir: URL,
        srcDir: URL,
        artifactURL: URL
    ) async throws {
        guard resolvedToolchain.status.available, let rustcPath = resolvedToolchain.status.rustcPath else {
            throw missingToolchainError(for: resolvedToolchain.status, toolDisplayName: "Rust")
        }
        let mainFile = srcDir.appendingPathComponent(CollectorsConstants.pluginMainSourceFileName, isDirectory: false)
        if let source = request.rustSource {
            try source.write(to: mainFile, atomically: true, encoding: .utf8)
        }
        guard fileSystem.fileExists(atPath: mainFile.path) else {
            throw SmartDesktopError.pluginCompileFailed("缺少插件入口源码 src/main.rs")
        }
        let tempArtifactURL = artifactURL.appendingPathExtension(
            String(CollectorsConstants.pluginTempBinarySuffix.dropFirst())
        )
        try? FileManager.default.removeItem(at: tempArtifactURL)
        let effectiveSource = request.rustSource ?? (try? String(contentsOf: mainFile, encoding: .utf8)) ?? ""
        let toolchainEnv = makeSingleFileEnvironment(for: resolvedToolchain)
        let args = try await buildSingleFileRustcArguments(
            source: effectiveSource,
            targetEngine: targetEngine,
            mainFile: mainFile,
            tempArtifactURL: tempArtifactURL,
            rustcPath: rustcPath,
            resolvedToolchain: resolvedToolchain,
            environment: toolchainEnv
        )
        let output = try await processRunner.run(
            executablePath: rustcPath,
            arguments: args,
            workingDirectory: pluginDir,
            stdinData: nil,
            environment: toolchainEnv,
            timeoutSeconds: CollectorsConstants.rustCompileTimeoutSeconds
        )
        let posixMode = targetEngine == .wasm
            ? CollectorsConstants.pluginWasmPosixMode
            : CollectorsConstants.pluginExecutablePosixMode
        try finalizeCompiledBinary(
            output: output,
            builtBinaryURL: tempArtifactURL,
            targetBinaryURL: artifactURL,
            posixMode: posixMode
        )
    }

    /// 构造单文件 rustc 编译参数并在命中便携工具链、WASM 目标或引用微 SDK 时自动注入参数与 rlib。
    private func buildSingleFileRustcArguments(
        source: String,
        targetEngine: PluginExecutionEngine,
        mainFile: URL,
        tempArtifactURL: URL,
        rustcPath: String,
        resolvedToolchain: ResolvedRustToolchain,
        environment: [String: String]
    ) async throws -> [String] {
        var args = targetEngine == .wasm
            ? baseWasmSingleFileRustcArguments(for: resolvedToolchain)
            : baseSingleFileRustcArguments(for: resolvedToolchain)
        if EmbeddedRustSDKManager.sourceReferencesSDK(source) {
            let rlibURL: URL
            if targetEngine == .wasm {
                rlibURL = try await sdkManager.ensureWasmSDKRlib(
                    rustcPath: rustcPath,
                    environment: environment,
                    portableToolchain: resolvedToolchain
                )
            } else {
                rlibURL = try await sdkManager.prepareRlib(
                    rustcPath: rustcPath,
                    environment: environment,
                    portableToolchain: resolvedToolchain
                )
            }
            args.append(CollectorsConstants.rustcExternFlag)
            args.append("\(CollectorsConstants.rustSDKCrateName)=\(rlibURL.path)")
        }
        args.append(contentsOf: [
            mainFile.path,
            CollectorsConstants.rustcOutputFlag,
            tempArtifactURL.path,
        ])
        return args
    }

    /// 对本地 Cargo 项目执行 cargo build --release 并将发布产物原子复制至 bin/<id>。
    private func compileCargoProject(
        request: RustPluginCompileRequest,
        resolvedToolchain: ResolvedRustToolchain,
        pluginDir: URL,
        binaryURL: URL
    ) async throws {
        guard let cargoPath = resolvedToolchain.status.cargoPath else {
            throw missingToolchainError(for: resolvedToolchain.status, toolDisplayName: "Cargo")
        }
        let cargoTomlURL = pluginDir.appendingPathComponent(CollectorsConstants.pluginCargoManifestFileName)
        guard fileSystem.fileExists(atPath: cargoTomlURL.path) else {
            throw SmartDesktopError.pluginCompileFailed("Cargo 插件目录缺少 Cargo.toml")
        }
        let cargoConfig = makeCargoEnvironment(for: resolvedToolchain)
        let args = [
            CollectorsConstants.cargoBuildSubcommand,
            CollectorsConstants.cargoReleaseFlag,
            CollectorsConstants.cargoManifestPathFlag,
            cargoTomlURL.path,
        ]
        let output = try await processRunner.run(
            executablePath: cargoPath,
            arguments: args,
            workingDirectory: pluginDir,
            stdinData: nil,
            environment: cargoConfig.environment,
            timeoutSeconds: CollectorsConstants.cargoCompileTimeoutSeconds
        )
        guard !output.timedOut, output.exitCode == 0 else {
            let reason = output.timedOut
                ? "Cargo 编译超时（超过 \(Int(CollectorsConstants.cargoCompileTimeoutSeconds)) 秒）"
                : Self.sanitizeCompilerError(output.stderr, homeDirectoryPath: homeDirectoryPath)
            throw SmartDesktopError.pluginCompileFailed(reason)
        }
        let releaseArtifact = try locateCargoReleaseBinary(
            pluginDir: pluginDir,
            pluginId: request.manifest.id,
            sharedTargetDir: cargoConfig.targetDirectoryURL
        )
        try atomicInstallBinary(from: releaseArtifact, to: binaryURL, move: false)
    }

    /// 校验 rustc 退出码并将编译成功的临时产物原子替换到目标路径。
    private func finalizeCompiledBinary(
        output: ProcessOutput,
        builtBinaryURL: URL,
        targetBinaryURL: URL,
        posixMode: Int = CollectorsConstants.pluginExecutablePosixMode
    ) throws {
        guard !output.timedOut, output.exitCode == 0 else {
            try? FileManager.default.removeItem(at: builtBinaryURL)
            let reason = output.timedOut
                ? "rustc 编译超时（超过 \(Int(CollectorsConstants.rustCompileTimeoutSeconds)) 秒）"
                : RustcDiagnosticParser.formatCompilerError(output.stderr, homeDirectoryPath: homeDirectoryPath)
            throw SmartDesktopError.pluginCompileFailed(reason)
        }
        try atomicInstallBinary(from: builtBinaryURL, to: targetBinaryURL, move: true, posixMode: posixMode)
    }

    /// 原子复制或移动产物文件至 bin 目录并按目标类型设置对应 POSIX 权限位。
    private func atomicInstallBinary(
        from sourceURL: URL,
        to targetURL: URL,
        move: Bool,
        posixMode: Int = CollectorsConstants.pluginExecutablePosixMode
    ) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: targetURL.path) {
            try fm.removeItem(at: targetURL)
        }
        if move {
            try fm.moveItem(at: sourceURL, to: targetURL)
        } else {
            try fm.copyItem(at: sourceURL, to: targetURL)
        }
        try fm.setAttributes([.posixPermissions: posixMode], ofItemAtPath: targetURL.path)
    }

    /// 在共享 target/release 或插件本地 target/release 下定位编译产出的可执行二进制文件。
    private func locateCargoReleaseBinary(
        pluginDir: URL,
        pluginId: String,
        sharedTargetDir: URL?
    ) throws -> URL {
        if let sharedTargetDir {
            let sharedReleaseDir = sharedTargetDir.appendingPathComponent(
                CollectorsConstants.pluginCargoReleaseDirName,
                isDirectory: true
            )
            if let found = findExecutableInReleaseDirectory(sharedReleaseDir, pluginId: pluginId) {
                return found
            }
        }
        let localReleaseDir = pluginDir
            .appendingPathComponent(CollectorsConstants.pluginCargoTargetDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginCargoReleaseDirName, isDirectory: true)
        if let found = findExecutableInReleaseDirectory(localReleaseDir, pluginId: pluginId) {
            return found
        }
        throw SmartDesktopError.pluginCompileFailed("Cargo 构建完成但未在 target/release 中找到可执行二进制")
    }

    /// 原子写入规范 manifest.json 与 source.sha256 哈希防篡改文件。
    private func writeManifestAndHash(manifest: RustPluginManifest, sourceHash: String, pluginDir: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let manifestData = try encoder.encode(manifest)
        let manifestURL = pluginDir.appendingPathComponent(CollectorsConstants.pluginManifestFileName)
        let hashURL = pluginDir.appendingPathComponent(CollectorsConstants.pluginSourceHashFileName)
        try manifestData.write(to: manifestURL, options: .atomic)
        try "\(sourceHash)\n".write(to: hashURL, atomically: true, encoding: .utf8)
    }

    /// 收集 Cargo 插件的 Cargo.toml 与 src 下全部 .rs 文件的排序相对路径。
    private static func collectCargoSourceFiles(in pluginDir: URL) throws -> [String] {
        let resolvedRoot = pluginDir.standardizedFileURL.resolvingSymlinksInPath()
        let rootPrefix = resolvedRoot.path.hasSuffix("/") ? resolvedRoot.path : resolvedRoot.path + "/"
        var relativePaths: [String] = []
        let cargoToml = resolvedRoot.appendingPathComponent(CollectorsConstants.pluginCargoManifestFileName)
        if FileManager.default.fileExists(atPath: cargoToml.path) {
            relativePaths.append(CollectorsConstants.pluginCargoManifestFileName)
        }
        let srcDir = resolvedRoot.appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
        if let enumerator = FileManager.default.enumerator(at: srcDir, includingPropertiesForKeys: nil) {
            for case let fileURL as URL in enumerator where fileURL.pathExtension == CollectorsConstants.pluginRustFileExtension {
                let resolvedPath = fileURL.standardizedFileURL.resolvingSymlinksInPath().path
                if resolvedPath.hasPrefix(rootPrefix) {
                    relativePaths.append(String(resolvedPath.dropFirst(rootPrefix.count)))
                }
            }
        }
        return relativePaths.sorted()
    }

    /// 计算字节缓冲区的 64 位小写十六进制 SHA-256 摘要。
    private static func sha256Hex(of data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: CollectorsConstants.pluginSHA256ByteHexFormat, $0) }.joined()
    }
}
