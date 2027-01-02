// 覆盖 ProjectGitCollector 与 ProjectGitParser 的异常子进程、工作树指针、并发槽位、排序与解析边界。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopCollectors

/// 支持按条件抛错、超时或返回非零退出码的 Git 进程执行桩。
private final class FaultyGitProcessRunner: ProcessRunnerProtocol, @unchecked Sendable {
    private let handler: @Sendable (String, [String]) throws -> ProcessOutput

    /// 使用可抛出错误的响应闭包初始化故障 Git 进程桩。
    init(handler: @escaping @Sendable (String, [String]) throws -> ProcessOutput) {
        self.handler = handler
    }

    /// 执行闭包并在必要时抛出模拟子进程错误。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        try handler(executablePath, arguments)
    }
}

/// 包装本机文件系统并对指定目录路径注入枚举或读取失败的文件系统测试桩。
private struct FaultInjectingFileSystem: FileSystemProtocol {
    private let base = LocalFileSystem()
    let unreadableDirs: Set<String>
    let unreadableFiles: Set<String>
    let fakePackages: Set<String>

    /// 委托本机文件系统检查文件是否存在。
    func fileExists(atPath path: String) -> Bool {
        base.fileExists(atPath: path)
    }

    /// 委托本机文件系统检查目录是否存在。
    func directoryExists(atPath path: String) -> Bool {
        base.directoryExists(atPath: path)
    }

    /// 对指定不可读目录抛出错误，否则委托本机文件系统枚举子条目。
    func contentsOfDirectory(at url: URL, includingHidden: Bool) throws -> [URL] {
        if unreadableDirs.contains(url.standardizedFileURL.path) {
            throw NSError(
                domain: CoverageCollectorTestConstants.sampleTimeoutErrorDomain,
                code: CoverageCollectorTestConstants.sampleFsErrorCode
            )
        }
        return try base.contentsOfDirectory(at: url, includingHidden: includingHidden)
    }

    /// 对指定包路径返回 isPackage 为真，否则委托本机文件系统读取属性。
    func attributes(at url: URL) throws -> FileAttributes {
        let path = url.standardizedFileURL.path
        if unreadableFiles.contains(path) {
            throw NSError(
                domain: CoverageCollectorTestConstants.sampleTimeoutErrorDomain,
                code: CoverageCollectorTestConstants.sampleFsErrorCode
            )
        }
        let raw = try base.attributes(at: url)
        if fakePackages.contains(path) {
            return FileAttributes(
                isDirectory: raw.isDirectory,
                isPackage: true,
                sizeBytes: raw.sizeBytes,
                modifiedAt: raw.modifiedAt,
                addedAt: raw.addedAt
            )
        }
        return raw
    }

    /// 对指定不可读文件抛出错误，否则委托本机文件系统读取 UTF-8 正文。
    func readUTF8String(at url: URL) throws -> String {
        if unreadableFiles.contains(url.standardizedFileURL.path) {
            throw NSError(
                domain: CoverageCollectorTestConstants.sampleTimeoutErrorDomain,
                code: CoverageCollectorTestConstants.sampleFsErrorCode
            )
        }
        return try base.readUTF8String(at: url)
    }

    /// 委托本机文件系统创建目录。
    func createDirectory(at url: URL) throws {
        try base.createDirectory(at: url)
    }
}

/// 线程安全捕获项目采集器发出的信号事件列表。
private final class GitSignalCaptureBox: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [CollectorSignal] = []

    /// 追加一条项目信号事件。
    func append(_ signal: CollectorSignal) {
        lock.withLock { events.append(signal) }
    }

    /// 返回当前已记录的信号快照。
    func snapshot() -> [CollectorSignal] {
        lock.withLock { events }
    }
}

