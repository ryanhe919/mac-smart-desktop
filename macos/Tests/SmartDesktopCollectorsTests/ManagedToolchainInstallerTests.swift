// 离网全覆盖验证 ManagedToolchainInstaller 的域名白名单、SHA-256 验签、五件套校验、原子切换与磁盘回收。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 记录离网下载回调调用次数的线程安全计数器。
private final class DownloadCallCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    /// 递增一次下载回调调用计数。
    func increment() {
        lock.withLock { count += 1 }
    }

    /// 返回当前累计的下载回调调用次数。
    func value() -> Int {
        lock.withLock { count }
    }
}

/// 覆盖托管 Rust 工具链离网安装、验签回滚、原子软链切换、版本回收与磁盘统计的测试套件。
@Suite
struct ManagedToolchainInstallerTests {
    /// 验证下载白名单仅放行官方受信任 HTTPS 域名，拦截 HTTP 与非白名单域名且不创建暂存目录。
    @Test
    func rejectsUntrustedHostsAndHTTPDownloadURLs() async throws {
        let rootDir = try makeStage2TempRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let trustedURLs = [
            "\(CollectorsTestConstants.stage2TrustedReleaseBaseURL)\(CollectorsTestConstants.stage2ArchiveNameV1)",
            CollectorsTestConstants.stage2TrustedObjectURL,
            CollectorsTestConstants.stage2TrustedReleaseAssetURL,
            CollectorsTestConstants.stage2TrustedGHReleasesURL,
        ]
        for raw in trustedURLs {
            let url = try #require(URL(string: raw))
            #expect(ManagedToolchainInstaller.isTrustedDownloadURL(url))
        }

        let untrustedURLs = [
            CollectorsTestConstants.stage2HTTPDowngradeURL,
            CollectorsTestConstants.stage2UntrustedHostURL,
            CollectorsTestConstants.stage2SpoofedHostURL,
            CollectorsTestConstants.stage2FileSchemeURL,
        ]
        let baseDir = rootDir.appendingPathComponent("toolchain-base", isDirectory: true)
        let counter = DownloadCallCounter()
        let installer = ManagedToolchainInstaller(
            toolchainBaseDirectoryURL: baseDir,
            downloadHandler: { _, _ in counter.increment() }
        )
        for raw in untrustedURLs {
            let url = try #require(URL(string: raw))
            #expect(!ManagedToolchainInstaller.isTrustedDownloadURL(url))
            let spec = ManagedToolchainReleaseSpec(
                version: CollectorsTestConstants.stage2ManagedVersionV1,
                architecture: CollectorsTestConstants.stage2ManagedArchArm64,
                downloadURL: url,
                expectedSHA256: CollectorsTestConstants.stage2WrongSHA256
            )
            await assertInstallFails(installer: installer, spec: spec, expectedCode: .actionForbidden)
        }
        #expect(counter.value() == 0)
        #expect(stagingEntries(in: baseDir).isEmpty)
    }

    /// 验证归档 SHA-256 与预期不符时立即抛出 pluginAuditFailed 并彻底删除 .staging-* 暂存目录。
    @Test
    func rejectsMismatchedSHA256AndDeletesStagingDirectory() async throws {
        let rootDir = try makeStage2TempRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let sourceBundle = try seedPortableToolchainBundle(
            at: rootDir.appendingPathComponent("src-v1", isDirectory: true)
        )
        let archiveURL = rootDir.appendingPathComponent(CollectorsTestConstants.stage2ArchiveNameV1)
        let actualHash = try await createOfflineTarGzArchive(from: sourceBundle, archiveURL: archiveURL)
        #expect(actualHash != CollectorsTestConstants.stage2WrongSHA256)

        let baseDir = rootDir.appendingPathComponent("toolchain-base", isDirectory: true)
        let installer = makeOfflineInstaller(baseDir: baseDir, archiveURL: archiveURL)
        let spec = try makeTrustedReleaseSpec(
            version: CollectorsTestConstants.stage2ManagedVersionV1,
            archiveName: CollectorsTestConstants.stage2ArchiveNameV1,
            sha256: CollectorsTestConstants.stage2WrongSHA256
        )
        await assertInstallFails(installer: installer, spec: spec, expectedCode: .pluginAuditFailed)
        #expect(stagingEntries(in: baseDir).isEmpty)
        let currentLink = baseDir.appendingPathComponent(CollectorsConstants.managedToolchainCurrentSymlinkName)
        #expect(!FileManager.default.fileExists(atPath: currentLink.path))
    }

