// 验证 ProjectGitCollector 的 Git 状态与日志纯解析以及真实临时 Git 仓库采集集成测试。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 覆盖项目 Git 输出解析单测与真实磁盘临时仓库采集集成测试的套件。
@Suite
struct ProjectGitCollectorTests {
    /// 验证 parseGitStatusOutput 准确提取常规分支、领先提交数、四类脏文件及游离头短哈希。
    @Test
    func parsesBranchDirtyAheadAndDetachedHeadFromGitStatus() {
        let regularOutput = """
            # branch.oid \(CollectorsTestConstants.gitDetachedFullOid)
            # branch.head \(CollectorsTestConstants.gitSampleStatusBranch)
            # branch.upstream origin/\(CollectorsTestConstants.gitSampleStatusBranch)
            # branch.ab +\(CollectorsTestConstants.gitSampleAheadCount) -1
            1 .M N... 100644 100644 100644 abcdef0 abcdef1 Sources/A.swift
            2 R. N... 100644 100644 100644 abcdef0 abcdef1 R100 Sources/B.swift\tSources/OldB.swift
            u UU N... 100644 100644 100644 100644 abc def ghi Sources/Conflict.swift
            ? Sources/Untracked.swift
            """
        let regular = ProjectGitCollector.parseGitStatusOutput(regularOutput)
        #expect(regular.branch == CollectorsTestConstants.gitSampleStatusBranch)
        #expect(regular.dirtyCount == CollectorsTestConstants.gitSampleDirtyCount)
        #expect(regular.aheadCount == CollectorsTestConstants.gitSampleAheadCount)

        let detachedOutput = """
            # branch.oid \(CollectorsTestConstants.gitDetachedFullOid)
            # branch.head (detached)
            """
        let detached = ProjectGitCollector.parseGitStatusOutput(detachedOutput)
        #expect(detached.branch == CollectorsTestConstants.gitDetachedShortOid)
        #expect(detached.dirtyCount == 0)
        #expect(detached.aheadCount == 0)
    }

    /// 验证 parseGitLogOutput 将最近提交秒级时间戳换算为毫秒并正确处理空输出与首行截断。
    @Test
    func parsesGitLogTimestampAndCommitMessage() {
        let separator = String(CollectorsConstants.gitLogFieldSeparator)
        let raw = "\(CollectorsTestConstants.gitSampleLogSeconds)\(separator)\(CollectorsTestConstants.gitSampleLogMessage)\nextra-line"
        let parsed = ProjectGitCollector.parseGitLogOutput(raw)
        #expect(parsed.lastCommitAtMs == CollectorsTestConstants.gitSampleLogMs)
        #expect(parsed.lastCommitMsg == CollectorsTestConstants.gitSampleLogMessage)

        let empty = ProjectGitCollector.parseGitLogOutput("   \n")
        #expect(empty.lastCommitAtMs == nil)
        #expect(empty.lastCommitMsg == nil)
    }

    /// 在真实临时磁盘目录初始化独立 Git 仓库并验证采集出准确仓库名、分支、两处脏改动与提交主题。
    @Test
    func scansRealTemporaryGitRepositoryAccurately() async throws {
        let workspaceDir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(CollectorsTestConstants.gitTempWorkspacePrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        let repoDir = workspaceDir.appendingPathComponent(
            CollectorsTestConstants.gitRepoFolderName,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: repoDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workspaceDir) }

        try await seedTemporaryGitRepository(at: repoDir)

        let collector = ProjectGitCollector(workspaceRoots: [workspaceDir])
        let discovered = await collector.scanWorkspaceRoots([workspaceDir])
        #expect(discovered.count == 1)

        let item = try #require(discovered.first)
        #expect(item.name == CollectorsTestConstants.gitRepoFolderName)
        #expect(item.gitBranch == CollectorsTestConstants.gitDefaultBranch)
        #expect(item.dirtyCount == CollectorsTestConstants.gitExpectedDirtyCount)
        #expect(item.lastCommitMsg == CollectorsTestConstants.gitInitialCommitMessage)
        #expect(item.lastCommitAt != nil)
        #expect(item.heatScore >= CollectorsConstants.heatMinScore)
        #expect(item.heatScore <= CollectorsConstants.heatMaxScore)
    }

    /// 在指定临时目录执行真实 git init、配置、首次提交并制造两处未提交工作区变更。
    private func seedTemporaryGitRepository(at repoDir: URL) async throws {
        let runner = LocalProcessRunner()
        let readmeURL = repoDir.appendingPathComponent(CollectorsTestConstants.gitCommittedFileName)
        let notesURL = repoDir.appendingPathComponent(CollectorsTestConstants.gitUntrackedFileName)

        try await runGit(runner, in: repoDir, args: ["init", "-b", CollectorsTestConstants.gitDefaultBranch])
        try await runGit(runner, in: repoDir, args: ["config", "user.name", CollectorsTestConstants.gitUserName])
        try await runGit(runner, in: repoDir, args: ["config", "user.email", CollectorsTestConstants.gitUserEmail])
        try await runGit(runner, in: repoDir, args: ["config", "commit.gpgsign", "false"])
        try "initial content\n".write(to: readmeURL, atomically: true, encoding: .utf8)
        try await runGit(runner, in: repoDir, args: ["add", CollectorsTestConstants.gitCommittedFileName])
        try await runGit(runner, in: repoDir, args: ["commit", "-m", CollectorsTestConstants.gitInitialCommitMessage])

        try "modified tracked content\n".write(to: readmeURL, atomically: true, encoding: .utf8)
        try "untracked scratch notes\n".write(to: notesURL, atomically: true, encoding: .utf8)
    }

    /// 通过本地进程执行器在目标仓库运行只读或初始化 git 子命令并断言零退出码。
    private func runGit(_ runner: LocalProcessRunner, in repoDir: URL, args: [String]) async throws {
        let output = try await runner.run(
            executablePath: CollectorsConstants.gitExecutablePath,
            arguments: ["-C", repoDir.path] + args,
            currentDirectoryURL: nil,
            timeoutSeconds: CollectorsConstants.gitCommandTimeoutSeconds
        )
        #expect(output.timedOut == false)
        #expect(output.exitCode == 0)
    }
}