/// 覆盖 ProjectGitCollector 与 ProjectGitParser 异常降级、并发调度、工作树指针与解析边界的测试套件。
@Suite
struct CoverageGitCollectorTests {
    /// 验证 ProjectGitParser 处理 initial 提交、重命名、冲突、畸形行、空日志与坏时间戳的边界行为。
    @Test
    func gitParserHandlesInitialOidRenameUnmergedMalformedAndLogErrors() {
        let initialDetached = "# branch.oid (initial)\n# branch.head (detached)\n# branch.ab -2\n"
        let parsedInitial = ProjectGitCollector.parseGitStatusOutput(initialDetached)
        #expect(parsedInitial.branch == nil)
        #expect(parsedInitial.aheadCount == 0)
        #expect(parsedInitial.dirtyCount == 0)

        let complexStatus = [
            "# branch.oid \(CollectorsTestConstants.gitDetachedFullOid)",
            "# branch.head (detached)",
            "# branch.ab +4 -1",
            "1 .M N... 100644 100644 100644 a b src/modified.swift",
            "2 R. N... 100644 100644 100644 a b R100 new/name.swift\told/name.swift",
            "u UU N... 100644 100644 100644 100644 a b c conflict/file.swift",
            "? untracked.md",
            "2 R. malformed",
            "u UU short",
            "x ignored line",
        ].joined(separator: "\n")
        let summary = ProjectGitParser.parseGitStatusOutput(complexStatus)
        #expect(summary.branch == CollectorsTestConstants.gitDetachedShortOid)
        #expect(summary.aheadCount == 4)
        #expect(summary.dirtyCount == 6)

        #expect(ProjectGitParser.extractDirtyRelativePaths(from: complexStatus, limit: 0).isEmpty)
        let capped = ProjectGitParser.extractDirtyRelativePaths(from: complexStatus, limit: 3)
        #expect(capped == ["src/modified.swift", "new/name.swift", "conflict/file.swift"])

        let emptyLog = ProjectGitCollector.parseGitLogOutput("   \n")
        #expect(emptyLog.lastCommitAtMs == nil && emptyLog.lastCommitMsg == nil)
        let noSepLog = ProjectGitParser.parseGitLogOutput("not-a-timestamp")
        #expect(noSepLog.lastCommitAtMs == nil && noSepLog.lastCommitMsg == nil)
        let badTimeLog = ProjectGitParser.parseGitLogOutput("abc\(CollectorsConstants.gitLogFieldSeparator)msg")
        #expect(badTimeLog.lastCommitAtMs == nil && badTimeLog.lastCommitMsg == "msg")
    }

    /// 验证 git 超时、非零退出与抛错时采集器安全降级而不崩溃，并正确解析 worktree .git 指针文件。
    @Test
    func gitCollectorDegradesOnCommandFailuresAndResolvesWorktreePointers() async throws {
        let root = try makeWorktreeAndFailureWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }

        let unreadableDir = root.appendingPathComponent("locked-group", isDirectory: true)
        let badPointerGit = root.appendingPathComponent("unreadable-wt/.git")
        let pkgDir = root.appendingPathComponent("Bundle.app", isDirectory: true)
        let fs = FaultInjectingFileSystem(
            unreadableDirs: [unreadableDir.standardizedFileURL.path],
            unreadableFiles: [badPointerGit.standardizedFileURL.path],
            fakePackages: [pkgDir.standardizedFileURL.path]
        )
        let runner = FaultyGitProcessRunner { _, args in
            let repo = args.count > 1 ? args[1] : ""
            if repo.hasSuffix("timeout-repo") {
                return ProcessOutput(exitCode: 0, stdout: "", stderr: CoverageCollectorTestConstants.gitTimeoutStderr, timedOut: true)
            }
            if repo.hasSuffix("nonzero-repo") {
                return ProcessOutput(exitCode: 128, stdout: "", stderr: CoverageCollectorTestConstants.gitErrorStderr, timedOut: false)
            }
            throw NSError(
                domain: CoverageCollectorTestConstants.sampleTimeoutErrorDomain,
                code: CoverageCollectorTestConstants.sampleTimeoutErrorCode
            )
        }

