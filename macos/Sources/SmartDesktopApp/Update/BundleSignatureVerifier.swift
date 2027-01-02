// 基于系统 codesign 工具实现 macOS 应用包代码签名提取、Inside-Out 严格核验、健康评估与防降级校验。
import CryptoKit
import Foundation
import os
import SmartDesktopCore

/// 负责读取应用包代码签名身份、评估运行态签名健康度并强制校验更新包完整性与证书一致性。
public struct BundleSignatureVerifier: Sendable {
    private static let mainBundleHealthCache = OSAllocatedUnfairLock<(AppSigningHealth, BundleCodeSignature?)?>(
        initialState: nil
    )

    /// 初始化默认 macOS 应用包代码签名核验器。
    public init() {}

    /// 返回当前主应用包进程生命周期内已缓存的签名健康评估结果，尚未评估时返回空值。
    public static func cachedMainBundleSigningHealth() -> (health: AppSigningHealth, signature: BundleCodeSignature?)? {
        mainBundleHealthCache.withLock { $0 }
    }

    /// 在后台线程异步评估并按进程生命周期单次缓存当前主应用包的运行态签名健康度。
    public static func evaluateMainBundleSigningHealthAsync() async -> (
        health: AppSigningHealth,
        signature: BundleCodeSignature?
    ) {
        if let cached = mainBundleHealthCache.withLock({ $0 }) {
            return cached
        }
        let bundleURL = Bundle.main.bundleURL
        let evaluated = await Task.detached(priority: .utility) {
            BundleSignatureVerifier().evaluateSigningHealth(at: bundleURL)
        }.value
        return mainBundleHealthCache.withLock { state in
            if let existing = state {
                return existing
            }
            state = evaluated
            return evaluated
        }
    }

    /// 评估指定路径应用包的运行态签名健康等级并附带解析出的代码签名身份。
    public func evaluateSigningHealth(
        at bundleURL: URL
    ) -> (health: AppSigningHealth, signature: BundleCodeSignature?) {
        guard isInspectableAppBundle(at: bundleURL) else {
            return (.notAppBundle, nil)
        }
        let signature = inspectSignature(at: bundleURL)
        let health: AppSigningHealth = (signature?.isTCCPersistent == true)
            ? .fixedCertificate
            : .adHocOrUnstable
        return (health, signature)
    }

    /// 读取并解析指定 .app 应用包的代码签名身份与叶证书指纹，未签名或无效路径返回 nil。
    public func inspectSignature(at bundleURL: URL) -> BundleCodeSignature? {
        guard isInspectableAppBundle(at: bundleURL) else {
            return nil
        }
        let fileManager = FileManager.default
        let tempDir = fileManager.temporaryDirectory
            .appendingPathComponent("\(AppConstants.updateCodesignCertTempDirPrefix)\(UUID().uuidString)", isDirectory: true)
        do {
            try fileManager.createDirectory(at: tempDir, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        defer { try? fileManager.removeItem(at: tempDir) }
        let certPrefix = tempDir.appendingPathComponent(AppConstants.updateCodesignCertFilePrefix).path
        let arguments = [
            AppConstants.updateCodesignDisplayFlag,
            AppConstants.updateCodesignVerboseFlag,
            "\(AppConstants.updateCodesignExtractCertsPrefix)\(certPrefix)",
            bundleURL.path,
        ]
        guard let result = runCodesign(arguments: arguments, captureStream: .stderr),
              result.terminationStatus == 0 else {
            return nil
        }
        let leafSHA1 = computeLeafCertificateSHA1(in: tempDir)
        let designatedRequirement = inspectDesignatedRequirement(at: bundleURL)
        return BundleCodeSignature.parse(
            codesignVerboseOutput: result.output,
            leafCertificateSHA1: leafSHA1,
            designatedRequirement: designatedRequirement
        )
    }

    /// 始终先对候选新版本包执行 Inside-Out 严格签名校验，并在当前包绑定固定证书时强制校验证书一致性与防降级。
    public func verifyUpgradeCompatibility(
        currentBundleURL: URL,
        candidateBundleURL: URL
    ) throws {
        try verifyStrictSignature(at: candidateBundleURL)
        guard let currentSignature = inspectSignature(at: currentBundleURL),
              currentSignature.hasFixedCertificate else {
            return
        }
        guard let candidateSignature = inspectSignature(at: candidateBundleURL),
              !candidateSignature.hasCDHashDesignatedRequirement,
              currentSignature.allowsReplacement(by: candidateSignature) else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorSignatureMismatch)
        }
    }

