// 验证阶段三 PathContainmentGuard 路径越界拦截与 SettingsViewModel.formattedByteSize 格式化回归。
import Foundation
import Testing
@testable import SmartDesktopApp

/// 覆盖阶段三公共路径包含守卫与设置页字节大小格式化函数的回归测试套件。
@Suite
struct Phase3AppUIRegressionTests {
    /// 验证 PathContainmentGuard 放行受控嵌套文件并拦截符号链接逃逸、双点穿越与同前缀兄弟目录碰撞。
    @Test
    func pathContainmentGuardBlocksSymlinkTraversalPrefixCollisionAndAllowsNestedFile() throws {
        let fm = FileManager.default
        let tempBase = fm.temporaryDirectory.appendingPathComponent(
            AppUITestConstants.phase3GuardTempPrefix + UUID().uuidString,
            isDirectory: true
        )
        defer { try? fm.removeItem(at: tempBase) }

        let rootDir = tempBase.appendingPathComponent(AppUITestConstants.phase3RootDirName, isDirectory: true)
        let nestedDir = rootDir.appendingPathComponent(AppUITestConstants.phase3NestedSubdirName, isDirectory: true)
        let siblingDir = tempBase.appendingPathComponent(AppUITestConstants.phase3PrefixSiblingDirName, isDirectory: true)
        try fm.createDirectory(at: nestedDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: siblingDir, withIntermediateDirectories: true)

        let validNestedFile = nestedDir.appendingPathComponent(AppUITestConstants.phase3NestedFileName)
        let siblingSecret = siblingDir.appendingPathComponent(AppUITestConstants.phase3SecretFileName)
        let outsideSecret = tempBase.appendingPathComponent(AppUITestConstants.phase3SecretFileName)
        try AppUITestConstants.phase3SamplePayload.write(to: validNestedFile, atomically: true, encoding: .utf8)
        try AppUITestConstants.phase3SamplePayload.write(to: siblingSecret, atomically: true, encoding: .utf8)
        try AppUITestConstants.phase3SamplePayload.write(to: outsideSecret, atomically: true, encoding: .utf8)

        let symlinkEscape = rootDir.appendingPathComponent(AppUITestConstants.phase3SymlinkFileName)
        try fm.createSymbolicLink(atPath: symlinkEscape.path, withDestinationPath: outsideSecret.path)

        let dotDotEscape = rootDir
            .appendingPathComponent("..", isDirectory: true)
            .appendingPathComponent(AppUITestConstants.phase3SecretFileName)

        let resolvedValid = PathContainmentGuard.canonicalURL(of: validNestedFile, inside: rootDir)
        #expect(resolvedValid == validNestedFile.standardizedFileURL.resolvingSymlinksInPath().standardizedFileURL)
        #expect(PathContainmentGuard.isContained(validNestedFile, inside: rootDir))

        #expect(PathContainmentGuard.canonicalURL(of: symlinkEscape, inside: rootDir) == nil)
        #expect(!PathContainmentGuard.isContained(symlinkEscape, inside: rootDir))
        #expect(PathContainmentGuard.canonicalURL(of: dotDotEscape, inside: rootDir) == nil)
        #expect(PathContainmentGuard.canonicalURL(of: siblingSecret, inside: rootDir) == nil)
        #expect(PathContainmentGuard.canonicalURL(of: rootDir, inside: rootDir) == nil)
    }

    /// 验证 SettingsViewModel.formattedByteSize 对负数、零值、KB 与 MB 阈值输出一致紧凑文本。
    @Test
    @MainActor
    func settingsViewModelFormattedByteSizeHandlesBoundariesAccurately() {
        #expect(SettingsViewModel.formattedByteSize(AppUITestConstants.phase3NegativeBytes) == AppUITestConstants.phase3ExpectedMinKBText)
        #expect(SettingsViewModel.formattedByteSize(AppUITestConstants.phase3ZeroBytes) == AppUITestConstants.phase3ExpectedMinKBText)
        #expect(SettingsViewModel.formattedByteSize(AppUITestConstants.phase3SmallBytes) == AppUITestConstants.phase3ExpectedSmallKBText)
        #expect(SettingsViewModel.formattedByteSize(AppUITestConstants.phase3OneMegabyteBytes) == AppUITestConstants.phase3ExpectedOneMBText)
        #expect(SettingsViewModel.formattedByteSize(AppUITestConstants.phase3MultiMegabyteBytes) == AppUITestConstants.phase3ExpectedMultiMBText)
    }
}