        let collector = ProjectGitCollector(
            workspaceRoots: [URL(fileURLWithPath: CoverageCollectorTestConstants.missingRootPath), root],
            processRunner: runner,
            fileSystem: fs,
            clock: FixedPluginClock(seconds: CoverageCollectorTestConstants.clockBaseSeconds)
        )
        let items = await collector.scanWorkspaceRoots([URL(fileURLWithPath: CoverageCollectorTestConstants.missingRootPath), root])
        let names = Set(items.map(\.name))
        #expect(names.contains("valid-wt"))
        #expect(names.contains("malformed-wt"))
        #expect(names.contains("unreadable-wt"))
        #expect(names.contains("timeout-repo"))
        #expect(names.contains("nonzero-repo"))
        #expect(!names.contains("Bundle.app"))
        #expect(!names.contains("locked-group"))
    }

    /// 验证超出并发槽位上限的仓库集合全部完成扫描且按热度、活跃时间与名称稳定排序。
    @Test
    func gitCollectorHandlesBoundedConcurrencyOverflowAndTieBreakSorting() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoverageCollectorTestConstants.gitTempPrefix + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let repoNames = ["zeta-repo", "alpha-repo", "gamma-repo", "beta-repo", "delta-repo", "epsilon-repo"]
        let fixedDate = Date(timeIntervalSince1970: CoverageCollectorTestConstants.clockBaseSeconds - 3600)
        for name in repoNames {
            let repo = root.appendingPathComponent(name, isDirectory: true)
            let gitDir = repo.appendingPathComponent(".git", isDirectory: true)
            try FileManager.default.createDirectory(at: gitDir, withIntermediateDirectories: true)
            try FileManager.default.setAttributes([.modificationDate: fixedDate], ofItemAtPath: repo.path)
        }

        let runner = FaultyGitProcessRunner { _, args in
            let repo = args.count > 1 ? args[1] : ""
            if args.contains("status") {
                let dirty = repo.hasSuffix("zeta-repo") ? "? dirty.txt\n" : ""
                return ProcessOutput(exitCode: 0, stdout: "# branch.head main\n\(dirty)", stderr: "", timedOut: false)
            }
            let ts: Int64 = repo.hasSuffix("delta-repo") ? 1_798_599_500 : 1_798_599_000
            return ProcessOutput(exitCode: 0, stdout: "\(ts)\(CollectorsConstants.gitLogFieldSeparator)commit\n", stderr: "", timedOut: false)
        }

        let collector = ProjectGitCollector(
            workspaceRoots: [root],
            processRunner: runner,
            clock: FixedPluginClock(seconds: CoverageCollectorTestConstants.clockBaseSeconds)
        )
        let items = await collector.scanWorkspaceRoots([root])
        #expect(items.count == repoNames.count)
        #expect(items.first?.name == "zeta-repo")
        let alphaIdx = items.firstIndex { $0.name == "alpha-repo" }
        let betaIdx = items.firstIndex { $0.name == "beta-repo" }
        #expect(alphaIdx != nil && betaIdx != nil)
        if let a = alphaIdx, let b = betaIdx {
            #expect(a < b)
        }
    }

    /// 验证未运行态更新工作区早退、暂停跳过刷新、运行态热更新工作区与重复启动替换唤醒观察者。
    @Test
    func gitCollectorPauseUpdateRootsAndLifecycleGuards() async throws {
        let rootA = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoverageCollectorTestConstants.gitTempPrefix + "a-" + UUID().uuidString, isDirectory: true)
        let rootB = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoverageCollectorTestConstants.gitTempPrefix + "b-" + UUID().uuidString, isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: rootA)
            try? FileManager.default.removeItem(at: rootB)
        }
        try FileManager.default.createDirectory(at: rootA.appendingPathComponent("repo-a/.git"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: rootB.appendingPathComponent("repo-b/.git"), withIntermediateDirectories: true)

        let runner = FaultyGitProcessRunner { _, args in
            let out = args.contains("status")
                ? "# branch.head main\n"
                : "\(Int64(CoverageCollectorTestConstants.clockBaseSeconds))\(CollectorsConstants.gitLogFieldSeparator)init\n"
            return ProcessOutput(exitCode: 0, stdout: out, stderr: "", timedOut: false)
        }
        let collector = ProjectGitCollector(
            workspaceRoots: [rootA],
            processRunner: runner,
            clock: FixedPluginClock(seconds: CoverageCollectorTestConstants.clockBaseSeconds)
        )
        let box = GitSignalCaptureBox()

        await collector.updateWorkspaceRoots([rootA])
        await collector.refreshNow()
        #expect(box.snapshot().isEmpty)

        await collector.start { box.append($0) }
        await collector.start { box.append($0) }
        #expect(box.snapshot().count == 2)

        collector.setPaused(true)
        await collector.refreshNow()
        #expect(box.snapshot().count == 2)

        collector.setPaused(false)
        await collector.updateWorkspaceRoots([rootB])
        #expect(box.snapshot().count == 3)
        if case let .projectsUpdated(items) = box.snapshot().last {
            #expect(items.map(\.name) == ["repo-b"])
        } else {
            Issue.record("Expected updated projects from rootB")
        }

        await collector.stop()
        await collector.stop()
    }

    /// 验证真实仓库文件变更触发 FSEvents 路径时间戳记录并反馈至仓库活跃度计算。
    @Test
    func gitCollectorRecordsFSEventPathsIntoRepositoryActivity() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoverageCollectorTestConstants.gitTempPrefix + "fs-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let repo = root.appendingPathComponent("live-repo", isDirectory: true)
        try FileManager.default.createDirectory(at: repo.appendingPathComponent(".git"), withIntermediateDirectories: true)

        let staleSeconds = CoverageCollectorTestConstants.clockBaseSeconds - 86_400
        let staleDate = Date(timeIntervalSince1970: staleSeconds)
        try FileManager.default.setAttributes([.modificationDate: staleDate], ofItemAtPath: repo.path)

        let runner = FaultyGitProcessRunner { _, args in
            let out = args.contains("status")
                ? "# branch.head main\n"
                : "\(Int64(staleSeconds))\(CollectorsConstants.gitLogFieldSeparator)stale\n"
            return ProcessOutput(exitCode: 0, stdout: out, stderr: "", timedOut: false)
        }
        let clock = FixedPluginClock(seconds: CoverageCollectorTestConstants.clockBaseSeconds)
        let collector = ProjectGitCollector(workspaceRoots: [root], processRunner: runner, clock: clock)
        let box = GitSignalCaptureBox()

        await collector.start { box.append($0) }
        try Data("fs-touch".utf8).write(to: repo.appendingPathComponent("touched.txt"))
        try FileManager.default.setAttributes([.modificationDate: staleDate], ofItemAtPath: repo.path)

        var sawFreshActiveAt = false
        for _ in 0 ..< CoverageCollectorTestConstants.asyncWaitMaxSteps {
            let items = await collector.scanWorkspaceRoots([root])
            if items.first?.lastActiveAt == CoverageCollectorTestConstants.clockBaseMs {
                sawFreshActiveAt = true
                break
            }
            try? await Task.sleep(nanoseconds: CoverageCollectorTestConstants.asyncWaitStepNs)
        }
        #expect(sawFreshActiveAt)
        await collector.stop()
    }

    /// 构造包含普通仓库、有效与损坏 worktree 指针、不可读目录和伪装包目录的测试工作区。
    private func makeWorktreeAndFailureWorkspace() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoverageCollectorTestConstants.gitTempPrefix + UUID().uuidString, isDirectory: true)
        let fm = FileManager.default
        let realGitDir = root.appendingPathComponent("shared-git-data", isDirectory: true)
        try fm.createDirectory(at: realGitDir, withIntermediateDirectories: true)
        try Data("idx".utf8).write(to: realGitDir.appendingPathComponent("index"))

        let validWt = root.appendingPathComponent("valid-wt", isDirectory: true)
        try fm.createDirectory(at: validWt, withIntermediateDirectories: true)
        try Data("gitdir: ../shared-git-data\n".utf8).write(to: validWt.appendingPathComponent(".git"))

        let malformedWt = root.appendingPathComponent("malformed-wt", isDirectory: true)
        try fm.createDirectory(at: malformedWt, withIntermediateDirectories: true)
        try Data("broken-pointer-line\n".utf8).write(to: malformedWt.appendingPathComponent(".git"))

        let unreadableWt = root.appendingPathComponent("unreadable-wt", isDirectory: true)
        try fm.createDirectory(at: unreadableWt, withIntermediateDirectories: true)
        try Data("gitdir: ../shared-git-data\n".utf8).write(to: unreadableWt.appendingPathComponent(".git"))

        for name in ["timeout-repo", "nonzero-repo"] {
            let repoGit = root.appendingPathComponent("\(name)/.git", isDirectory: true)
            try fm.createDirectory(at: repoGit, withIntermediateDirectories: true)
        }
        try fm.createDirectory(at: root.appendingPathComponent("locked-group", isDirectory: true), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("Bundle.app", isDirectory: true), withIntermediateDirectories: true)
        return root
    }
}
