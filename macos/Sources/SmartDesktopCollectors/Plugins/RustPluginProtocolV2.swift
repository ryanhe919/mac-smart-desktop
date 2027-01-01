// 定义双向 NDJSON-RPC v2 帧协议、单一信任边界解析器、白名单环境清洗器与丢帧告警限流器。
import Foundation
import SmartDesktopCore

/// 表示宿主通过 stdin 或 WASM Reactor ABI 向 Rust 插件发送的 v2 控制与交互帧。
public enum PluginOutboundFrame: Sendable {
    case initFrame(pluginId: String, intervalMs: Int, config: JSONObject, kv: [String: JSONValue])
    case tick(ts: Int64 = SystemClock().nowTimestampMs())
    case command(
        reqId: String,
        command: String,
        params: JSONObject,
        timeoutMs: Int,
        ts: Int64 = SystemClock().nowTimestampMs()
    )
    case cancel(reqId: String)
    case configUpdated(config: JSONObject, intervalMs: Int?)
    case ping(seq: Int64, ts: Int64)
    case shutdown(reason: String)

    /// 将当前出站帧编码为带尾部换行符的 UTF-8 NDJSON 字节数据。
    public func encodeNDJSONLine() throws -> Data {
        let payload = toJSONValue()
        let encoded = try JSONEncoder().encode(payload)
        var line = encoded
        line.append(CollectorsConstants.pluginNewlineByte)
        return line
    }

    /// 构造与 v2 线协议严格对齐的强类型 JSONValue 对象。
    private func toJSONValue() -> JSONValue {
        switch self {
        case let .initFrame(pluginId, intervalMs, config, kv):
            return .object([
                "v": .int(Int64(CollectorsConstants.pluginProtocolVersionV2)),
                "type": .string("init"),
                "pluginId": .string(pluginId),
                "intervalMs": .int(Int64(intervalMs)),
                "config": .object(config),
                "kv": .object(kv),
            ])
        case let .tick(ts):
            return .object([
                "v": .int(Int64(CollectorsConstants.pluginProtocolVersionV2)),
                "type": .string("tick"),
                "ts": .int(ts),
            ])
        case let .command(reqId, command, params, timeoutMs, ts):
            return .object([
                "v": .int(Int64(CollectorsConstants.pluginProtocolVersionV2)),
                "type": .string("command"),
                "reqId": .string(reqId),
                "command": .string(command),
                "params": .object(params),
                "timeoutMs": .int(Int64(timeoutMs)),
                "ts": .int(ts),
            ])
        case let .cancel(reqId):
            return .object([
                "v": .int(Int64(CollectorsConstants.pluginProtocolVersionV2)),
                "type": .string("cancel"),
                "reqId": .string(reqId),
            ])
        case let .configUpdated(config, intervalMs):
            var dict: JSONObject = [
                "v": .int(Int64(CollectorsConstants.pluginProtocolVersionV2)),
                "type": .string("config.updated"),
                "config": .object(config),
            ]
            if let intervalMs {
                dict["intervalMs"] = .int(Int64(intervalMs))
            }
            return .object(dict)
        case let .ping(seq, ts):
            return .object([
                "v": .int(Int64(CollectorsConstants.pluginProtocolVersionV2)),
                "type": .string("ping"),
                "seq": .int(seq),
                "ts": .int(ts),
            ])
        case let .shutdown(reason):
            return .object([
                "v": .int(Int64(CollectorsConstants.pluginProtocolVersionV2)),
                "type": .string("shutdown"),
                "reason": .string(reason),
            ])
        }
    }
}

/// 表示插件子进程通过 stdout 上报并已过单一信任边界校验的强类型入站帧。
public enum PluginInboundFrame: Sendable, Equatable {
    case ready(protocolVersion: Int, capabilities: [String])
    case signal(PluginSignalData)
    case response(reqId: String, ok: Bool, data: JSONValue?, errorCode: String?, errorMessage: String?)
    case kvSet(key: String, value: JSONValue)
    case kvDelete(key: String)
    case log(level: String, message: String, ts: Int64)
    case pong(seq: Int64, ts: Int64)
}

/// 在单一信任边界解析并校验兼容 v2 与 v1 的单行插件 NDJSON 帧。
public enum PluginNDJSONBoundaryParser {
    /// 一次性校验单行字节上限、JSON 结构、插件主题归属前缀与 manifest 白名单，兼容 v2 与 v1 信号帧。
    public static func parseLine(
        _ lineData: Data,
        pluginId: String,
        allowedTopics: Set<String>
    ) -> PluginSignalData? {
        guard case let .signal(frame)? = parseInboundFrame(
            lineData,
            pluginId: pluginId,
            allowedTopics: allowedTopics
        ) else {
            return nil
        }
        return frame
    }

