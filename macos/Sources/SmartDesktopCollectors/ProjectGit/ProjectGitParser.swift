// 提供无子进程依赖的 Git 状态、最近提交解析与项目时间衰减热度计算纯函数。
import Foundation
import SmartDesktopCore

/// 封装 git status --porcelain=v2 --branch 解析出的分支与脏文件计数摘要。
public struct GitStatusSummary: Sendable, Equatable {
    public let branch: String?
    public let dirtyCount: Int
    public let aheadCount: Int

    /// 使用分支名、未提交计数与未推送计数初始化 Git 状态摘要。
    public init(branch: String?, dirtyCount: Int, aheadCount: Int) {
        self.branch = branch
        self.dirtyCount = dirtyCount
        self.aheadCount = aheadCount
    }
}

/// 封装 git log -1 解析出的最近提交毫秒时间戳与提交主题文案。
public struct GitLogSummary: Sendable, Equatable {
    public let lastCommitAtMs: Int64?
    public let lastCommitMsg: String?

    /// 使用最近提交毫秒时间戳与主题消息初始化 Git 日志摘要。
    public init(lastCommitAtMs: Int64?, lastCommitMsg: String?) {
        self.lastCommitAtMs = lastCommitAtMs
        self.lastCommitMsg = lastCommitMsg
    }
}

