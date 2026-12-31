// 扩展 AgentStepCodec 在单一信任边界解析并校验第 16 号外观工具 style_widget 的强类型参数。
import Foundation
import SmartDesktopCore

/// 为 AgentStepCodec 扩展组件级视觉预设、背景图与护盾边界参数的单边界解码校验能力。
extension AgentStepCodec {
    /// 校验并构造第 16 号原子工具 style_widget 的强类型参数模型。
    static func decodeStyleWidget(from raw: RawToolArguments) throws -> AgentToolArguments {
        let widgetId = try requiredWidgetId(from: raw, tool: .styleWidget)
        let enums = try decodeStyleEnums(from: raw)
        let numbers = try decodeStyleNumbers(from: raw)
        let accentOverride = try decodeOptionalAccentHex(raw.accentOverride)
        let aiPrompt = optionalNonEmptyText(raw.aiBackdropPrompt).map {
            String($0.prefix(CoreConstants.widgetAssetMaxPromptLength))
        }
        let builtinId = optionalNonEmptyText(raw.builtinAssetId).map {
            String($0.prefix(CoreConstants.widgetAssetMaxRefLength))
        }
        let decorations = raw.decorations.map {
            WidgetDecorationsConfig(
                showEyebrow: $0.showEyebrow,
                topAccentBar: $0.topAccentBar,
                grainOverlay: $0.grainOverlay,
                cursorSpecular: $0.cursorSpecular
            )
        }
        return .styleWidget(
            AgentStyleWidgetArguments(
                widgetId: widgetId,
                preset: enums.preset,
                backdropKind: enums.backdropKind,
                aiBackdropPrompt: aiPrompt,
                builtinAssetId: builtinId,
                blurRadiusPx: numbers.blurRadiusPx,
                opacity: numbers.opacity,
                scrimStrength: enums.scrimStrength,
                scrimOpacityFloor: numbers.scrimOpacityFloor,
                inkMode: enums.inkMode,
                accentOverride: accentOverride,
                borderStyle: enums.borderStyle,
                cornerStyle: enums.cornerStyle,
                density: enums.density,
                decorations: decorations,
                clearBackdrop: raw.clearBackdrop
            )
        )
    }

    /// 校验并解码 style_widget 全部七项外观枚举字段。
    private static func decodeStyleEnums(from raw: RawToolArguments) throws -> DecodedStyleEnums {
        try DecodedStyleEnums(
            preset: decodeOptionalEnum(WidgetStylePreset.self, raw: raw.preset, field: "preset"),
            backdropKind: decodeOptionalEnum(WidgetBackdropKind.self, raw: raw.backdropKind, field: "backdropKind"),
            scrimStrength: decodeOptionalEnum(
                WidgetBackdropScrimStrength.self,
                raw: raw.scrimStrength,
                field: "scrimStrength"
            ),
            inkMode: decodeOptionalEnum(WidgetInkMode.self, raw: raw.inkMode, field: "inkMode"),
            borderStyle: decodeOptionalEnum(WidgetBorderStyle.self, raw: raw.borderStyle, field: "borderStyle"),
            cornerStyle: decodeOptionalEnum(WidgetCornerStyle.self, raw: raw.cornerStyle, field: "cornerStyle"),
            density: decodeOptionalEnum(WidgetDensity.self, raw: raw.density, field: "density")
        )
    }

    /// 校验并解码 style_widget 的模糊半径、背景不透明度与护盾下限数值参数。
    private static func decodeStyleNumbers(from raw: RawToolArguments) throws -> DecodedStyleNumbers {
        let blur = try decodeOptionalRange(
            raw.blurRadiusPx,
            min: CoreConstants.widgetBackdropMinBlurRadiusPx,
            max: CoreConstants.widgetBackdropMaxBlurRadiusPx,
            field: "blurRadiusPx"
        )
        let opacity = try decodeOptionalRange(
            raw.opacity,
            min: CoreConstants.widgetBackdropMinOpacity,
            max: CoreConstants.widgetBackdropMaxOpacity,
            field: "opacity"
        )
        let scrimFloor = try decodeOptionalRange(
            raw.scrimOpacityFloor,
            min: CoreConstants.widgetBackdropMinScrimOpacityFloor,
            max: CoreConstants.widgetBackdropMaxScrimOpacityFloor,
            field: "scrimOpacityFloor"
        )
        return DecodedStyleNumbers(blurRadiusPx: blur, opacity: opacity, scrimOpacityFloor: scrimFloor)
    }

    /// 校验可选枚举原始值并在非空且非法时抛出大模型非法输出错误。
    private static func decodeOptionalEnum<T: RawRepresentable>(
        _ type: T.Type,
        raw: String?,
        field: String
    ) throws -> T? where T.RawValue == String {
        guard let text = optionalNonEmptyText(raw) else {
            return nil
        }
        guard let value = T(rawValue: text.lowercased()) else {
            throw SmartDesktopError.llmInvalidOutput("Tool 'style_widget' has invalid \(field) '\(text)'")
        }
        return value
    }

    /// 校验可选六位十六进制强调色覆盖值格式并在非法时抛出错误。
    private static func decodeOptionalAccentHex(_ raw: String?) throws -> String? {
        guard let text = optionalNonEmptyText(raw) else {
            return nil
        }
        guard WidgetAppearanceValidator.isValidHexColor(text) else {
            throw SmartDesktopError.llmInvalidOutput("Tool 'style_widget' accentOverride '\(text)' must match #RRGGBB")
        }
        return text.uppercased()
    }

    /// 校验可选数值参数位于指定闭区间内，超界时抛出大模型非法输出错误。
    private static func decodeOptionalRange(
        _ value: Double?,
        min lower: Double,
        max upper: Double,
        field: String
    ) throws -> Double? {
        guard let value else {
            return nil
        }
        guard WidgetAppearanceValidator.isInRange(value, min: lower, max: upper) else {
            throw SmartDesktopError.llmInvalidOutput("Tool 'style_widget' \(field) must be within \(lower)...\(upper)")
        }
        return value
    }
}

/// 暂存单边界解码完成的七项组件外观枚举值。
private struct DecodedStyleEnums {
    let preset: WidgetStylePreset?
    let backdropKind: WidgetBackdropKind?
    let scrimStrength: WidgetBackdropScrimStrength?
    let inkMode: WidgetInkMode?
    let borderStyle: WidgetBorderStyle?
    let cornerStyle: WidgetCornerStyle?
    let density: WidgetDensity?
}

/// 暂存单边界解码完成的模糊半径、不透明度与护盾下限数值。
private struct DecodedStyleNumbers {
    let blurRadiusPx: Double?
    let opacity: Double?
    let scrimOpacityFloor: Double?
}
