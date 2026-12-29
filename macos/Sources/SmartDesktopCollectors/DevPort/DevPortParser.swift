// 提供无子进程依赖的 lsof 监听端口、进程目录解析与开发框架推断纯函数。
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

/// 收口 lsof 机器输出解析、常见开发框架识别与项目目录归属匹配的纯函数集合。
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

    /// 结合进程名、监听端口与工作目录路径推断常见本地开发服务框架名称。
    public static func inferFramework(processName: String, port: Int, cwd: String?) -> String? {
        let lowerProcess = processName.lowercased()
        let lowerCwd = (cwd ?? "").lowercased()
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
        if path.count > 1 && path.hasSuffix("/") {
            return String(path.dropLast())
        }
        return path
    }
}
