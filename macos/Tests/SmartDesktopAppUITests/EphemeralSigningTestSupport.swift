// 提供隔离临时目录、独立临时钥匙串及无损搜索列表挂载还原的实机代码签名测试沙箱。
import Foundation
import SmartDesktopCore
@testable import SmartDesktopApp

/// 在受控临时目录内维护独立钥匙串、临时自签名证书与应用包的实机签名测试沙箱。
struct EphemeralSigningSandbox {
    let rootURL: URL
    let keychainURL: URL
    private let originalKeychains: [String]

    /// 创建独立临时根目录、初始化解锁状态的临时钥匙串并无损挂载到用户搜索列表。
    init() throws {
        let existingKeychains = try Self.readUserKeychains()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.sigVerifierTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let keychain = root.appendingPathComponent(AppUITestConstants.sigVerifierKeychainFileName)
        do {
            try Self.prepareEphemeralKeychain(at: keychain, originalKeychains: existingKeychains)
        } catch {
            Self.restoreAndDeleteKeychain(at: keychain, originalKeychains: existingKeychains, rootURL: root)
            throw error
        }
        rootURL = root
        keychainURL = keychain
        originalKeychains = existingKeychains
    }

    /// 严格恢复用户原有钥匙串搜索列表、删除临时钥匙串并递归清理全部临时测试目录。
    func cleanup() {
        Self.restoreAndDeleteKeychain(
            at: keychainURL,
            originalKeychains: originalKeychains,
            rootURL: rootURL
        )
    }

    /// 使用系统 OpenSSL 生成临时自签名代码签名证书、导入隔离钥匙串并返回 40 位小写 SHA-1 指纹。
    func provisionSelfSignedCertificate(commonName: String, filePrefix: String) throws -> String {
        let cfgURL = rootURL.appendingPathComponent("\(filePrefix)\(AppUITestConstants.sigVerifierConfigExt)")
        let keyURL = rootURL.appendingPathComponent("\(filePrefix)\(AppUITestConstants.sigVerifierKeyExt)")
        let pemURL = rootURL.appendingPathComponent("\(filePrefix)\(AppUITestConstants.sigVerifierPemExt)")
        let p12URL = rootURL.appendingPathComponent("\(filePrefix)\(AppUITestConstants.sigVerifierP12Ext)")
        let configText = String(format: AppUITestConstants.sigVerifierOpenSSLConfigTemplate, commonName)
        try Data(configText.utf8).write(to: cfgURL)

        try Self.runTool(
            executablePath: AppUITestConstants.sigVerifierOpenSSLPath,
            arguments: [
                AppUITestConstants.sigVerifierOpenSSLReqCmd,
                AppUITestConstants.sigVerifierOpenSSLX509Flag,
                AppUITestConstants.sigVerifierOpenSSLNewKeyFlag,
                AppUITestConstants.sigVerifierOpenSSLRSA2048Spec,
                AppUITestConstants.sigVerifierOpenSSLNodesFlag,
                AppUITestConstants.sigVerifierOpenSSLConfigFlag,
                cfgURL.path,
                AppUITestConstants.sigVerifierOpenSSLKeyOutFlag,
                keyURL.path,
                AppUITestConstants.sigVerifierOpenSSLOutFlag,
                pemURL.path,
                AppUITestConstants.sigVerifierOpenSSLDaysFlag,
                AppUITestConstants.sigVerifierOpenSSLDaysValue,
            ]
        )
        try exportAndImportIdentity(keyURL: keyURL, pemURL: pemURL, p12URL: p12URL, commonName: commonName)
        return try queryCertificateSHA1(commonName: commonName)
    }

