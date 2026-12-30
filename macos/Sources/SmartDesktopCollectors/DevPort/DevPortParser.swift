// 提供无子进程依赖的 lsof 与 ps 解析、系统噪声过滤、开发框架推断与项目归属纯函数。
import Foundation
import SmartDesktopCore

/// 表示从 lsof 输出解析出的单条本机监听 TCP 套接字记录。
public struct ListeningSocketRecord: Sendable, Equatable {
    public let pid: Int
    public let processName: String
    public let port: Int

    /// 使用进程号、进程名与监听端口号初始化套接字记录。
    public init(pid: Int, processName: String, port: Int) {
        self.pid = pid
        self.processName = processName
        self.port = port
    }
}

/// 收口 lsof 与 ps 机器输出解析、噪声进程过滤、开发框架识别与项目归属匹配的纯函数集合。
public enum DevPortParser {
    /// 解析 lsof -iTCP -sTCP:LISTEN -P -n -F pcn 标准输出并按端口号去重排序。
    public static func parseListeningSocketsOutput(_ output: String) -> [ListeningSocketRecord] {
        var currentPid: Int?
        var currentCommand: String?
        var seenPorts: Set<Int> = []
        var records: [ListeningSocketRecord] = []
        for rawLine in output.split(whereSeparator: \.isNewline) {
            guard let prefix = rawLine.first else {
                continue
            }
            let payload = String(rawLine.dropFirst())
            if prefix == CollectorsConstants.lsofPidFieldPrefix {
                currentPid = Int(payload)
                currentCommand = nil
            } else if prefix == CollectorsConstants.lsofCommandFieldPrefix {
                currentCommand = payload.replacingOccurrences(of: CollectorsConstants.lsofEscapedSpace, with: " ")
            } else if prefix == CollectorsConstants.lsofNameFieldPrefix,
                      let pid = currentPid,
                      let command = currentCommand,
                      let port = extractPort(from: payload),
                      seenPorts.insert(port).inserted {
                records.append(ListeningSocketRecord(pid: pid, processName: command, port: port))
            }
        }
        return records.sorted { $0.port < $1.port }
    }

    /// 解析 lsof -a -p <pids> -d cwd -Fn 输出构建进程号到工作目录的映射表。
    public static func parseProcessCwdOutput(_ output: String) -> [Int: String] {
        var currentPid: Int?
        var cwdByPid: [Int: String] = [:]
        for rawLine in output.split(whereSeparator: \.isNewline) {
            guard let prefix = rawLine.first else {
                continue
            }
            let payload = String(rawLine.dropFirst())
            if prefix == CollectorsConstants.lsofPidFieldPrefix {
                currentPid = Int(payload)
            } else if prefix == CollectorsConstants.lsofNameFieldPrefix,
                      let pid = currentPid,
                      payload.hasPrefix("/") {
                cwdByPid[pid] = payload
            }
        }
        return cwdByPid
    }

    /// 解析 /bin/ps -o pid=,args= -p <pids> 输出构建进程号到完整命令行参数的映射表。
    public static func parseProcessArgsOutput(_ output: String) -> [Int: String] {
        var argsByPid: [Int: String] = [:]
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let trimmed = String(rawLine).trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else {
                continue
            }
            let parts = trimmed.split(maxSplits: 1, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
            guard parts.count == 2, let pid = Int(parts[0]) else {
                continue
            }
            argsByPid[pid] = String(parts[1]).trimmingCharacters(in: .whitespaces)
        }
        return argsByPid
    }

    /// 判断给定进程名是否属于应过滤的 macOS 系统常驻或媒体后台噪声进程。
    public static func isSystemNoiseProcess(_ processName: String) -> Bool {
        let lower = processName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return CollectorsConstants.systemNoiseProcessNames.contains(lower)
    }

    /// 判断给定进程名是否需要补充批量 ps 命令行参数以便精准识别具体开发框架。
    public static func shouldInspectCommandArgs(processName: String) -> Bool {
        let lower = processName.lowercased()
        return containsAny(lower, keywords: CollectorsConstants.genericArgInspectProcessKeywords)
    }

    /// 结合进程名、命令行参数、监听端口与工作目录路径精准推断常见本地开发服务框架名称。
    public static func inferFramework(
        processName: String,
        port: Int,
        cwd: String?,
        commandArgs: String? = nil
    ) -> String? {
        let lowerProcess = processName.lowercased()
        let lowerCwd = (cwd ?? "").lowercased()
        let lowerArgs = (commandArgs ?? "").lowercased()
        if let fromArgs = inferFrameworkFromArgs(lowerArgs) {
            return fromArgs
        }
        if lowerProcess.contains("ollama") || port == CollectorsConstants.ollamaDefaultPort {
            return CollectorsConstants.frameworkNameOllama
        }
        if lowerProcess.contains("uvicorn") {
            return CollectorsConstants.frameworkNameUvicorn
        }
        if containsAny(lowerProcess, keywords: CollectorsConstants.dockerProcessKeywords) {
            return CollectorsConstants.frameworkNameDocker
        }
        let isViteHint = isNodeProcess(lowerProcess) && CollectorsConstants.viteHintPorts.contains(port)
        if lowerProcess.contains("vite") || isViteHint {
            return CollectorsConstants.frameworkNameVite
        }
        let isNextHint = isNodeProcess(lowerProcess) && isNextContext(port: port, lowerCwd: lowerCwd)
        if lowerProcess.contains("next") || isNextHint {
            return CollectorsConstants.frameworkNameNextJS
        }
        return inferLanguageRuntime(lowerProcess: lowerProcess)
    }

