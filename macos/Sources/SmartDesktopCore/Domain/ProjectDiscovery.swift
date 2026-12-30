// 扫描用户本地项目工作区子目录并读取 Git 头指针生成初始项目信号列表。
import Foundation

/// 轻量发现工作区近期活跃本地项目并解析 Git 当前分支名。
public enum ProjectDiscovery {
    /// 按常见代码目录候选顺序探测并返回当前用户首个真实存在的工作区根目录。
    public static func defaultWorkspaceRoot() -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        for relativePath in CoreConstants.defaultWorkspaceCandidatePaths {
            let candidate = home.appendingPathComponent(relativePath, isDirectory: true)
            if isExistingDirectory(at: candidate) {
                return candidate
            }
        }
        return home.appendingPathComponent(CoreConstants.defaultProjectsRelativePath, isDirectory: true)
    }

    /// 扫描工作区子目录返回按修改时间倒序排列的项目信号，目录缺失或为空时回退至种子项目。
    public static func discoverInitialProjects(
        in workspaceRoot: URL?,
        fallbackTimestampMs: Int64 = 0
    ) -> [ProjectSignalItem] {
        guard let workspaceRoot, isExistingDirectory(at: workspaceRoot) else {
            return [makeSeedProject(timestampMs: fallbackTimestampMs)]
        }
        let entries = scanSubdirectories(in: workspaceRoot)
        guard !entries.isEmpty else {
            return [makeSeedProject(timestampMs: fallbackTimestampMs)]
        }
        let limited = entries.prefix(CoreConstants.maxInitialDiscoveredProjects)
        return limited.enumerated().map { index, entry in
            makeDiscoveredProject(entry: entry, rank: index, fallbackTimestampMs: fallbackTimestampMs)
        }
    }

    /// 构造确定性种子项目信号用于测试环境或工作区为空时的回退展示。
    public static func makeSeedProject(timestampMs: Int64) -> ProjectSignalItem {
        ProjectSignalItem(
            id: M0SeedConstants.projectId,
            name: M0SeedConstants.projectName,
            rootPath: M0SeedConstants.projectRootPath,
            gitBranch: M0SeedConstants.projectBranch,
            dirtyCount: M0SeedConstants.projectDirtyCount,
            aheadCount: M0SeedConstants.projectAheadCount,
            lastCommitMsg: M0SeedConstants.projectLastCommitMsg,
            lastCommitAt: timestampMs,
            lastActiveAt: timestampMs,
            heatScore: M0SeedConstants.projectHeatScore,
            activePorts: [M0SeedConstants.devPortNumber],
            hasITermSession: true,
            linkedUrls: [M0SeedConstants.devPortURL],
            preferredIde: nil
        )
    }

    /// 从目录的 .git/HEAD 文件读取并解析当前分支名或游离短哈希。
    public static func readGitBranch(in projectURL: URL) -> String? {
        guard let headURL = resolveGitHeadURL(in: projectURL),
              let rawContent = try? String(contentsOf: headURL, encoding: .utf8) else {
            return nil
        }
        let trimmed = rawContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }
        if trimmed.hasPrefix(CoreConstants.gitRefPrefix) {
            let refTarget = String(trimmed.dropFirst(CoreConstants.gitRefPrefix.count))
            if refTarget.hasPrefix(CoreConstants.gitHeadsRefPrefix) {
                return String(refTarget.dropFirst(CoreConstants.gitHeadsRefPrefix.count))
            }
            return refTarget
        }
        return String(trimmed.prefix(CoreConstants.gitDetachedShortHashLength))
    }

    /// 判断目标路径是否为真实存在的本地目录。
    private static func isExistingDirectory(at url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    /// 枚举工作区下一级非隐藏子目录并按修改时间倒序排列。
    private static func scanSubdirectories(in workspaceRoot: URL) -> [DiscoveredDirectoryEntry] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .contentModificationDateKey]
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: workspaceRoot,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        var entries: [DiscoveredDirectoryEntry] = []
        for childURL in children {
            guard let values = try? childURL.resourceValues(forKeys: Set(keys)),
                  values.isDirectory == true,
                  values.isPackage != true else {
                continue
            }
            entries.append(DiscoveredDirectoryEntry(url: childURL, modifiedAt: values.contentModificationDate))
        }
        return entries.sorted { lhs, rhs in
            let leftDate = lhs.modifiedAt ?? .distantPast
            let rightDate = rhs.modifiedAt ?? .distantPast
            if leftDate != rightDate {
                return leftDate > rightDate
            }
            return lhs.url.lastPathComponent.localizedStandardCompare(rhs.url.lastPathComponent) == .orderedAscending
        }
    }

    /// 将单个本地目录条目转换为符合跨端契约的项目信号对象。
    private static func makeDiscoveredProject(
        entry: DiscoveredDirectoryEntry,
        rank: Int,
        fallbackTimestampMs: Int64
    ) -> ProjectSignalItem {
        let standardizedURL = entry.url.standardizedFileURL
        let rootPath = standardizedURL.path
        let lastActiveMs = timestampMs(from: entry.modifiedAt, fallback: fallbackTimestampMs)
        return ProjectSignalItem(
            id: stableProjectId(for: rootPath),
            name: standardizedURL.lastPathComponent,
            rootPath: rootPath,
            gitBranch: readGitBranch(in: standardizedURL),
            dirtyCount: 0,
            aheadCount: 0,
            lastCommitMsg: nil,
            lastCommitAt: nil,
            lastActiveAt: lastActiveMs,
            heatScore: heatScore(forRank: rank),
            activePorts: [],
            hasITermSession: false,
            linkedUrls: [],
            preferredIde: nil
        )
    }

    /// 解析普通仓库或工作树结构下的 Git HEAD 文件地址。
    private static func resolveGitHeadURL(in projectURL: URL) -> URL? {
        let gitEntryURL = projectURL.appendingPathComponent(CoreConstants.gitDirectoryName)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: gitEntryURL.path, isDirectory: &isDirectory) else {
            return nil
        }
        if isDirectory.boolValue {
            return gitEntryURL.appendingPathComponent(CoreConstants.gitHeadFileName)
        }
        guard let pointer = try? String(contentsOf: gitEntryURL, encoding: .utf8) else {
            return nil
        }
        let trimmed = pointer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(CoreConstants.gitDirPointerPrefix) else {
            return nil
        }
        let relativeOrAbsolute = String(trimmed.dropFirst(CoreConstants.gitDirPointerPrefix.count))
        let gitDirURL = URL(fileURLWithPath: relativeOrAbsolute, relativeTo: projectURL).standardizedFileURL
        return gitDirURL.appendingPathComponent(CoreConstants.gitHeadFileName)
    }

    /// 根据项目规范路径生成稳定且兼容任意字符集的唯一项目标识。
    private static func stableProjectId(for rootPath: String) -> String {
        var hash = CoreConstants.fnvOffsetBasis64
        for byte in rootPath.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* CoreConstants.fnvPrime64
        }
        return "\(CoreConstants.projectIdPrefix)\(String(format: CoreConstants.projectIdHexFormat, hash))"
    }

    /// 根据项目排序位次计算归一化至合约区间内的初始热度分。
    private static func heatScore(forRank rank: Int) -> Double {
        let raw = max(
            CoreConstants.discoveredProjectMinHeat,
            CoreConstants.discoveredProjectBaseHeat - Double(rank) * CoreConstants.discoveredProjectHeatStep
        )
        return (raw * CoreConstants.discoveredProjectHeatRounding).rounded()
            / CoreConstants.discoveredProjectHeatRounding
    }

    /// 将可选修改日期转换为非负 Unix 毫秒时间戳。
    private static func timestampMs(from date: Date?, fallback: Int64) -> Int64 {
        guard let date else {
            return max(0, fallback)
        }
        return max(0, Int64((date.timeIntervalSince1970 * CoreConstants.millisecondsPerSecond).rounded()))
    }
}

/// 封装工作区目录扫描阶段记录的候选目录地址与修改时间。
private struct DiscoveredDirectoryEntry: Sendable {
    let url: URL
    let modifiedAt: Date?
}