    /// 在指定子目录中构造包含 Info.plist 与可执行脚本的临时 SmartDesktop.app 应用包。
    func createAppBundle(inSubdirectory dirName: String, version: String, scriptBody: String) throws -> URL {
        let parentDir = rootURL.appendingPathComponent(dirName, isDirectory: true)
        let appURL = parentDir.appendingPathComponent(AppUITestConstants.updateValidAppName, isDirectory: true)
        let contentsDir = appURL.appendingPathComponent(AppUITestConstants.updateBundleContentsDir, isDirectory: true)
        let macOSDir = contentsDir.appendingPathComponent(AppUITestConstants.updateBundleMacOSDir, isDirectory: true)
        try FileManager.default.createDirectory(at: macOSDir, withIntermediateDirectories: true)

        let infoPlist: [String: Any] = [
            AppConstants.infoPlistBundleIdentifierKey: CoreConstants.updateBundleIdentifier,
            AppConstants.infoPlistShortVersionKey: version,
            AppUITestConstants.sigVerifierInfoPlistExecutableKey: CoreConstants.updateExecutableName,
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: infoPlist, format: .xml, options: 0)
        try plistData.write(to: contentsDir.appendingPathComponent(AppUITestConstants.updateBundleInfoPlistFile))

        let executableURL = macOSDir.appendingPathComponent(CoreConstants.updateExecutableName)
        try Data(scriptBody.utf8).write(to: executableURL)
        try FileManager.default.setAttributes(
            [.posixPermissions: AppUITestConstants.updateExecutablePermissions],
            ofItemAtPath: executableURL.path
        )
        return appURL
    }

    /// 创建指定版本内容的临时应用包并立即使用隔离钥匙串内的固定自签名证书完成深度签名。
    func createSignedFixedAppBundle(
        inSubdirectory dirName: String,
        version: String,
        scriptBody: String,
        commonName: String,
        leafSHA1: String
    ) throws -> URL {
        let appURL = try createAppBundle(inSubdirectory: dirName, version: version, scriptBody: scriptBody)
        try signWithFixedSelfSignedCertificate(appURL: appURL, commonName: commonName, leafSHA1: leafSHA1)
        return appURL
    }

    /// 使用临时 ad-hoc 身份对指定测试应用包执行深度代码签名。
    func signAdHoc(appURL: URL) throws {
        try Self.runTool(
            executablePath: AppConstants.updateCodesignExecutablePath,
            arguments: [
                AppUITestConstants.sigVerifierCodesignForceFlag,
                AppConstants.updateCodesignDeepFlag,
                AppUITestConstants.sigVerifierCodesignSignFlag,
                AppUITestConstants.sigVerifierAdHocSignTarget,
                appURL.path,
            ]
        )
    }

    /// 使用隔离钥匙串内的固定自签名证书与叶证书指纹需求对指定应用包执行深度签名。
    func signWithFixedSelfSignedCertificate(appURL: URL, commonName _: String, leafSHA1: String) throws {
        let requirement = String(
            format: AppUITestConstants.sigVerifierDesignatedReqFormat,
            CoreConstants.updateBundleIdentifier,
            leafSHA1
        )
        try Self.runTool(
            executablePath: AppConstants.updateCodesignExecutablePath,
            arguments: [
                AppUITestConstants.sigVerifierCodesignForceFlag,
                AppConstants.updateCodesignDeepFlag,
                AppUITestConstants.sigVerifierCodesignKeychainFlag,
                keychainURL.path,
                AppUITestConstants.sigVerifierCodesignRequirementsFlag,
                requirement,
                AppUITestConstants.sigVerifierCodesignSignFlag,
                leafSHA1.uppercased(),
                appURL.path,
            ]
        )
    }

    /// 使用系统 ditto 将已签名临时应用包打包为保留签名结构的分发 .zip 压缩包。
    func zipAppBundle(_ appURL: URL) throws -> URL {
        let zipURL = appURL.deletingLastPathComponent()
            .appendingPathComponent(AppUITestConstants.updateZipArchiveFileName)
        try Self.runTool(
            executablePath: AppConstants.updateDittoExecutablePath,
            arguments: [
                AppUITestConstants.updateDittoCreateFlag,
                AppUITestConstants.updateDittoPKZipFlag,
                AppUITestConstants.updateDittoKeepParentFlag,
                appURL.path,
                zipURL.path,
            ]
        )
        return zipURL
    }

    /// 签名后向应用包主可执行文件追加额外字节以模拟产物遭篡改破坏完整性的场景。
    func tamperSignedAppBundle(_ appURL: URL) throws {
        let executableURL = appURL
            .appendingPathComponent(AppConstants.bundleMacOSRelativePath, isDirectory: true)
            .appendingPathComponent(CoreConstants.updateExecutableName)
        var data = try Data(contentsOf: executableURL)
        data.append(Data(AppUITestConstants.sigVerifierTamperAppendText.utf8))
        try data.write(to: executableURL)
    }

