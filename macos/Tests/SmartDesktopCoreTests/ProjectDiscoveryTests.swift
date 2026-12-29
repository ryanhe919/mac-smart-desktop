// 验证 ProjectDiscovery 对真实本地工作区目录、三类 Git HEAD 格式及缺失回退的扫描逻辑。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖本地工作区项目发现、Git 分支与工作树解析及缺失或空目录种子回退的测试套件。
@Suite
struct ProjectDiscoveryTests {
    /// 验证扫描真实临时工作区正确解析常规分支、游离短哈希、工作树与普通目录并按修改时间倒序排列。
    @Test
    func discoversRealWorkspaceProjectsAndParsesAllGitHeadFormats() throws {
        let workspace = try createSampleWorkspace()
        defer { try? FileManager.default.removeItem(at: workspace) }

        let discovered = ProjectDiscovery.discoverInitialProjects(
            in: workspace,
            fallbackTimestampMs: CoreTestConstants.discoveryFallbackTimestampMs
        )

        #expect(discovered.count == CoreTestConstants.discoveryExpectedProjectCount)
        #expect(discovered.map(\.name) == [
            CoreTestConstants.discoveryNormalRepoName,
            CoreTestConstants.discoveryDetachedRepoName,
            CoreTestConstants.discoveryWorktreeRepoName,
            CoreTestConstants.discoveryPlainDirName,
        ])
        #expect(discovered[0].gitBranch == CoreTestConstants.discoveryNormalBranch)
        #expect(discovered[1].gitBranch == CoreTestConstants.discoveryDetachedShortHash)
        #expect(discovered[2].gitBranch == CoreTestConstants.discoveryWorktreeBranch)
        #expect(discovered[3].gitBranch == nil)
        #expect(discovered[0].heatScore == CoreConstants.discoveredProjectBaseHeat)
        #expect(discovered[1].heatScore == CoreTestConstants.discoveryExpectedSecondHeat)
        #expect(discovered[0].id.hasPrefix(CoreConstants.projectIdPrefix))

        let rediscovered = ProjectDiscovery.discoverInitialProjects(
            in: workspace,
            fallbackTimestampMs: CoreTestConstants.discoveryFallbackTimestampMs
        )
        #expect(rediscovered.map(\.id) == discovered.map(\.id))
    }

    /// 验证缺失目录、空目录与空路径参数均安全回退至确定性种子项目信号。
    @Test
    func fallsBackToSeedProjectWhenWorkspaceMissingOrEmpty() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(CoreTestConstants.discoveryTempPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let missingDir = tempDir.appendingPathComponent(
            CoreTestConstants.discoveryMissingDirName,
            isDirectory: true
        )
        let fallbackMs = CoreTestConstants.discoveryFallbackTimestampMs

        for candidate in [nil, missingDir, tempDir] as [URL?] {
            let projects = ProjectDiscovery.discoverInitialProjects(in: candidate, fallbackTimestampMs: fallbackMs)
            #expect(projects.count == 1)
            let seed = try #require(projects.first)
            #expect(seed.id == M0SeedConstants.projectId)
            #expect(seed.name == M0SeedConstants.projectName)
            #expect(seed.lastActiveAt == fallbackMs)
        }
    }

    /// 创建包含常规分支、游离哈希、工作树、普通目录及应忽略条目的临时工作区目录。
    private func createSampleWorkspace() throws -> URL {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(
            "\(CoreTestConstants.discoveryTempPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try fm.createDirectory(at: root, withIntermediateDirectories: true)

        let normalDir = try createGitRepoDirectory(
            in: root,
            name: CoreTestConstants.discoveryNormalRepoName,
            headContent: "\(CoreConstants.gitRefPrefix)\(CoreConstants.gitHeadsRefPrefix)\(CoreTestConstants.discoveryNormalBranch)\n"
        )
        let detachedDir = try createGitRepoDirectory(
            in: root,
            name: CoreTestConstants.discoveryDetachedRepoName,
            headContent: "\(CoreTestConstants.discoveryDetachedFullHash)\n"
        )
        let worktreeDir = try createWorktreeDirectory(in: root)
        let plainDir = root.appendingPathComponent(CoreTestConstants.discoveryPlainDirName, isDirectory: true)
        let hiddenDir = root.appendingPathComponent(CoreTestConstants.discoveryHiddenDirName, isDirectory: true)
        let looseFile = root.appendingPathComponent(CoreTestConstants.discoveryLooseFileName)
        try fm.createDirectory(at: plainDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: hiddenDir, withIntermediateDirectories: true)
        try CoreTestConstants.discoveryPlainDirName.write(to: looseFile, atomically: true, encoding: .utf8)

        let base = Date(timeIntervalSince1970: CoreTestConstants.initialClockSeconds)
        try setModifiedDate(base.addingTimeInterval(CoreTestConstants.discoveryNormalAgeOffsetSeconds), for: normalDir)
        try setModifiedDate(base.addingTimeInterval(CoreTestConstants.discoveryDetachedAgeOffsetSeconds), for: detachedDir)
        try setModifiedDate(base.addingTimeInterval(CoreTestConstants.discoveryWorktreeAgeOffsetSeconds), for: worktreeDir)
        try setModifiedDate(base.addingTimeInterval(CoreTestConstants.discoveryPlainAgeOffsetSeconds), for: plainDir)
        return root
    }

    /// 创建带有真实 .git/HEAD 文件的临时普通 Git 仓库目录。
    private func createGitRepoDirectory(in root: URL, name: String, headContent: String) throws -> URL {
        let projectDir = root.appendingPathComponent(name, isDirectory: true)
        let gitDir = projectDir.appendingPathComponent(CoreConstants.gitDirectoryName, isDirectory: true)
        try FileManager.default.createDirectory(at: gitDir, withIntermediateDirectories: true)
        let headFile = gitDir.appendingPathComponent(CoreConstants.gitHeadFileName)
        try headContent.write(to: headFile, atomically: true, encoding: .utf8)
        return projectDir
    }

    /// 创建以 .git 指针文件指向外部元数据目录的 Git 工作树测试目录。
    private func createWorktreeDirectory(in root: URL) throws -> URL {
        let metaDir = root.appendingPathComponent(CoreTestConstants.discoveryWorktreeMetaDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: metaDir, withIntermediateDirectories: true)
        let headContent = "\(CoreConstants.gitRefPrefix)\(CoreConstants.gitHeadsRefPrefix)\(CoreTestConstants.discoveryWorktreeBranch)\n"
        try headContent.write(
            to: metaDir.appendingPathComponent(CoreConstants.gitHeadFileName),
            atomically: true,
            encoding: .utf8
        )
        let worktreeDir = root.appendingPathComponent(CoreTestConstants.discoveryWorktreeRepoName, isDirectory: true)
        try FileManager.default.createDirectory(at: worktreeDir, withIntermediateDirectories: true)
        let pointerContent = "\(CoreConstants.gitDirPointerPrefix)../\(CoreTestConstants.discoveryWorktreeMetaDirName)\n"
        try pointerContent.write(
            to: worktreeDir.appendingPathComponent(CoreConstants.gitDirectoryName),
            atomically: true,
            encoding: .utf8
        )
        return worktreeDir
    }

    /// 为指定目录写入确定性修改时间以验证倒序排序行为。
    private func setModifiedDate(_ date: Date, for directory: URL) throws {
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: directory.path)
    }
}
