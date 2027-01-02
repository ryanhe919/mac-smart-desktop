// 探测用户默认本地工作区根目录并解析仓库 .git/HEAD 当前分支名。
import Foundation

/// 提供默认代码工作区目录探测与只读 Git 头指针分支名解析辅助方法。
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
}