    /// 将临时密钥与 PEM 打包为 PKCS#12 并导入隔离钥匙串，同时配置免交互分区权限。
    private func exportAndImportIdentity(keyURL: URL, pemURL: URL, p12URL: URL, commonName: String) throws {
        try Self.runTool(
            executablePath: AppUITestConstants.sigVerifierOpenSSLPath,
            arguments: [
                AppUITestConstants.sigVerifierOpenSSLPkcs12Cmd,
                AppUITestConstants.sigVerifierOpenSSLExportFlag,
                AppUITestConstants.sigVerifierOpenSSLOutFlag,
                p12URL.path,
                AppUITestConstants.sigVerifierOpenSSLInKeyFlag,
                keyURL.path,
                AppUITestConstants.sigVerifierOpenSSLInFlag,
                pemURL.path,
                AppUITestConstants.sigVerifierOpenSSLNameFlag,
                commonName,
                AppUITestConstants.sigVerifierOpenSSLPassOutFlag,
                "\(AppUITestConstants.sigVerifierOpenSSLPassPrefix)\(AppUITestConstants.sigVerifierKeychainPassword)",
            ]
        )
        try Self.runTool(
            executablePath: AppUITestConstants.sigVerifierSecurityPath,
            arguments: [
                AppUITestConstants.sigVerifierSecurityImportCmd,
                p12URL.path,
                AppUITestConstants.sigVerifierSecurityKeychainFlag,
                keychainURL.path,
                AppUITestConstants.sigVerifierSecurityImportPassFlag,
                AppUITestConstants.sigVerifierKeychainPassword,
                AppUITestConstants.sigVerifierSecurityAllowAppFlag,
                AppConstants.updateCodesignExecutablePath,
                AppUITestConstants.sigVerifierSecurityAllowAppFlag,
                AppUITestConstants.sigVerifierSecurityPath,
            ]
        )
        try Self.runTool(
            executablePath: AppUITestConstants.sigVerifierSecurityPath,
            arguments: [
                AppUITestConstants.sigVerifierSecurityPartitionCmd,
                AppUITestConstants.sigVerifierSecurityPartitionListFlag,
                AppUITestConstants.sigVerifierKeychainPartitionList,
                AppUITestConstants.sigVerifierSecuritySilentFlag,
                AppUITestConstants.sigVerifierSecurityKeychainFlag,
                AppUITestConstants.sigVerifierKeychainPassword,
                keychainURL.path,
            ]
        )
    }