    /// 验证解压产物缺少便携五件套必需组件时中止安装并清理全部暂存文件。
    @Test
    func rejectsArchiveMissingPortableBundleAndDeletesStagingDirectory() async throws {
        let rootDir = try makeStage2TempRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let brokenBundle = try seedPortableToolchainBundle(
            at: rootDir.appendingPathComponent("src-broken", isDirectory: true),
            omitting: .linker
        )
        let archiveURL = rootDir.appendingPathComponent(CollectorsTestConstants.stage2ArchiveNameBroken)
        let validHash = try await createOfflineTarGzArchive(from: brokenBundle, archiveURL: archiveURL)

        let baseDir = rootDir.appendingPathComponent("toolchain-base", isDirectory: true)
        let installer = makeOfflineInstaller(baseDir: baseDir, archiveURL: archiveURL)
        let spec = try makeTrustedReleaseSpec(
            version: CollectorsTestConstants.stage2ManagedVersionV1,
            archiveName: CollectorsTestConstants.stage2ArchiveNameBroken,
            sha256: validHash
        )
        await assertInstallFails(installer: installer, spec: spec, expectedCode: .actionFailed)
        #expect(stagingEntries(in: baseDir).isEmpty)
        let currentLink = baseDir.appendingPathComponent(CollectorsConstants.managedToolchainCurrentSymlinkName)
        #expect(!FileManager.default.fileExists(atPath: currentLink.path))
    }

    /// 验证离网 .tar.gz 归档正常验签解压、通过五件套核验并在升级时原子切换 current 符号链接。
    @Test
    func installsTarGzAndAtomicallySwitchesCurrentSymlink() async throws {
        let rootDir = try makeStage2TempRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let bundleV1 = try seedPortableToolchainBundle(at: rootDir.appendingPathComponent("pkg-v1", isDirectory: true))
        let archiveV1 = rootDir.appendingPathComponent(CollectorsTestConstants.stage2ArchiveNameV1)
        let shaV1 = try await createOfflineTarGzArchive(from: bundleV1, archiveURL: archiveV1)

        let bundleV2 = try seedPortableToolchainBundle(at: rootDir.appendingPathComponent("pkg-v2", isDirectory: true))
        let archiveV2 = rootDir.appendingPathComponent(CollectorsTestConstants.stage2ArchiveNameV2)
        let shaV2 = try await createOfflineTarGzArchive(from: bundleV2, archiveURL: archiveV2)

        let baseDir = rootDir.appendingPathComponent("toolchain-base", isDirectory: true)
        let installerV1 = makeOfflineInstaller(baseDir: baseDir, archiveURL: archiveV1)
        let resultV1 = try await installerV1.install(
            spec: makeTrustedReleaseSpec(
                version: CollectorsTestConstants.stage2ManagedVersionV1,
                archiveName: CollectorsTestConstants.stage2ArchiveNameV1,
                sha256: shaV1
            )
        )
        let targetV1 = try FileManager.default.destinationOfSymbolicLink(atPath: resultV1.currentSymlinkURL.path)
        #expect(targetV1 == "rust-\(CollectorsTestConstants.stage2ManagedVersionV1)-\(CollectorsTestConstants.stage2ManagedArchArm64)")
        #expect(RustToolchainDetector.validatePortableBundle(at: resultV1.currentSymlinkURL) != nil)
        #expect(stagingEntries(in: baseDir).isEmpty)

        let installerV2 = makeOfflineInstaller(baseDir: baseDir, archiveURL: archiveV2)
        let resultV2 = try await installerV2.install(
            spec: makeTrustedReleaseSpec(
                version: CollectorsTestConstants.stage2ManagedVersionV2,
                archiveName: CollectorsTestConstants.stage2ArchiveNameV2,
                sha256: shaV2
            )
        )
        let targetV2 = try FileManager.default.destinationOfSymbolicLink(atPath: resultV2.currentSymlinkURL.path)
        #expect(targetV2 == "rust-\(CollectorsTestConstants.stage2ManagedVersionV2)-\(CollectorsTestConstants.stage2ManagedArchArm64)")
        #expect(RustToolchainDetector.validatePortableBundle(at: resultV2.currentSymlinkURL) != nil)
        #expect(!FileManager.default.fileExists(atPath: resultV1.installedDirectoryURL.path))
        #expect(stagingEntries(in: baseDir).isEmpty)
    }

