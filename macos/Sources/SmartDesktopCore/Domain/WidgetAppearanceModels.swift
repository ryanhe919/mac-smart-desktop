// 定义组件级七套视觉预设、模糊感背景图配置、光学元数据与边界校验器契约模型。
import Foundation

/// 枚举七套克制高级的组件视觉风格预设。
public enum WidgetStylePreset: String, Codable, Sendable, CaseIterable, Equatable {
    case liquidGlass = "liquid_glass"
    case frostedPhoto = "frosted_photo"
    case auroraMesh = "aurora_mesh"
    case tintedFrost = "tinted_frost"
    case editorialMono = "editorial_mono"
    case warmPaper = "warm_paper"
    case neonTelemetry = "neon_telemetry"
}

/// 标识组件外层宿主渲染的背景表面图层类型。
public enum WidgetBackdropKind: String, Codable, Sendable, CaseIterable, Equatable {
    case none
    case image
    case mesh
    case solid
}

/// 标识受控组件背景图片资产的四大合规来源。
public enum WidgetBackdropImageSource: String, Codable, Sendable, CaseIterable, Equatable {
    case builtin
    case userFile = "user_file"
    case aiGenerated = "ai_generated"
    case pluginSignal = "plugin_signal"
}

/// 标识主色 WCAG 可读性护盾遮罩的强度档位。
public enum WidgetBackdropScrimStrength: String, Codable, Sendable, CaseIterable, Equatable {
    case auto
    case light
    case medium
    case strong
}

/// 标识卡片级前景墨水极性策略以驱动沙箱自适应文字反色。
public enum WidgetInkMode: String, Codable, Sendable, CaseIterable, Equatable {
    case auto
    case system
    case forceLight = "force_light"
    case forceDark = "force_dark"
}

/// 标识小组件外层边框的视觉表现风格。
public enum WidgetBorderStyle: String, Codable, Sendable, CaseIterable, Equatable {
    case specular
    case hairline
    case glow
    case none
}

/// 标识与原生玻璃底座同频联动的组件外圆角档位。
public enum WidgetCornerStyle: String, Codable, Sendable, CaseIterable, Equatable {
    case `default`
    case compact
    case sharp
}

/// 标识组件内部留白与排版间距的密度档位。
public enum WidgetDensity: String, Codable, Sendable, CaseIterable, Equatable {
    case compact
    case comfortable
    case spacious
}

/// 表示背景图片对象定位使用的百分比焦点坐标。
public struct WidgetBackdropFocalPoint: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double

    /// 使用水平与垂直百分比坐标初始化背景图焦点。
    public init(
        x: Double = CoreConstants.widgetBackdropDefaultFocalPoint,
        y: Double = CoreConstants.widgetBackdropDefaultFocalPoint
    ) {
        self.x = x
        self.y = y
    }

    /// 解码并校验焦点坐标均位于 0 到 100 有限闭区间内。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedX = try container.decode(Double.self, forKey: .x)
        let decodedY = try container.decode(Double.self, forKey: .y)
        guard WidgetAppearanceValidator.isInRange(
                  decodedX,
                  min: CoreConstants.widgetBackdropMinFocalPoint,
                  max: CoreConstants.widgetBackdropMaxFocalPoint
              ),
              WidgetAppearanceValidator.isInRange(
                  decodedY,
                  min: CoreConstants.widgetBackdropMinFocalPoint,
                  max: CoreConstants.widgetBackdropMaxFocalPoint
              ) else {
            throw DecodingError.dataCorruptedError(
                forKey: .x,
                in: container,
                debugDescription: "WidgetBackdropFocalPoint coordinates must be within 0...100"
            )
        }
        x = decodedX
        y = decodedY
    }
}

/// 封装模糊感背景图片资产引用、调节参数与一次性提取的光学元数据。
public struct WidgetBackdropImageConfig: Codable, Sendable, Equatable {
    public var source: WidgetBackdropImageSource
    public var assetRef: String
    public var focalPoint: WidgetBackdropFocalPoint?
    public var blurRadiusPx: Double?
    public var opacity: Double?
    public var scrimStrength: WidgetBackdropScrimStrength?
    public var scrimOpacityFloor: Double?
    public var vignette: Double?
    public var dominantColor: String?
    public var avgLuminance: Double?
    public var p90Luminance: Double?
    public var prompt: String?