    /// 遵循 Inside-Out 规则逐项校验外层应用包、主可执行文件及 Frameworks/Helpers 内嵌套 Mach-O 签名完整性。
    public func verifyStrictSignature(at bundleURL: URL) throws {
        guard isInspectableAppBundle(at: bundleURL) else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorSignatureMismatch)
        }
        try runStrictVerify(at: bundleURL)
        let executableURL = bundleURL
            .appendingPathComponent(AppConstants.bundleMacOSRelativePath, isDirectory: true)
            .appendingPathComponent(CoreConstants.updateExecutableName)
        if FileManager.default.fileExists(atPath: executableURL.path) {
            try runStrictVerify(at: executableURL)
        }
        for nestedBinaryURL in collectNestedMachOFiles(in: bundleURL) {
            try runStrictVerify(at: nestedBinaryURL)
        }
    }

    /// 对单个目标路径执行 /usr/bin/codesign --verify --strict 严格签名核验。
    private func runStrictVerify(at targetURL: URL) throws {
        let arguments = [
            AppConstants.updateCodesignVerifyFlag,
            AppConstants.updateCodesignStrictFlag,
            targetURL.path,
        ]
        guard let result = runCodesign(arguments: arguments, captureStream: .none),
              result.terminationStatus == 0 else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorSignatureMismatch)
        }
    }

    /// 递归收集 Contents/Frameworks 与 Contents/Helpers 下全部合法 Mach-O 动态库与可执行文件路径。
    private func collectNestedMachOFiles(in bundleURL: URL) -> [URL] {
        let fileManager = FileManager.default
        let relativeDirs = [
            AppConstants.bundleFrameworksRelativePath,
            AppConstants.bundleHelpersRelativePath,
        ]
        var collected: [URL] = []
        for relativeDir in relativeDirs {
            let dirURL = bundleURL.appendingPathComponent(relativeDir, isDirectory: true)
            guard fileManager.fileExists(atPath: dirURL.path),
                  let enumerator = fileManager.enumerator(
                      at: dirURL,
                      includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                      options: [.skipsHiddenFiles]
                  ) else {
                continue
            }
            for case let itemURL as URL in enumerator where isVerifiableNestedMachO(at: itemURL, fileManager: fileManager) {
                collected.append(itemURL)
            }
        }
        return collected
    }

    /// 判断单个候选嵌套文件是否为非目录、非符号链接且具备 Mach-O 魔数的动态库或可执行文件。
    private func isVerifiableNestedMachO(at fileURL: URL, fileManager: FileManager) -> Bool {
        guard let values = try? fileURL.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
              values.isDirectory != true,
              values.isSymbolicLink != true else {
            return false
        }
        let isLibrary = AppConstants.nestedLibraryExtensions.contains(fileURL.pathExtension.lowercased())
        let isExecutable = fileManager.isExecutableFile(atPath: fileURL.path)
        guard isLibrary || isExecutable else {
            return false
        }
        return isMachOFile(at: fileURL)
    }

    /// 读取文件前 4 字节魔数判断目标文件是否为合法 Mach-O 或 FAT 通用二进制文件。
    private func isMachOFile(at fileURL: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else {
            return false
        }
        defer { try? handle.close() }
        guard let header = try? handle.read(upToCount: AppConstants.machOMagicHeaderByteCount),
              header.count == AppConstants.machOMagicHeaderByteCount else {
            return false
        }
        return AppConstants.machOMagicHeaders.contains(header)
    }

    /// 读取指定应用包内嵌的 designated requirement 表达式，无内嵌需求或失败时返回 nil。
    private func inspectDesignatedRequirement(at bundleURL: URL) -> String? {
        let arguments = [
            AppConstants.updateCodesignRequirementDisplayFlag,
            AppConstants.updateCodesignRequirementFlag,
            AppConstants.updateCodesignStdoutTarget,
            bundleURL.path,
        ]
        guard let result = runCodesign(arguments: arguments, captureStream: .stdout),
              result.terminationStatus == 0 else {
            return nil
        }
        return BundleCodeSignature.parseDesignatedRequirement(from: result.output)
    }

    /// 对导出的首张 DER 编码叶证书文件计算 40 位小写十六进制 SHA-1 指纹。
    private func computeLeafCertificateSHA1(in directory: URL) -> String? {
        let leafURL = directory.appendingPathComponent(AppConstants.updateCodesignLeafCertFileName)
        guard let data = try? Data(contentsOf: leafURL), !data.isEmpty else {
            return nil
        }
        let digest = Insecure.SHA1.hash(data: data)
        return digest.map { String(format: AppConstants.updateSHA1ByteHexFormat, $0) }.joined()
    }

    /// 校验目标路径是否为磁盘上存在的 .app 应用包目录。
    private func isInspectableAppBundle(at bundleURL: URL) -> Bool {
        bundleURL.pathExtension.lowercased() == AppConstants.appBundleExtension
            && FileManager.default.fileExists(atPath: bundleURL.path)
    }

    /// 同步执行系统 /usr/bin/codesign 子进程并按需安全读取单个输出管道内容。
    private func runCodesign(
        arguments: [String],
        captureStream: CodesignOutputStream
    ) -> CodesignProcessResult? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: AppConstants.updateCodesignExecutablePath)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        let pipe = configureOutputPipes(for: process, captureStream: captureStream)
        do {
            try process.run()
        } catch {
            return nil
        }
        let outputData = pipe?.fileHandleForReading.readDataToEndOfFile() ?? Data()
        process.waitUntilExit()
        let outputText = String(data: outputData, encoding: .utf8) ?? ""
        return CodesignProcessResult(terminationStatus: process.terminationStatus, output: outputText)
    }

    /// 按需为 codesign 子进程挂载标准输出或标准错误管道并将其余流重定向至空设备。
    private func configureOutputPipes(
        for process: Process,
        captureStream: CodesignOutputStream
    ) -> Pipe? {
        switch captureStream {
        case .none:
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            return nil
        case .stdout:
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            return pipe
        case .stderr:
            let pipe = Pipe()
            process.standardOutput = FileHandle.nullDevice
            process.standardError = pipe
            return pipe
        }
    }
}

/// 标识执行 codesign 子进程时需要捕获的标准输出流类型。
private enum CodesignOutputStream {
    case none
    case stdout
    case stderr
}

/// 封装单次 codesign 子进程退出码与捕获文本输出的内部结果值类型。
private struct CodesignProcessResult {
    let terminationStatus: Int32
    let output: String
}