    /// 一次性解码并校验单行插件 stdout NDJSON 帧，兼容 v2 全部控制数据帧与 v1 只读信号帧。
    public static func parseInboundFrame(
        _ lineData: Data,
        pluginId: String,
        allowedTopics: Set<String>
    ) -> PluginInboundFrame? {
        guard !lineData.isEmpty,
              lineData.count <= CollectorsConstants.pluginMaxNDJSONLineBytes,
              let root = try? JSONDecoder().decode(JSONValue.self, from: lineData),
              case let .object(dict) = root else {
            return nil
        }
        if let version = extractInt(dict["v"]) {
            guard version == CollectorsConstants.pluginProtocolVersionV2,
                  case let .string(frameType)? = dict["type"] else {
                return nil
            }
            return parseV2Frame(type: frameType, dict: dict, pluginId: pluginId, allowedTopics: allowedTopics)
        }
        return parseSignalObject(dict, pluginId: pluginId, allowedTopics: allowedTopics).map(PluginInboundFrame.signal)
    }

    /// 按 v2 帧类型分派解析 ready、signal、response、kv.set、kv.delete、log 与 pong 帧。
    private static func parseV2Frame(
        type: String,
        dict: JSONObject,
        pluginId: String,
        allowedTopics: Set<String>
    ) -> PluginInboundFrame? {
        switch type {
        case "signal":
            return parseSignalObject(dict, pluginId: pluginId, allowedTopics: allowedTopics)
                .map(PluginInboundFrame.signal)
        case "ready":
            return parseReadyObject(dict)
        case "response":
            return parseResponseObject(dict)
        case "kv.set":
            return parseKVSetObject(dict)
        case "kv.delete":
            return parseKVDeleteObject(dict)
        case "log":
            return parseLogObject(dict)
        case "pong":
            return parsePongObject(dict)
        default:
            return nil
        }
    }

    /// 校验并构造归属于目标插件且在 manifest 白名单中的信号帧模型。
    private static func parseSignalObject(
        _ dict: JSONObject,
        pluginId: String,
        allowedTopics: Set<String>
    ) -> PluginSignalData? {
        guard case let .string(topic)? = dict["topic"],
              let data = dict["data"],
              case .object = data,
              let ts = extractInt64(dict["ts"]),
              ts >= 0,
              PluginSignalTopicValidator.isTopic(topic, ownedBy: pluginId),
              allowedTopics.contains(topic) else {
            return nil
        }
        return PluginSignalData(topic: topic, data: data, ts: ts)
    }

    /// 解析插件启动就绪握手帧。
    private static func parseReadyObject(_ dict: JSONObject) -> PluginInboundFrame? {
        let version = extractInt(dict["protocolVersion"]) ?? CollectorsConstants.pluginProtocolVersionV2
        var capabilities: [String] = []
        if case let .array(items)? = dict["capabilities"] {
            capabilities = items.compactMap { item in
                if case let .string(value) = item {
                    return value
                }
                return nil
            }
        }
        return .ready(protocolVersion: version, capabilities: capabilities)
    }

    /// 解析双向命令执行结果的 response 帧。
    private static func parseResponseObject(_ dict: JSONObject) -> PluginInboundFrame? {
        guard case let .string(reqId)? = dict["reqId"],
              !reqId.isEmpty,
              case let .bool(ok)? = dict["ok"] else {
            return nil
        }
        var errCode: String?
        var errMessage: String?
        if case let .object(errorObj)? = dict["error"] {
            if case let .string(code)? = errorObj["code"] {
                errCode = code
            }
            if case let .string(message)? = errorObj["message"] {
                errMessage = message
            }
        }
        return .response(
            reqId: reqId,
            ok: ok,
            data: dict["data"],
            errorCode: errCode,
            errorMessage: errMessage
        )
    }

    /// 解析并校验键字节长度的宿主代管 kv.set 帧。
    private static func parseKVSetObject(_ dict: JSONObject) -> PluginInboundFrame? {
        guard case let .string(key)? = dict["key"],
              !key.isEmpty,
              key.utf8.count <= CollectorsConstants.pluginKVMaxKeyBytes,
              let value = dict["value"] else {
            return nil
        }
        return .kvSet(key: key, value: value)
    }