    /// 验证 pruneOldToolchains(keepLatestCount: 1) 始终保护 current 指向的活跃版本并删除其余旧版与残余目录。
    @Test
    func pruneOldToolchainsProtectsActiveVersionAndRemovesStaleVersions() async throws {
        let rootDir = try makeStage2TempRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let baseDir = rootDir.appendingPathComponent("toolchain-base", isDirectory: true)
        try FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)

        let v1Dir = try createTimedVersionDir(
            in: baseDir,
            version: CollectorsTestConstants.stage2ManagedVersionV1,
            dateOffset: CollectorsTestConstants.stage2PruneOldestDateOffset
        )
        let v2Dir = try createTimedVersionDir(
            in: baseDir,
            version: CollectorsTestConstants.stage2ManagedVersionV2,
            dateOffset: CollectorsTestConstants.stage2PruneMiddleDateOffset
        )
        let v3Dir = try createTimedVersionDir(
            in: baseDir,
            version: CollectorsTestConstants.stage2ManagedVersionV3,
            dateOffset: CollectorsTestConstants.stage2PruneNewestDateOffset
        )
        let orphanStaging = baseDir.appendingPathComponent(
            CollectorsTestConstants.stage2PruneOrphanStagingName,
            isDirectory: true
        )
        let orphanBackup = baseDir.appendingPathComponent(
            CollectorsTestConstants.stage2PruneOrphanBackupName,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: orphanStaging, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: orphanBackup, withIntermediateDirectories: true)

        let currentLink = baseDir.appendingPathComponent(CollectorsConstants.managedToolchainCurrentSymlinkName)
        try FileManager.default.createSymbolicLink(atPath: currentLink.path, withDestinationPath: v1Dir.lastPathComponent)

