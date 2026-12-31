// 定义 v2 双向 Rust 插件声明式字段规格、指令契约模型与极简轻量参数校验器。
import Foundation

/// 标识插件指令参数与 Inspector 配置表单共享的六类原子字段类型。
public enum PluginFieldType: String, Codable, Sendable, CaseIterable, Equatable {
    case string
    case integer
    case number
    case boolean
    case `enum`
    case path
}

/// 声明单个插件指令参数或配置项的键名、标签、类型及可选约束条件。
public struct PluginFieldSpec: Codable, Sendable, Equatable {
    public let key: String
    public let label: String
    public let type: PluginFieldType
    public let required: Bool?
    public let defaultValue: JSONValue?
    public let min: Double?
    public let max: Double?
    public let options: [String]?
    public let description: String?

    /// 使用字段键名、展示标签、类型及可选必填、默认值、数值范围与枚举项初始化字段规格。
    public init(
        key: String,
        label: String,
        type: PluginFieldType,
        required: Bool? = nil,
        defaultValue: JSONValue? = nil,
        min: Double? = nil,
        max: Double? = nil,
        options: [String]? = nil,
        description: String? = nil
    ) {
        self.key = key
        self.label = label
        self.type = type
        self.required = required
        self.defaultValue = defaultValue
        self.min = min
        self.max = max
        self.options = options
        self.description = description
    }
}

/// 声明 v2 Rust 插件对外暴露的单条双向交互指令规格、写操作标记与参数契约。
public struct PluginCommandSpec: Codable, Sendable, Equatable {
    public let name: String
    public let label: String
    public let description: String?
    public let mutating: Bool?
    public let paramsSchema: [PluginFieldSpec]?
    public let timeoutMs: Int?

    /// 使用指令名、展示标签、可选说明、写操作标记、参数规格与超时配置初始化指令模型。
    public init(
        name: String,
        label: String,
        description: String? = nil,
        mutating: Bool? = nil,
        paramsSchema: [PluginFieldSpec]? = nil,
        timeoutMs: Int? = nil
    ) {
        self.name = name
        self.label = label
        self.description = description
        self.mutating = mutating
        self.paramsSchema = paramsSchema
        self.timeoutMs = timeoutMs
    }
}

/// 在单一信任边界依据声明式 PluginFieldSpec 轻量校验插件指令参数与配置对象。
public enum PluginFieldValidator {
    /// 逐项校验输入键值对象是否满足全部字段规格的类型、必填、数值上下界与枚举白名单约束。
    public static func validate(values: JSONObject, against specs: [PluginFieldSpec]) throws {
        for spec in specs {
            guard let rawValue = values[spec.key], rawValue != .null else {
                if spec.required == true {
                    throw SmartDesktopError.invalidParams("Missing required field '\(spec.key)'")
                }
                continue
            }
            try validateValue(rawValue, against: spec)
        }
    }

    /// 校验单个非空 JSONValue 是否符合目标字段规格声明的类型、数值区间与枚举选项。
    private static func validateValue(_ value: JSONValue, against spec: PluginFieldSpec) throws {
        switch spec.type {
        case .string:
            guard case .string = value else {
                throw SmartDesktopError.invalidParams("Field '\(spec.key)' must be a string")
            }
        case .path:
            guard case let .string(path) = value, !path.isEmpty else {
                throw SmartDesktopError.invalidParams("Field '\(spec.key)' must be a non-empty path")
            }
        case .boolean:
            guard case .bool = value else {
                throw SmartDesktopError.invalidParams("Field '\(spec.key)' must be a boolean")
            }
        case .integer:
            guard case let .int(intValue) = value else {
                throw SmartDesktopError.invalidParams("Field '\(spec.key)' must be an integer")
            }
            try validateNumericBounds(Double(intValue), against: spec)
        case .number:
            try validateNumberValue(value, against: spec)
        case .enum:
            try validateEnumValue(value, against: spec)
        }
    }

    /// 校验浮点数或整数值有限且满足字段规格声明的 min/max 闭区间。
    private static func validateNumberValue(_ value: JSONValue, against spec: PluginFieldSpec) throws {
        let number: Double
        switch value {
        case let .int(intVal):
            number = Double(intVal)
        case let .double(doubleVal) where doubleVal.isFinite:
            number = doubleVal
        default:
            throw SmartDesktopError.invalidParams("Field '\(spec.key)' must be a finite number")
        }
        try validateNumericBounds(number, against: spec)
    }

    /// 校验数值满足可选最小与最大闭区间边界。
    private static func validateNumericBounds(_ number: Double, against spec: PluginFieldSpec) throws {
        if let minVal = spec.min, number < minVal {
            throw SmartDesktopError.invalidParams("Field '\(spec.key)' must be >= \(minVal)")
        }
        if let maxVal = spec.max, number > maxVal {
            throw SmartDesktopError.invalidParams("Field '\(spec.key)' must be <= \(maxVal)")
        }
    }

    /// 校验枚举字段值为字符串且命中声明的允许选项列表。
    private static func validateEnumValue(_ value: JSONValue, against spec: PluginFieldSpec) throws {
        guard case let .string(str) = value else {
            throw SmartDesktopError.invalidParams("Field '\(spec.key)' must be an enum string")
        }
        if let options = spec.options, !options.isEmpty, !options.contains(str) {
            throw SmartDesktopError.invalidParams("Field '\(spec.key)' value '\(str)' is not in allowed options")
        }
    }
}
