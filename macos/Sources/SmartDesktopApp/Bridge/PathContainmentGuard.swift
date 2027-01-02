// 提供解析符号链接并校验候选路径严格位于受控根目录内的公共路径安全守卫。
import Foundation

/// 校验并解析目标文件地址在展开符号链接后是否严格归属于指定受控根目录内部。
enum PathContainmentGuard {
    /// 展开根目录与候选路径符号链接，越界时返回 nil，合法时返回规范化文件地址。
    static func canonicalURL(of candidateURL: URL, inside rootURL: URL) -> URL? {
        let resolvedRoot = rootURL.standardizedFileURL.resolvingSymlinksInPath().standardizedFileURL
        let canonical = candidateURL.standardizedFileURL.resolvingSymlinksInPath().standardizedFileURL
        let rootPrefix = resolvedRoot.path.hasSuffix("/") ? resolvedRoot.path : "\(resolvedRoot.path)/"
        guard canonical.path.hasPrefix(rootPrefix) else {
            return nil
        }
        return canonical
    }

    /// 判断候选文件地址在解析符号链接后是否严格归属于指定根目录内部。
    static func isContained(_ candidateURL: URL, inside rootURL: URL) -> Bool {
        canonicalURL(of: candidateURL, inside: rootURL) != nil
    }
}
