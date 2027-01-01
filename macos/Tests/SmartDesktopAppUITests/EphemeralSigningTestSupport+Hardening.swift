// 扩展 EphemeralSigningSandbox 以支持 Inside-Out 嵌套文件构造、cdhash 退化需求签名与单文件篡改操作。
import Foundation
import SmartDesktopCore
@testable import SmartDesktopApp

/// 扩展临时实机代码签名沙箱以构造嵌套非 Mach-O、符号链接、未签名 Mach-O 与退化需求测试包。
extension EphemeralSigningSandbox {
    /// 使用固定自签名证书签署应用包并嵌入含 cdhash 的指定代码需求，模拟需求退化候选包。
    func signWithFixedCertCDHashRequirement(appURL: URL, leafSHA1: String) throws {
        let degradedRequirement = String(
            format: AppUITestConstants.sigHardeningCDHashDesignatedReqFormat,
            CoreConstants.updateBundleIdentifier
        )
        try Self.runTool(
            executablePath: AppConstants.updateCodesignExecutablePath,
            arguments: [
                AppUITestConstants.sigVerifierCodesignForceFlag,
                AppConstants.updateCodesignDeepFlag,
                AppUITestConstants.sigVerifierCodesignKeychainFlag,
                keychainURL.path,
                AppUITestConstants.sigVerifierCodesignRequirementsFlag,
                degradedRequirement,
                AppUITestConstants.sigVerifierCodesignSignFlag,
                leafSHA1.uppercased(),
                appURL.path,
            ]
        )
    }

    /// 仅签署主程序与外层应用包而不附加 --deep，配合 Inside-Out 逐项签名模拟真实发布流程。
    func signOuterBundleWithoutDeep(appURL: URL, leafSHA1: String) throws {
        let mainExecutable = appURL
            .appendingPathComponent(AppConstants.bundleMacOSRelativePath, isDirectory: true)
            .appendingPathComponent(CoreConstants.updateExecutableName)
        try signSingleBinary(at: mainExecutable, leafSHA1: leafSHA1)
        let requirement = String(
            format: AppUITestConstants.sigVerifierDesignatedReqFormat,
            CoreConstants.updateBundleIdentifier,
            leafSHA1
        )
        try Self.runTool(
            executablePath: AppConstants.updateCodesignExecutablePath,
            arguments: [
                AppUITestConstants.sigVerifierCodesignForceFlag,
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

    /// 使用隔离钥匙串中的固定自签名证书单独签署单个嵌套文件或 Mach-O 二进制。
    func signSingleBinary(at binaryURL: URL, leafSHA1: String) throws {
        try Self.runTool(
            executablePath: AppConstants.updateCodesignExecutablePath,
            arguments: [
                AppUITestConstants.sigVerifierCodesignForceFlag,
                AppUITestConstants.sigVerifierCodesignKeychainFlag,
                keychainURL.path,
                AppUITestConstants.sigVerifierCodesignSignFlag,
                leafSHA1.uppercased(),
                binaryURL.path,
            ]
        )
    }

    /// 移除指定嵌套 Mach-O 二进制文件的既有代码签名以模拟未签名辅助程序。
    func removeSignature(at binaryURL: URL) throws {
        try Self.runTool(
            executablePath: AppConstants.updateCodesignExecutablePath,
            arguments: [
                AppUITestConstants.sigHardeningCodesignRemoveFlag,
                binaryURL.path,
            ]
        )
    }

    /// 在 Contents/Helpers/rust-toolchain/bin 下写入合法非 Mach-O 数据文件与符号链接并返回数据文件列表。
    func populateNestedHelperNonMachOAndSymlink(in appURL: URL) throws -> [URL] {
        let binDir = appURL.appendingPathComponent(
            AppUITestConstants.sigHardeningRustToolchainRelPath,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        let jsonURL = binDir.appendingPathComponent(AppUITestConstants.sigHardeningJSONFileName)
        let rlibURL = binDir.appendingPathComponent(AppUITestConstants.sigHardeningRlibFileName)
        let symlinkURL = binDir.appendingPathComponent(AppUITestConstants.sigHardeningSymlinkFileName)
        try Data(AppUITestConstants.sigHardeningJSONPayload.utf8).write(to: jsonURL)
        try Data(AppUITestConstants.sigHardeningRlibPayload.utf8).write(to: rlibURL)
        try FileManager.default.createSymbolicLink(
            atPath: symlinkURL.path,
            withDestinationPath: AppUITestConstants.sigHardeningJSONFileName
        )
        return [jsonURL, rlibURL]
    }

    /// 复制系统标准 Mach-O 可执行文件至嵌套 Helpers 工具链目录并赋予可执行权限。
    func installNestedMachOBinary(in appURL: URL, fileName: String) throws -> URL {
        let binDir = appURL.appendingPathComponent(
            AppUITestConstants.sigHardeningRustToolchainRelPath,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        let destURL = binDir.appendingPathComponent(fileName)
        try FileManager.default.copyItem(
            at: URL(fileURLWithPath: AppUITestConstants.sigHardeningSystemTruePath),
            to: destURL
        )
        try FileManager.default.setAttributes(
            [.posixPermissions: AppUITestConstants.updateExecutablePermissions],
            ofItemAtPath: destURL.path
        )
        return destURL
    }

    /// 向指定文件末尾追加测试字节以破坏既有代码签名完整性。
    func tamperFile(at fileURL: URL) throws {
        var data = try Data(contentsOf: fileURL)
        data.append(Data(AppUITestConstants.sigVerifierTamperAppendText.utf8))
        try data.write(to: fileURL)
    }
}
