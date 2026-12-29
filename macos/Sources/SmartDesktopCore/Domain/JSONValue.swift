// 提供强类型并发安全的通用 JSON 值表示与编解码转换能力。
import Foundation

/// 标识以字符串为键的通用 JSON 对象字典别名。
public typealias JSONObject = [String: JSONValue]

/// 表示符合 JSON 规范的可编解码并发安全值类型。
public enum JSONValue: Codable, Sendable, Equatable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object(JSONObject)

    /// 从任意 JSON 单值容器解码对应的强类型 JSON 值。
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int64.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode(JSONObject.self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
        }
    }

    /// 将当前 JSON 值编码回目标编码器。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null:
            try container.encodeNil()
        case let .bool(value):
            try container.encode(value)
        case let .int(value):
            try container.encode(value)
        case let .double(value):
            try container.encode(value)
        case let .string(value):
            try container.encode(value)
        case let .array(value):
            try container.encode(value)
        case let .object(value):
            try container.encode(value)
        }
    }

    /// 若当前值为对象类型则返回对应键值字典。
    public var objectValue: JSONObject? {
        if case let .object(dictionary) = self {
            return dictionary
        }
        return nil
    }

    /// 将任意可编码对象转换为通用 JSON 对象字典。
    public static func encodeToObject<T: Encodable>(_ value: T) throws -> JSONObject {
        let data = try JSONEncoder().encode(value)
        let decoded = try JSONDecoder().decode(JSONValue.self, from: data)
        guard case let .object(object) = decoded else {
            throw SmartDesktopError.internalError("Encoded payload must be a JSON object")
        }
        return object
    }

    /// 将通用 JSON 对象字典解码为指定的强类型模型。
    public static func decodeObject<T: Decodable>(_ type: T.Type, from object: JSONObject) throws -> T {
        let data = try JSONEncoder().encode(JSONValue.object(object))
        return try JSONDecoder().decode(type, from: data)
    }
}
