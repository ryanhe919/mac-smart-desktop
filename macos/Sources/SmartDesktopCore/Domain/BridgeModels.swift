// 定义 Native 与 Web 双向 Bridge 请求封包、主题状态、窗口模式与交互热区模型。
import Foundation

/// 标识桌面画布窗口当前所处的双态工作模式。
public enum WindowMode: String, Codable, Sendable, Equatable {
    case desktop = "desktop"
    case hud = "hud"
}

/// 标识 macOS 系统当前生效的明暗外观模式。
public enum AppearanceMode: String, Codable, Sendable, Equatable {
    case dark = "dark"
    case light = "light"
}

/// 标识桌面壁纸经采样分类后的视觉色调档位。
public enum WallpaperTone: String, Codable, Sendable, Equatable {
    case dark = "dark"
    case light = "light"
    case vibrant = "vibrant"
}

/// 标识交互热区在原生玻璃背板层中映射的液态玻璃材质风格。
public enum HitRegionGlassStyle: String, Codable, Sendable, Equatable {
    case clear = "clear"
    case regular = "regular"
    case none = "none"
}

/// 封装原生外观监听模块采集并同步给画布的主题与无障碍状态。
public struct ThemeState: Codable, Sendable, Equatable {
    public let appearance: AppearanceMode
    public let accentColor: String
    public let wallpaperTone: WallpaperTone
    public let wallpaperLuminance: Double
    public let reducedTransparency: Bool
    public let reducedMotion: Bool

    /// 使用外观、强调色、壁纸感知结果与无障碍状态初始化主题状态。
    public init(
        appearance: AppearanceMode,
        accentColor: String,
        wallpaperTone: WallpaperTone,
        wallpaperLuminance: Double,
        reducedTransparency: Bool,
        reducedMotion: Bool
    ) {
        self.appearance = appearance
        self.accentColor = accentColor
        self.wallpaperTone = wallpaperTone
        self.wallpaperLuminance = wallpaperLuminance
        self.reducedTransparency = reducedTransparency
        self.reducedMotion = reducedMotion
    }

    /// 返回适用于暗色桌面的默认初始主题状态。
    public static var defaultDark: ThemeState {
        ThemeState(
            appearance: .dark,
            accentColor: CoreConstants.defaultDarkAccentHex,
            wallpaperTone: .dark,
            wallpaperLuminance: CoreConstants.defaultWallpaperLuminance,
            reducedTransparency: false,
            reducedMotion: false
        )
    }
}