    /// 按关联项目优先、已识别开发框架其次、端口号升序的规则排序并截断监听端口列表。
    public static func prioritizeAndLimit(
        _ items: [DevPortSignalItem],
        maxCount: Int = CollectorsConstants.maxDevPortsCount
    ) -> [DevPortSignalItem] {
        items
            .sorted { lhs, rhs in
                let leftLinked = lhs.projectId != nil
                let rightLinked = rhs.projectId != nil
                if leftLinked != rightLinked {
                    return leftLinked
                }
                let leftHasFramework = lhs.framework != nil
                let rightHasFramework = rhs.framework != nil
                if leftHasFramework != rightHasFramework {
                    return leftHasFramework
                }
                return lhs.port < rhs.port
            }
            .prefix(max(0, maxCount))
            .map(\.self)
    }

    /// 按最长项目根目录前缀匹配给定进程工作目录归属的代码项目。
    public static func matchProject(cwd: String?, projects: [ProjectSignalItem]) -> ProjectSignalItem? {
        guard let cwd, !cwd.isEmpty else {
            return nil
        }
        let normalizedCwd = trimTrailingSlash(cwd)
        return projects
            .filter { project in
                let root = trimTrailingSlash(project.rootPath)
                return normalizedCwd == root || normalizedCwd.hasPrefix(root + "/")
            }
            .max { $0.rootPath.count < $1.rootPath.count }
    }

    /// 从完整命令行参数中按特异性顺序识别主流前后端与工具链开发框架。
    private static func inferFrameworkFromArgs(_ lowerArgs: String) -> String? {
        guard !lowerArgs.isEmpty else {
            return nil
        }
        if lowerArgs.contains("storybook") {
            return CollectorsConstants.frameworkNameStorybook
        }
        if lowerArgs.contains("astro") {
            return CollectorsConstants.frameworkNameAstro
        }
        if lowerArgs.contains("nuxt") || lowerArgs.contains("nuxi") {
            return CollectorsConstants.frameworkNameNuxt
        }
        if lowerArgs.contains("next-server") || lowerArgs.contains("next dev") || lowerArgs.contains("/.bin/next") {
            return CollectorsConstants.frameworkNameNextJS
        }
        if lowerArgs.contains("vite") {
            return CollectorsConstants.frameworkNameVite
        }
        return inferBackendFrameworkFromArgs(lowerArgs)
    }

    /// 从命令行参数中识别 Python、Ruby 与 Rust 后端开发服务框架。
    private static func inferBackendFrameworkFromArgs(_ lowerArgs: String) -> String? {
        if lowerArgs.contains("fastapi") {
            return CollectorsConstants.frameworkNameFastAPI
        }
        if lowerArgs.contains("uvicorn") {
            return CollectorsConstants.frameworkNameUvicorn
        }
        if lowerArgs.contains("manage.py") || lowerArgs.contains("django") {
            return CollectorsConstants.frameworkNameDjango
        }
        if lowerArgs.contains("flask") {
            return CollectorsConstants.frameworkNameFlask
        }
        if lowerArgs.contains("rails") || lowerArgs.contains("puma") {
            return CollectorsConstants.frameworkNameRails
        }
        if lowerArgs.contains("cargo") {
            return CollectorsConstants.frameworkNameCargo
        }
        return nil
    }

    /// 从 lsof 地址字段提取末尾有效 TCP 监听端口号。
    private static func extractPort(from socketField: String) -> Int? {
        let endpoint = socketField.split(separator: " ").first.map(String.init) ?? socketField
        guard let colonIndex = endpoint.lastIndex(of: ":") else {
            return nil
        }
        let portSlice = endpoint[endpoint.index(after: colonIndex)...]
        guard let port = Int(portSlice), port > 0, port <= 65_535 else {
            return nil
        }
        return port
    }

    /// 根据进程名识别 Node、Python、Go 或 Swift 语言运行时框架标识。
    private static func inferLanguageRuntime(lowerProcess: String) -> String? {
        if isNodeProcess(lowerProcess) {
            return CollectorsConstants.frameworkNameNode
        }
        if containsAny(lowerProcess, keywords: CollectorsConstants.pythonProcessKeywords) {
            return CollectorsConstants.frameworkNamePython
        }
        if containsAny(lowerProcess, keywords: CollectorsConstants.swiftProcessKeywords) {
            return CollectorsConstants.frameworkNameSwift
        }
        if lowerProcess.contains("cargo") {
            return CollectorsConstants.frameworkNameCargo
        }
        if CollectorsConstants.goProcessKeywords.contains(lowerProcess) || lowerProcess.hasPrefix("go-") {
            return CollectorsConstants.frameworkNameGo
        }
        return nil
    }

    /// 判断小写进程名是否属于 Node/Bun/Deno 运行时进程。
    private static func isNodeProcess(_ lowerProcess: String) -> Bool {
        containsAny(lowerProcess, keywords: CollectorsConstants.nodeProcessKeywords)
    }

    /// 判断监听端口与工作目录是否具备 Next.js 开发服务特征。
    private static func isNextContext(port: Int, lowerCwd: String) -> Bool {
        lowerCwd.contains("next") || CollectorsConstants.nextHintPorts.contains(port)
    }

    /// 判断文本是否包含指定关键字列表中的任意一项。
    private static func containsAny(_ value: String, keywords: [String]) -> Bool {
        keywords.contains { value.contains($0) }
    }

    /// 去除非根路径末尾斜杠以便统一进行目录前缀比对。
    private static func trimTrailingSlash(_ path: String) -> String {
        if path.count > 1, path.hasSuffix("/") {
            return String(path.dropLast())
        }
        return path
    }
}