/// 收口项目仓库 Git 输出解析、稳定项目标识哈希与热度衰减计算的纯函数集合。
public enum ProjectGitParser {
    /// 解析 git status --porcelain=v2 --branch 的标准输出提取分支、脏文件与领先提交数。
    public static func parseGitStatusOutput(_ output: String) -> GitStatusSummary {
        var branch: String?
        var fallbackOid: String?
        var dirtyCount = 0
        var aheadCount = 0
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            if line.hasPrefix(CollectorsConstants.gitBranchHeadPrefix) {
                let candidate = String(line.dropFirst(CollectorsConstants.gitBranchHeadPrefix.count))
                    .trimmingCharacters(in: .whitespaces)
                if !candidate.isEmpty, candidate != CollectorsConstants.gitDetachedHeadToken {
                    branch = candidate
                }
            } else if line.hasPrefix(CollectorsConstants.gitBranchOidPrefix) {
                let oid = String(line.dropFirst(CollectorsConstants.gitBranchOidPrefix.count))
                    .trimmingCharacters(in: .whitespaces)
                if !oid.isEmpty, oid != "(initial)" {
                    fallbackOid = String(oid.prefix(CoreConstants.gitDetachedShortHashLength))
                }
            } else if line.hasPrefix(CollectorsConstants.gitBranchAbPrefix) {
                aheadCount = parseAheadCount(from: line)
            } else if isDirtyEntryLine(line) {
                dirtyCount += 1
            }
        }
        return GitStatusSummary(branch: branch ?? fallbackOid, dirtyCount: dirtyCount, aheadCount: aheadCount)
    }

    /// 解析 git log -1 --format=%ct%x1f%s 输出提取最近提交毫秒时间戳与摘要主题。
    public static func parseGitLogOutput(_ output: String) -> GitLogSummary {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return GitLogSummary(lastCommitAtMs: nil, lastCommitMsg: nil)
        }
        let firstLine = trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? trimmed
        let parts = firstLine.split(
            separator: CollectorsConstants.gitLogFieldSeparator,
            maxSplits: 1,
            omittingEmptySubsequences: false
        )
        guard !parts.isEmpty else {
            return GitLogSummary(lastCommitAtMs: nil, lastCommitMsg: nil)
        }
        let timestampMs = Int64(String(parts[0]).trimmingCharacters(in: .whitespaces))
            .map { max(0, $0 * Int64(CoreConstants.millisecondsPerSecond)) }
        let rawMessage = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let message = rawMessage.isEmpty ? nil : rawMessage
        return GitLogSummary(lastCommitAtMs: timestampMs, lastCommitMsg: message)
    }

    /// 结合最近活跃与提交时间指数衰减以及带时间衰减的未提交与未推送加权计算归一化项目热度分。
    public static func computeHeatScore(
        lastActiveAtMs: Int64,
        lastCommitAtMs: Int64?,
        dirtyCount: Int,
        aheadCount: Int,
        nowMs: Int64
    ) -> Double {
        let latestMs = max(lastActiveAtMs, lastCommitAtMs ?? 0)
        let ageHours = max(0.0, Double(max(0, nowMs - latestMs)) / CollectorsConstants.millisecondsPerHour)
        let decay = pow(0.5, ageHours / CollectorsConstants.heatHalfLifeHours)
        let changeDecay = pow(0.5, ageHours / CollectorsConstants.heatChangeHalfLifeHours)
        var raw = decay * CollectorsConstants.heatBaseWeight
        if dirtyCount > 0 {
            raw += CollectorsConstants.heatDirtyBonus * changeDecay
        }
        if aheadCount > 0 {
            raw += CollectorsConstants.heatAheadBonus * changeDecay
        }
        let clamped = min(CollectorsConstants.heatMaxScore, max(CollectorsConstants.heatMinScore, raw))
        return (clamped * CollectorsConstants.heatRoundingScale).rounded() / CollectorsConstants.heatRoundingScale
    }

    /// 从 git status --porcelain=v2 输出提取最多 limit 条工作区脏文件相对路径用于采样真实 mtime。
    public static func extractDirtyRelativePaths(
        from output: String,
        limit: Int = CollectorsConstants.maxDirtyFilesToStat
    ) -> [String] {
        guard limit > 0 else {
            return []
        }
        var paths: [String] = []
        var seen: Set<String> = []
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            guard let relativePath = extractDirtyPath(from: line),
                  !relativePath.isEmpty,
                  seen.insert(relativePath).inserted else {
                continue
            }
            paths.append(relativePath)
            if paths.count >= limit {
                break
            }
        }
        return paths
    }

    /// 从单行 porcelain v2 脏文件条目中解析目标相对路径。
    private static func extractDirtyPath(from line: String) -> String? {
        if line.hasPrefix("? ") {
            return String(line.dropFirst(2))
        }
        if line.hasPrefix("1 ") {
            return suffixAfterSpaces(line, count: CollectorsConstants.gitPorcelainRegularSpaceCount)
        }
        if line.hasPrefix("2 ") {
            guard let tail = suffixAfterSpaces(line, count: CollectorsConstants.gitPorcelainRenameSpaceCount) else {
                return nil
            }
            return tail.split(separator: "\t", maxSplits: 1).first.map(String.init)
        }
        if line.hasPrefix("u ") {
            return suffixAfterSpaces(line, count: CollectorsConstants.gitPorcelainUnmergedSpaceCount)
        }
        return nil
    }

    /// 返回字符串跳过指定数量单个空格分隔字段后的尾部路径文本。
    private static func suffixAfterSpaces(_ text: String, count: Int) -> String? {
        var remaining = count
        var index = text.startIndex
        while index < text.endIndex, remaining > 0 {
            if text[index] == " " {
                remaining -= 1
            }
            index = text.index(after: index)
        }
        guard remaining == 0, index < text.endIndex else {
            return nil
        }
        return String(text[index...])
    }

    /// 基于规范化项目根目录路径计算跨运行稳定的 64 位 FNV-1a 项目唯一标识。
    public static func stableProjectId(for rootPath: String) -> String {
        var hash = CoreConstants.fnvOffsetBasis64
        for byte in rootPath.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* CoreConstants.fnvPrime64
        }
        return "\(CoreConstants.projectIdPrefix)\(String(format: CoreConstants.projectIdHexFormat, hash))"
    }

    /// 从 # branch.ab +N -M 行中解析领先远端分支的提交数。
    private static func parseAheadCount(from line: String) -> Int {
        let payload = String(line.dropFirst(CollectorsConstants.gitBranchAbPrefix.count))
        for token in payload.split(separator: " ") where token.hasPrefix(CollectorsConstants.gitAheadPrefix) {
            return max(0, Int(token.dropFirst()) ?? 0)
        }
        return 0
    }

    /// 判断单行 porcelain v2 输出是否代表工作区变更、重命名、冲突或未跟踪文件。
    private static func isDirtyEntryLine(_ line: String) -> Bool {
        CollectorsConstants.gitDirtyPrefixes.contains { line.hasPrefix($0) }
    }
}