/// 表示画布上报给原生点击穿透与玻璃底座同步层的相对视口左上角矩形热区。
public struct HitRegion: Codable, Sendable, Equatable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double
    public let id: String?
    public let cornerRadius: Double?
    public let glassStyle: HitRegionGlassStyle?
    public let tintColor: String?
    public let isHovered: Bool?

    /// 使用视口坐标、非负宽高及可选原生玻璃与悬浮同步属性初始化交互热区。
    public init(
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        id: String? = nil,
        cornerRadius: Double? = nil,
        glassStyle: HitRegionGlassStyle? = nil,
        tintColor: String? = nil,
        isHovered: Bool? = nil
    ) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.id = id
        self.cornerRadius = cornerRadius
        self.glassStyle = glassStyle
        self.tintColor = tintColor
        self.isHovered = isHovered
    }

    /// 解码并校验交互热区的几何边界与可选原生玻璃及悬浮同步属性。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedX = try container.decode(Double.self, forKey: .x)
        let decodedY = try container.decode(Double.self, forKey: .y)
        let decodedWidth = try container.decode(Double.self, forKey: .width)
        let decodedHeight = try container.decode(Double.self, forKey: .height)
        guard decodedX.isFinite, decodedY.isFinite,
              decodedWidth.isFinite, decodedHeight.isFinite,
              decodedWidth >= 0, decodedHeight >= 0 else {
            throw DecodingError.dataCorruptedError(
                forKey: .width,
                in: container,
                debugDescription: "HitRegion requires finite coordinates and non-negative dimensions"
            )
        }
        let decodedId = try container.decodeIfPresent(String.self, forKey: .id)
        let decodedRadius = try container.decodeIfPresent(Double.self, forKey: .cornerRadius)
        let decodedTintColor = try container.decodeIfPresent(String.self, forKey: .tintColor)
        try Self.validateOptionalAttributes(
            id: decodedId,
            cornerRadius: decodedRadius,
            tintColor: decodedTintColor,
            in: container
        )
        x = decodedX
        y = decodedY
        width = decodedWidth
        height = decodedHeight
        id = decodedId
        cornerRadius = decodedRadius
        glassStyle = try container.decodeIfPresent(HitRegionGlassStyle.self, forKey: .glassStyle)
        tintColor = decodedTintColor
        isHovered = try container.decodeIfPresent(Bool.self, forKey: .isHovered)
    }

    /// 校验交互热区可选标识长度、圆角范围与六位十六进制微染色值格式。
    private static func validateOptionalAttributes(
        id: String?,
        cornerRadius: Double?,
        tintColor: String?,
        in container: KeyedDecodingContainer<CodingKeys>
    ) throws {
        if let id, id.isEmpty || id.count > CoreConstants.maxHitRegionIdLength {
            throw DecodingError.dataCorruptedError(
                forKey: .id,
                in: container,
                debugDescription: "HitRegion id length out of bounds"
            )
        }
        if let cornerRadius,
           !cornerRadius.isFinite || cornerRadius < 0 || cornerRadius > CoreConstants.maxHitRegionCornerRadius {
            throw DecodingError.dataCorruptedError(
                forKey: .cornerRadius,
                in: container,
                debugDescription: "HitRegion cornerRadius out of bounds"
            )
        }
        if let tintColor,
           tintColor.count != CoreConstants.hexColorLength
               || tintColor.range(of: CoreConstants.hexColorRegexPattern, options: .regularExpression) == nil {
            throw DecodingError.dataCorruptedError(
                forKey: .tintColor,
                in: container,
                debugDescription: "HitRegion tintColor must match #RRGGBB"
            )
        }
    }

    /// 定义交互热区编解码使用的 JSON 字段键名。
    private enum CodingKeys: String, CodingKey {
        case x
        case y
        case width
        case height
        case id
        case cornerRadius
        case glassStyle
        case tintColor
        case isHovered
    }
}

/// 表示从 Web 画布发送到原生边界的统一 Bridge RPC 请求封包。
public struct BridgeRequest: Codable, Sendable, Equatable {
    public let kind: String
    public let id: String
    public let method: String
    public let params: JSONObject?

    /// 使用请求关联标识、方法名与可选参数对象初始化请求封包。
    public init(id: String, method: String, params: JSONObject? = nil) {
        kind = CoreConstants.bridgeEnvelopeRequestKind
        self.id = id
        self.method = method
        self.params = params
    }

    /// 解码并校验入站 Bridge 请求封包的协议格式合法性。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedKind = try container.decode(String.self, forKey: .kind)
        guard decodedKind == CoreConstants.bridgeEnvelopeRequestKind else {
            throw DecodingError.dataCorruptedError(
                forKey: .kind,
                in: container,
                debugDescription: "BridgeRequest kind must be 'request'"
            )
        }
        let decodedId = try container.decode(String.self, forKey: .id)
        guard !decodedId.isEmpty, decodedId.count <= CoreConstants.maxRequestIdLength else {
            throw DecodingError.dataCorruptedError(
                forKey: .id,
                in: container,
                debugDescription: "BridgeRequest id length out of bounds"
            )
        }
        let decodedMethod = try container.decode(String.self, forKey: .method)
        guard decodedMethod.range(
            of: CoreConstants.bridgeMethodRegexPattern,
            options: .regularExpression
        ) != nil else {
            throw DecodingError.dataCorruptedError(
                forKey: .method,
                in: container,
                debugDescription: "BridgeRequest method has invalid format"
            )
        }
        let decodedParams: JSONObject? = container.contains(.params)
            ? try container.decode(JSONObject.self, forKey: .params)
            : nil
        kind = decodedKind
        id = decodedId
        method = decodedMethod
        params = decodedParams
    }

    /// 将 Bridge 请求封包编码为符合契约的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(id, forKey: .id)
        try container.encode(method, forKey: .method)
        try container.encodeIfPresent(params, forKey: .params)
    }

    /// 定义 Bridge 请求封包编解码使用的 JSON 字段键名。
    private enum CodingKeys: String, CodingKey {
        case kind
        case id
        case method
        case params
    }
}