    /// 从隔离钥匙串按 CN 检索证书并提取归一化后的 40 位小写十六进制 SHA-1 指纹。
    private func queryCertificateSHA1(commonName: String) throws -> String {
        let output = try Self.runTool(
            executablePath: AppUITestConstants.sigVerifierSecurityPath,
            arguments: [
                AppUITestConstants.sigVerifierSecurityFindCertCmd,
                AppUITestConstants.sigVerifierSecurityCertNameFlag,
                commonName,
                AppUITestConstants.sigVerifierSecurityPrintSHA1Flag,
                keychainURL.path,
            ]
        )
        for line in output.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix(AppUITestConstants.sigVerifierSHA1LinePrefix) else {
                continue
            }
            let raw = String(trimmed.dropFirst(AppUITestConstants.sigVerifierSHA1LinePrefix.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            if BundleCodeSignature.isValidSHA1Hex(raw) {
                return raw
            }
        }
        throw SmartDesktopError.actionFailed(UpdateSettingsText.errorSignatureMismatch)
    }

    /// 读取并解析当前用户作用域下的既有钥匙串搜索路径列表以供退出时无损恢复。
    private static func readUserKeychains() throws -> [String] {
        let output = try runTool(
            executablePath: AppUITestConstants.sigVerifierSecurityPath,
            arguments: [
                AppUITestConstants.sigVerifierSecurityListCmd,
                AppUITestConstants.sigVerifierSecurityDomainFlag,
                AppUITestConstants.sigVerifierSecurityUserDomain,
            ]
        )
        let quoteSet = CharacterSet(charactersIn: AppUITestConstants.sigVerifierQuoteCharacterSet)
        return output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: quoteSet) }
            .filter { !$0.isEmpty }
    }

    /// 将当前用户作用域下的钥匙串搜索列表精确设置为指定路径数组。
    private static func setUserKeychains(_ keychains: [String]) throws {
        try runTool(
            executablePath: AppUITestConstants.sigVerifierSecurityPath,
            arguments: [
                AppUITestConstants.sigVerifierSecurityListCmd,
                AppUITestConstants.sigVerifierSecurityDomainFlag,
                AppUITestConstants.sigVerifierSecurityUserDomain,
                AppUITestConstants.sigVerifierSecuritySetListFlag,
            ] + keychains
        )
    }

    /// 创建、配置锁定超时、解锁临时钥匙串并将其前置挂载到用户钥匙串搜索列表。
    private static func prepareEphemeralKeychain(at keychainURL: URL, originalKeychains: [String]) throws {
        try runTool(
            executablePath: AppUITestConstants.sigVerifierSecurityPath,
            arguments: [
                AppUITestConstants.sigVerifierSecurityCreateCmd,
                AppUITestConstants.sigVerifierSecurityPassFlag,
                AppUITestConstants.sigVerifierKeychainPassword,
                keychainURL.path,
            ]
        )
        try runTool(
            executablePath: AppUITestConstants.sigVerifierSecurityPath,
            arguments: [
                AppUITestConstants.sigVerifierSecuritySetSettingsCmd,
                AppUITestConstants.sigVerifierSecuritySettingsLockTimeoutFlag,
                AppUITestConstants.sigVerifierKeychainLockTimeoutSeconds,
                keychainURL.path,
            ]
        )
        try runTool(
            executablePath: AppUITestConstants.sigVerifierSecurityPath,
            arguments: [
                AppUITestConstants.sigVerifierSecurityUnlockCmd,
                AppUITestConstants.sigVerifierSecurityPassFlag,
                AppUITestConstants.sigVerifierKeychainPassword,
                keychainURL.path,
            ]
        )
        try setUserKeychains([keychainURL.path] + originalKeychains)
    }

    /// 优先恢复原有用户钥匙串搜索列表，再删除临时钥匙串并移除临时测试目录。
    private static func restoreAndDeleteKeychain(
        at keychainURL: URL,
        originalKeychains: [String],
        rootURL: URL
    ) {
        _ = try? setUserKeychains(originalKeychains)
        _ = try? runTool(
            executablePath: AppUITestConstants.sigVerifierSecurityPath,
            arguments: [
                AppUITestConstants.sigVerifierSecurityDeleteCmd,
                keychainURL.path,
            ]
        )
        try? FileManager.default.removeItem(at: rootURL)
    }

    /// 将子进程标准错误字节解码并截断为便于排查的诊断信息文本。
    private static func formatStderrDiagnostic(_ data: Data) -> String {
        let raw = (String(data: data, encoding: .utf8) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.count > AppUITestConstants.sigVerifierStderrDiagnosticLimit else {
            return raw
        }
        return "\(raw.prefix(AppUITestConstants.sigVerifierStderrDiagnosticLimit))\(AppUITestConstants.sigVerifierDiagnosticEllipsis)"
    }

    /// 同步执行系统外部命令行工具、并行排空标准输出与错误并在非零退出时抛出附带诊断信息的错误。
    @discardableResult
    private static func runTool(executablePath: String, arguments: [String]) throws -> String {
        let process = Process()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        try process.run()

        let stderrResult = PipeReadResult()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            stderrResult.store(stderrPipe.fileHandleForReading.readDataToEndOfFile())
            group.leave()
        }
        let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let detail = formatStderrDiagnostic(stderrResult.load())
            let suffix = detail.isEmpty ? "" : ": \(detail)"
            throw SmartDesktopError.actionFailed(
                "\(executablePath) exited with \(process.terminationStatus)\(suffix)"
            )
        }
        return String(data: stdoutData, encoding: .utf8) ?? ""
    }
}

/// 在子进程执行期间线程安全地保存异步管道读取字节数据的容器。
private final class PipeReadResult: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    /// 保存从子进程管道读取到的完整字节数据。
    func store(_ newData: Data) {
        lock.withLock { data = newData }
    }

    /// 读取已保存的子进程管道完整字节数据。
    func load() -> Data {
        lock.withLock { data }
    }
}
