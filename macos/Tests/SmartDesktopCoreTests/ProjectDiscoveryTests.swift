// 验证 ProjectDiscovery 探测默认本地工作区目录与解析三类 Git HEAD 格式。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖默认本地工作区目录探测与普通仓库、游离哈希、工作树及非 Git 目录分支解析的测试套件。
@Suite
struct ProjectDiscoveryTests {
    /// 验证 defaultWorkspaceRoot 返回非空路径且 readGitBranch 正确解析常规分支、游离短哈希、工作树与普通目录。
    @Test
    func discoversDefaultWorkspaceRootAndParsesAllGitHeadFormats() throws {
        let workspace = try createSampleWorkspace()
        defer { try? FileManager.default.removeItem(at: workspace) }

        #expect(!ProjectDiscovery.defaultWorkspaceRoot().path.isEmpty)

        let normalDir = workspace.appendingPathComponent(CoreTestConstants.discoveryNormalRepoName, isDirectory: true)
        let detachedDir = workspace.appendingPathComponent(CoreTestConstants.discoveryDetachedRepoName, isDirectory: true)
        let worktreeDir = workspace.appendingPathComponent(CoreTestConstants.discoveryWorktreeRepoName, isDirectory: true)
        let plainDir = workspace.appendingPathComponent(CoreTestConstants.discoveryPlainDirName, isDirectory: true)
        let missingDir = workspace.appendingPathComponent(CoreTestConstants.discoveryMissingDirName, isDirectory: true)

        #expect(ProjectDiscovery.readGitBranch(in: normalDir) == CoreTestConstants.discoveryNormalBranch)
        #expect(ProjectDiscovery.readGitBranch(in: detachedDir) == CoreTestConstants.discoveryDetachedShortHash)
        #expect(ProjectDiscovery.readGitBranch(in: worktreeDir) == CoreTestConstants.discoveryWorktreeBranch)
        #expect(ProjectDiscovery.readGitBranch(in: plainDir) == nil)
        #expect(ProjectDiscovery.readGitBranch(in: missingDir) == nil)
    }

    /// 创建包含常规分支、游离哈希、工作树与普通目录的临时工作区目录。
    private func createSampleWorkspace() throws -> URL {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(
            "\(CoreTestConstants.discoveryTempPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try fm.createDirectory(at: root, withIntermediateDirectories: true)

        _ = try createGitRepoDirectory(
            in: root,
            name: CoreTestConstants.discoveryNormalRepoName,
            headContent: "\(CoreConstants.gitRefPrefix)\(CoreConstants.gitHeadsRefPrefix)\(CoreTestConstants.discoveryNormalBranch)\n"
        )
        _ = try createGitRepoDirectory(
            in: root,
            name: CoreTestConstants.discoveryDetachedRepoName,
            headContent: "\(CoreTestConstants.discoveryDetachedFullHash)\n"
        )
        _ = try createWorktreeDirectory(in: root)
        let plainDir = root.appendingPathComponent(CoreTestConstants.discoveryPlainDirName, isDirectory: true)
        try fm.createDirectory(at: plainDir, withIntermediateDirectories: true)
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
}