    /// 使用背景图来源、资产引用及可选光学调节参数初始化背景图片配置。
    public init(
        source: WidgetBackdropImageSource,
        assetRef: String,
        focalPoint: WidgetBackdropFocalPoint? = nil,
        blurRadiusPx: Double? = nil,
        opacity: Double? = nil,
        scrimStrength: WidgetBackdropScrimStrength? = nil,
        scrimOpacityFloor: Double? = nil,
        vignette: Double? = nil,
        dominantColor: String? = nil,
        avgLuminance: Double? = nil,
        p90Luminance: Double? = nil,
        prompt: String? = nil
    ) {
        self.source = source
        self.assetRef = assetRef
        self.focalPoint = focalPoint
        self.blurRadiusPx = blurRadiusPx
        self.opacity = opacity
        self.scrimStrength = scrimStrength
        self.scrimOpacityFloor = scrimOpacityFloor
        self.vignette = vignette
        self.dominantColor = dominantColor
        self.avgLuminance = avgLuminance
        self.p90Luminance = p90Luminance
        self.prompt = prompt
    }

    /// 在解码信任边界校验背景图片引用、模糊半径、不透明度与 WCAG 护盾下限。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let candidate = try WidgetBackdropImageConfig(
            source: container.decode(WidgetBackdropImageSource.self, forKey: .source),
            assetRef: container.decode(String.self, forKey: .assetRef),
            focalPoint: container.decodeIfPresent(WidgetBackdropFocalPoint.self, forKey: .focalPoint),
            blurRadiusPx: container.decodeIfPresent(Double.self, forKey: .blurRadiusPx),
            opacity: container.decodeIfPresent(Double.self, forKey: .opacity),
            scrimStrength: container.decodeIfPresent(WidgetBackdropScrimStrength.self, forKey: .scrimStrength),
            scrimOpacityFloor: container.decodeIfPresent(Double.self, forKey: .scrimOpacityFloor),
            vignette: container.decodeIfPresent(Double.self, forKey: .vignette),
            dominantColor: container.decodeIfPresent(String.self, forKey: .dominantColor),
            avgLuminance: container.decodeIfPresent(Double.self, forKey: .avgLuminance),
            p90Luminance: container.decodeIfPresent(Double.self, forKey: .p90Luminance),
            prompt: container.decodeIfPresent(String.self, forKey: .prompt)
        )
        do {
            try WidgetAppearanceValidator.validateOwnFields(candidate)
            self = candidate
        } catch {
            throw DecodingError.dataCorruptedError(
                forKey: .assetRef,
                in: container,
                debugDescription: error.localizedDescription
            )
        }
    }
}

/// 封装零图片依赖的极光柔光网多色团径向渐变配置。
public struct WidgetBackdropMeshConfig: Codable, Sendable, Equatable {
    public var colors: [String]?
    public var angleDeg: Double?
    public var intensity: Double?

    /// 使用可选色团数组、渐变角度与色彩强度初始化极光网格配置。
    public init(
        colors: [String]? = nil,
        angleDeg: Double? = nil,
        intensity: Double? = nil
    ) {
        self.colors = colors
        self.angleDeg = angleDeg
        self.intensity = intensity
    }

    /// 在解码信任边界校验极光色团数量、十六进制格式、角度与强度闭区间。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let candidate = try WidgetBackdropMeshConfig(
            colors: container.decodeIfPresent([String].self, forKey: .colors),
            angleDeg: container.decodeIfPresent(Double.self, forKey: .angleDeg),
            intensity: container.decodeIfPresent(Double.self, forKey: .intensity)
        )
        do {
            self = try WidgetAppearanceValidator.validatedMesh(candidate)
        } catch {
            throw DecodingError.dataCorruptedError(
                forKey: .colors,
                in: container,
                debugDescription: error.localizedDescription
            )
        }
    }
}

/// 封装渲染在小组件内容层之后的统一背景层配置。
public struct WidgetBackdropConfig: Codable, Sendable, Equatable {
    public var kind: WidgetBackdropKind
    public var image: WidgetBackdropImageConfig?
    public var mesh: WidgetBackdropMeshConfig?
    public var solidColor: String?

    /// 使用背景类型与对应可选图片、网格或实色参数初始化背景配置。
    public init(
        kind: WidgetBackdropKind,
        image: WidgetBackdropImageConfig? = nil,
        mesh: WidgetBackdropMeshConfig? = nil,
        solidColor: String? = nil
    ) {
        self.kind = kind
        self.image = image
        self.mesh = mesh
        self.solidColor = solidColor
    }