    /// 解析并校验键字节长度的宿主代管 kv.delete 帧。
    private static func parseKVDeleteObject(_ dict: JSONObject) -> PluginInboundFrame? {
        guard case let .string(key)? = dict["key"],
              !key.isEmpty,
              key.utf8.count <= CollectorsConstants.pluginKVMaxKeyBytes else {
            return nil
        }
        return .kvDelete(key: key)
    }

    /// 解析并校验日志级别与正文的 log 帧。
    private static func parseLogObject(_ dict: JSONObject) -> PluginInboundFrame? {
        guard case let .string(level)? = dict["level"],
              CollectorsConstants.pluginLogAllowedLevels.contains(level),
              case let .string(message)? = dict["message"] else {
            return nil
        }
        let ts = extractInt64(dict["ts"]) ?? SystemClock().nowTimestampMs()
        return .log(level: level, message: message, ts: max(0, ts))
    }

    /// 解析心跳响应 pong 帧。
    private static func parsePongObject(_ dict: JSONObject) -> PluginInboundFrame? {
        guard let seq = extractInt64(dict["seq"]) else {
            return nil
        }
        let ts = extractInt64(dict["ts"]) ?? SystemClock().nowTimestampMs()
        return .pong(seq: seq, ts: max(0, ts))
    }

    /// 从 JSONValue 中安全提取 Int 整数值。
    private static func extractInt(_ value: JSONValue?) -> Int? {
        guard case let .int(num)? = value else {
            return nil
        }
        return Int(num)
    }

    /// 从 JSONValue 中安全提取 Int64 整数值。
    private static func extractInt64(_ value: JSONValue?) -> Int64? {
        switch value {
        case let .int(num)?:
            return num
        case let .double(num)? where num.isFinite && num >= 0:
            return Int64(num)
        default:
            return nil
        }
    }
}

/// 清洗插件子进程环境变量，仅保留安全白名单键、补全常用 PATH 目录并注入插件标识与 v2 协议版本。
public enum PluginEnvironmentSanitizer {
    /// 基于宿主环境变量构造剥离一切敏感密钥并补全常用工具 PATH 的白名单子进程环境字典。
    public static func sanitizedEnvironment(
        from base: [String: String] = ProcessInfo.processInfo.environment,
        pluginId: String
    ) -> [String: String] {
        var result: [String: String] = [:]
        for key in CollectorsConstants.pluginEnvWhitelistKeys {
            if let value = base[key] {
                result[key] = value
            }
        }
        result[CollectorsConstants.pluginEnvPATHKey] = augmentPATH(base[CollectorsConstants.pluginEnvPATHKey])
        result[CollectorsConstants.pluginEnvPluginIdKey] = pluginId
        result[CollectorsConstants.pluginEnvProtocolVersionKey] = CollectorsConstants.pluginProtocolVersionV2String
        return result
    }

    /// 保留原有非空 PATH 条目顺序并按去重规则追加缺失的兜底工具目录。
    private static func augmentPATH(_ existing: String?) -> String {
        let separator = CollectorsConstants.pluginEnvPATHSeparator
        var entries: [String] = []
        var seen: Set<String> = []
        if let existing, !existing.isEmpty {
            for raw in existing.components(separatedBy: separator) where !raw.isEmpty {
                if seen.insert(raw).inserted {
                    entries.append(raw)
                }
            }
        }
        if entries.isEmpty {
            for dir in CollectorsConstants.pluginEnvDefaultSystemPATHDirectories where seen.insert(dir).inserted {
                entries.append(dir)
            }
        }
        for dir in CollectorsConstants.pluginEnvFallbackPATHDirectories where seen.insert(dir).inserted {
            entries.append(dir)
        }
        return entries.joined(separator: separator)
    }
}

/// 限制单插件丢帧告警频率在每分钟最多三条以防坏插件刷屏污染日志。
struct PluginDropWarningRateLimiter {
    private var timestamps: [TimeInterval] = []
    private let maxCount: Int
    private let windowSeconds: TimeInterval

    /// 使用窗口上限条数与统计时间窗构造丢帧告警限流器。
    init(
        maxCount: Int = CollectorsConstants.pluginDropWarnMaxPerMinute,
        windowSeconds: TimeInterval = CollectorsConstants.pluginDropWarnWindowSeconds
    ) {
        self.maxCount = maxCount
        self.windowSeconds = windowSeconds
    }

    /// 在给定时刻判定是否允许再记录一条丢帧告警并更新滑动窗口记录。
    mutating func allow(at nowSeconds: TimeInterval) -> Bool {
        let cutoff = nowSeconds - windowSeconds
        timestamps.removeAll { $0 < cutoff }
        guard timestamps.count < maxCount else {
            return false
        }
        timestamps.append(nowSeconds)
        return true
    }
}