        let installer = ManagedToolchainInstaller(toolchainBaseDirectoryURL: baseDir)
        let removed = try await installer.pruneOldToolchains(keepLatestCount: 1)
        #expect(removed == 4)
        #expect(FileManager.default.fileExists(atPath: v1Dir.path))
        #expect(!FileManager.default.fileExists(atPath: v2Dir.path))
        #expect(!FileManager.default.fileExists(atPath: v3Dir.path))
        #expect(!FileManager.default.fileExists(atPath: orphanStaging.path))
        #expect(!FileManager.default.fileExists(atPath: orphanBackup.path))
    }

    /// 验证 managedDiskUsageBytes 准确统计常规文件字节且不重复计算 current 软链，cleanManagedToolchain 彻底清空。
    @Test
    func diskUsageExcludesSymlinkDoubleCountAndCleanRemovesEverything() async throws {
        let rootDir = try makeStage2TempRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let bundleDir = try seedPortableToolchainBundle(at: rootDir.appendingPathComponent("pkg-disk", isDirectory: true))
        let archiveURL = rootDir.appendingPathComponent(CollectorsTestConstants.stage2ArchiveNameV1)
        let sha = try await createOfflineTarGzArchive(from: bundleDir, archiveURL: archiveURL)

        let baseDir = rootDir.appendingPathComponent("toolchain-base", isDirectory: true)
        let installer = makeOfflineInstaller(baseDir: baseDir, archiveURL: archiveURL)
        let result = try await installer.install(
            spec: makeTrustedReleaseSpec(
                version: CollectorsTestConstants.stage2ManagedVersionV1,
                archiveName: CollectorsTestConstants.stage2ArchiveNameV1,
                sha256: sha
            )
        )

        let cacheDir = baseDir.appendingPathComponent(CollectorsConstants.managedToolchainCargoTargetDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        let cacheFile = cacheDir.appendingPathComponent("cache.bin")
        let cacheData = Data(CollectorsTestConstants.stage2CargoCachePayload.utf8)
        try cacheData.write(to: cacheFile)

        let expectedBytes = regularFileBytes(under: result.installedDirectoryURL) + Int64(cacheData.count)
        let reportedBytes = await installer.managedDiskUsageBytes()
        #expect(reportedBytes == expectedBytes)
        #expect(reportedBytes > 0)

        try await installer.cleanManagedToolchain()
        #expect(await installer.managedDiskUsageBytes() == 0)
        let remaining = try FileManager.default.contentsOfDirectory(atPath: baseDir.path)
        #expect(remaining.isEmpty)
    }

    /// 构造将本地测试归档文件复制到目标路径的离网 ManagedToolchainInstaller 实例。
    private func makeOfflineInstaller(baseDir: URL, archiveURL: URL) -> ManagedToolchainInstaller {
        ManagedToolchainInstaller(
            toolchainBaseDirectoryURL: baseDir,
            downloadHandler: { _, destinationURL in
                try FileManager.default.copyItem(at: archiveURL, to: destinationURL)
            }
        )
    }

    /// 构造指向官方受信任 GitHub Releases 域名的托管工具链发布规格。
    private func makeTrustedReleaseSpec(
        version: String,
        archiveName: String,
        sha256: String
    ) throws -> ManagedToolchainReleaseSpec {
        let url = try #require(URL(string: "\(CollectorsTestConstants.stage2TrustedReleaseBaseURL)\(archiveName)"))
        return ManagedToolchainReleaseSpec(
            version: version,
            architecture: CollectorsTestConstants.stage2ManagedArchArm64,
            downloadURL: url,
            expectedSHA256: sha256
        )
    }

    /// 断言调用 install 抛出指定领域错误码的 SmartDesktopError。
    private func assertInstallFails(
        installer: ManagedToolchainInstaller,
        spec: ManagedToolchainReleaseSpec,
        expectedCode: BridgeErrorCode
    ) async {
        do {
            _ = try await installer.install(spec: spec)
            Issue.record("Expected install to fail with \(expectedCode)")
        } catch let error as SmartDesktopError {
            #expect(error.code == expectedCode)
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
    }

    /// 列出指定托管根目录下所有残余的 .staging-* 暂存目录条目。
    private func stagingEntries(in baseDir: URL) -> [String] {
        let entries = (try? FileManager.default.contentsOfDirectory(atPath: baseDir.path)) ?? []
        return entries.filter { $0.hasPrefix(CollectorsConstants.managedToolchainStagingDirPrefix) }
    }

    /// 创建指定版本号与修改时间偏移的模拟托管工具链版本目录。
    private func createTimedVersionDir(in baseDir: URL, version: String, dateOffset: TimeInterval) throws -> URL {
        let dirName = "\(CollectorsConstants.managedToolchainVersionDirPrefix)\(version)-\(CollectorsTestConstants.stage2ManagedArchArm64)"
        let dirURL = baseDir.appendingPathComponent(dirName, isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        let modDate = Date().addingTimeInterval(dateOffset)
        try FileManager.default.setAttributes([.modificationDate: modDate], ofItemAtPath: dirURL.path)
        return dirURL
    }

    /// 递归计算单个真实目录下全部常规文件的字节大小总和供磁盘用量断言比对。
    private func regularFileBytes(under directoryURL: URL) -> Int64 {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        guard let enumerator = FileManager.default.enumerator(
            at: directoryURL,
            includingPropertiesForKeys: keys,
            options: []
        ) else {
            return 0
        }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isSymbolicLink != true,
                  values.isRegularFile == true,
                  let size = values.fileSize else {
                continue
            }
            total += Int64(size)
        }
        return total
    }
}
