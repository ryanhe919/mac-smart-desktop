// 基于系统 codesign 工具实现 macOS 应用包代码签名身份提取、深度校验与升级证书一致性核验。
import CryptoKit
import Foundation
import SmartDesktopCore

/// 负责读取运行包与候选更新包的 macOS 代码签名身份并强制校验固定证书升级链一致性。
public struct BundleSignatureVerifier: Sendable {
    /// 初始化默认 macOS 应用包代码签名核验器。
    public init() {}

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

    /// 当当前运行包绑定固定证书时，对候选新版本包执行深度严格签名验证及证书一致性校验。
    public func verifyUpgradeCompatibility(
        currentBundleURL: URL,
        candidateBundleURL: URL
    ) throws {
        guard let currentSignature = inspectSignature(at: currentBundleURL),
              currentSignature.hasFixedCertificate else {
            return
        }
        try verifyDeepStrictSignature(at: candidateBundleURL)
        guard let candidateSignature = inspectSignature(at: candidateBundleURL),
              currentSignature.allowsReplacement(by: candidateSignature) else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorSignatureMismatch)
        }
    }

    /// 调用 /usr/bin/codesign --verify --deep --strict 校验候选应用包完整签名未被篡改。
    private func verifyDeepStrictSignature(at bundleURL: URL) throws {
        let arguments = [
            AppConstants.updateCodesignVerifyFlag,
            AppConstants.updateCodesignDeepFlag,
            AppConstants.updateCodesignStrictFlag,
            bundleURL.path,
        ]
        guard let result = runCodesign(arguments: arguments, captureStream: .none),
              result.terminationStatus == 0 else {
            throw SmartDesktopError.actionFailed(UpdateSettingsText.errorSignatureMismatch)
        }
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
