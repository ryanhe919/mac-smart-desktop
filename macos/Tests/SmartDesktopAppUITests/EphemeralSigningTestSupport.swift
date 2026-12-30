// 提供隔离临时目录与独立临时钥匙串的实机代码签名测试沙箱，绝不修改用户默认钥匙串列表。
import Foundation
import SmartDesktopCore
@testable import SmartDesktopApp

/// 在受控临时目录内维护独立钥匙串、临时自签名证书与应用包的实机签名测试沙箱。
struct EphemeralSigningSandbox {
    let rootURL: URL
    let keychainURL: URL

    /// 创建独立临时根目录并在其中初始化解锁状态且隔离的临时测试钥匙串。
    init() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.sigVerifierTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        rootURL = root
        keychainURL = root.appendingPathComponent(AppUITestConstants.sigVerifierKeychainFileName)
        try Self.runTool(
            executablePath: AppUITestConstants.sigVerifierSecurityPath,
            arguments: [
                AppUITestConstants.sigVerifierSecurityCreateCmd,
                AppUITestConstants.sigVerifierSecurityPassFlag,
                AppUITestConstants.sigVerifierKeychainPassword,
                keychainURL.path,
            ]
        )
        try Self.runTool(
            executablePath: AppUITestConstants.sigVerifierSecurityPath,
            arguments: [
                AppUITestConstants.sigVerifierSecurityUnlockCmd,
                AppUITestConstants.sigVerifierSecurityPassFlag,
                AppUITestConstants.sigVerifierKeychainPassword,
                keychainURL.path,
            ]
        )
    }

    /// 删除隔离临时钥匙串并递归清理全部临时证书与应用包测试目录。
    func cleanup() {
        _ = try? Self.runTool(
            executablePath: AppUITestConstants.sigVerifierSecurityPath,
            arguments: [
                AppUITestConstants.sigVerifierSecurityDeleteCmd,
                keychainURL.path,
            ]
        )
        try? FileManager.default.removeItem(at: rootURL)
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
    func signWithFixedSelfSignedCertificate(appURL: URL, commonName: String, leafSHA1: String) throws {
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
                commonName,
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

    /// 同步执行系统外部命令行工具、返回标准输出并在非零退出时抛出错误。
    @discardableResult
    private static func runTool(executablePath: String, arguments: [String]) throws -> String {
        let process = Process()
        let stdoutPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = stdoutPipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw SmartDesktopError.actionFailed("\(executablePath) exited with \(process.terminationStatus)")
        }
        return String(data: data, encoding: .utf8) ?? ""
    }
}