    /// 在解码信任边界校验背景类型与可选实色十六进制格式。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let candidate = try WidgetBackdropConfig(
            kind: container.decode(WidgetBackdropKind.self, forKey: .kind),
            image: container.decodeIfPresent(WidgetBackdropImageConfig.self, forKey: .image),
            mesh: container.decodeIfPresent(WidgetBackdropMeshConfig.self, forKey: .mesh),
            solidColor: container.decodeIfPresent(String.self, forKey: .solidColor)
        )
        do {
            try WidgetAppearanceValidator.validateOwnFields(candidate)
            self = candidate
        } catch {
            throw DecodingError.dataCorruptedError(
                forKey: .kind,
                in: container,
                debugDescription: error.localizedDescription
            )
        }
    }
}

/// 封装小组件眉标、顶部饰条、微噪点与光标追光等细粒度装饰开关。
public struct WidgetDecorationsConfig: Codable, Sendable, Equatable {
    public var showEyebrow: Bool?
    public var topAccentBar: Bool?
    public var grainOverlay: Bool?
    public var cursorSpecular: Bool?

    /// 使用各项可选表面装饰开关初始化组件装饰配置。
    public init(
        showEyebrow: Bool? = nil,
        topAccentBar: Bool? = nil,
        grainOverlay: Bool? = nil,
        cursorSpecular: Bool? = nil
    ) {
        self.showEyebrow = showEyebrow
        self.topAccentBar = topAccentBar
        self.grainOverlay = grainOverlay
        self.cursorSpecular = cursorSpecular
    }
}

/// 封装与组件内容正交的完整单卡视觉外观契约模型，省略时回退液态清玻璃。
public struct WidgetAppearance: Codable, Sendable, Equatable {
    public var preset: WidgetStylePreset?
    public var backdrop: WidgetBackdropConfig?
    public var inkMode: WidgetInkMode?
    public var accentOverride: String?
    public var surfaceOpacity: Double?
    public var borderStyle: WidgetBorderStyle?
    public var cornerStyle: WidgetCornerStyle?
    public var density: WidgetDensity?
    public var decorations: WidgetDecorationsConfig?

    /// 使用可选预设、背景、墨水、强调色、边框、圆角、密度与装饰配置初始化组件外观模型。
    public init(
        preset: WidgetStylePreset? = nil,
        backdrop: WidgetBackdropConfig? = nil,
        inkMode: WidgetInkMode? = nil,
        accentOverride: String? = nil,
        surfaceOpacity: Double? = nil,
        borderStyle: WidgetBorderStyle? = nil,
        cornerStyle: WidgetCornerStyle? = nil,
        density: WidgetDensity? = nil,
        decorations: WidgetDecorationsConfig? = nil
    ) {
        self.preset = preset
        self.backdrop = backdrop
        self.inkMode = inkMode
        self.accentOverride = accentOverride
        self.surfaceOpacity = surfaceOpacity
        self.borderStyle = borderStyle
        self.cornerStyle = cornerStyle
        self.density = density
        self.decorations = decorations
    }

    /// 在解码信任边界校验强调色覆盖与表面不透明度乘子等全量外观约束。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let candidate = try WidgetAppearance(
            preset: container.decodeIfPresent(WidgetStylePreset.self, forKey: .preset),
            backdrop: container.decodeIfPresent(WidgetBackdropConfig.self, forKey: .backdrop),
            inkMode: container.decodeIfPresent(WidgetInkMode.self, forKey: .inkMode),
            accentOverride: container.decodeIfPresent(String.self, forKey: .accentOverride),
            surfaceOpacity: container.decodeIfPresent(Double.self, forKey: .surfaceOpacity),
            borderStyle: container.decodeIfPresent(WidgetBorderStyle.self, forKey: .borderStyle),
            cornerStyle: container.decodeIfPresent(WidgetCornerStyle.self, forKey: .cornerStyle),
            density: container.decodeIfPresent(WidgetDensity.self, forKey: .density),
            decorations: container.decodeIfPresent(WidgetDecorationsConfig.self, forKey: .decorations)
        )
        do {
            try WidgetAppearanceValidator.validateOwnFields(candidate)
            self = candidate
        } catch {
            throw DecodingError.dataCorruptedError(
                forKey: .preset,
                in: container,
                debugDescription: error.localizedDescription
            )
        }
    }

    /// 返回当前外观引用的非空背景图资产标识供孤儿资产垃圾回收保护使用。
    public var referencedBackdropAssetRef: String? {
        guard let image = backdrop?.image, !image.assetRef.isEmpty else {
            return nil
        }
        return image.assetRef
    }
}
