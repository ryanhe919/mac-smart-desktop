// 在单一信任边界对组件级外观配置与背景图光学参数执行数值区间与色值格式校验。
import Foundation

/// 提供组件外观模型全量字段与背景图 WCAG 护盾下限的边界校验工具集。
public enum WidgetAppearanceValidator {
    /// 校验组件外观配置的全部子项边界并在全部合法时返回强类型外观模型。
    public static func validated(_ appearance: WidgetAppearance) throws -> WidgetAppearance {
        var copy = appearance
        if let backdrop = appearance.backdrop {
            copy.backdrop = try validatedBackdrop(backdrop)
        }
        try validateOwnFields(copy)
        return copy
    }

    /// 校验背景层配置中的图片、极光网格与可选实色格式。
    public static func validatedBackdrop(_ backdrop: WidgetBackdropConfig) throws -> WidgetBackdropConfig {
        var copy = backdrop
        if let image = backdrop.image {
            copy.image = try validatedImage(image)
        }
        if let mesh = backdrop.mesh {
            copy.mesh = try validatedMesh(mesh)
        }
        try validateOwnFields(copy)
        return copy
    }

    /// 校验背景图片配置的引用长度、焦点、模糊半径、不透明度、WCAG 护盾下限与光学元数据区间。
    public static func validatedImage(_ image: WidgetBackdropImageConfig) throws -> WidgetBackdropImageConfig {
        if let focal = image.focalPoint {
            try validateFocalPoint(focal)
        }
        try validateOwnFields(image)
        return image
    }

    /// 仅校验组件外观模型自身顶层字段（强调色覆盖与表面不透明度乘子）而不重复遍历已解码子项。
    static func validateOwnFields(_ appearance: WidgetAppearance) throws {
        if let accent = appearance.accentOverride {
            guard isValidHexColor(accent) else {
                throw SmartDesktopError.invalidParams("accentOverride must match #RRGGBB")
            }
        }
        if let surfaceOpacity = appearance.surfaceOpacity {
            guard isInRange(
                surfaceOpacity,
                min: CoreConstants.widgetAppearanceMinSurfaceOpacity,
                max: CoreConstants.widgetAppearanceMaxSurfaceOpacity
            ) else {
                throw SmartDesktopError.invalidParams("surfaceOpacity must be within 0.6...1.4")
            }
        }
    }

    /// 仅校验背景层配置自身实色字段而不重复遍历已解码的图片与极光网格子项。
    static func validateOwnFields(_ backdrop: WidgetBackdropConfig) throws {
        if let solidColor = backdrop.solidColor {
            guard isValidHexColor(solidColor) else {
                throw SmartDesktopError.invalidParams("solidColor must match #RRGGBB")
            }
        }
    }

    /// 仅校验背景图片配置自身引用、数值边界与光学元数据而不重复校验已解码焦点子项。
    static func validateOwnFields(_ image: WidgetBackdropImageConfig) throws {
        guard !image.assetRef.isEmpty, image.assetRef.count <= CoreConstants.widgetAssetMaxRefLength else {
            throw SmartDesktopError.invalidParams("backdrop.image.assetRef length out of bounds")
        }
        try validateImageNumericBounds(image)
        try validateImageOpticalFields(image)
    }

    /// 校验极光网格配置的色团数量、十六进制格式、渐变角度与强度范围。
    public static func validatedMesh(_ mesh: WidgetBackdropMeshConfig) throws -> WidgetBackdropMeshConfig {
        if let colors = mesh.colors {
            let validCount = colors.count >= CoreConstants.widgetBackdropMinMeshColors
                && colors.count <= CoreConstants.widgetBackdropMaxMeshColors
            guard validCount, colors.allSatisfy(isValidHexColor) else {
                throw SmartDesktopError.invalidParams("backdrop.mesh.colors must contain 2...3 #RRGGBB values")
            }
        }
        if let angleDeg = mesh.angleDeg {
            guard isInRange(
                angleDeg,
                min: CoreConstants.widgetBackdropMinMeshAngleDeg,
                max: CoreConstants.widgetBackdropMaxMeshAngleDeg
            ) else {
                throw SmartDesktopError.invalidParams("backdrop.mesh.angleDeg must be within 0...360")
            }
        }
        if let intensity = mesh.intensity {
            guard isInRange(
                intensity,
                min: CoreConstants.widgetBackdropMinLuminance,
                max: CoreConstants.widgetBackdropMaxLuminance
            ) else {
                throw SmartDesktopError.invalidParams("backdrop.mesh.intensity must be within 0...1")
            }
        }
        return mesh
    }

    /// 判断字符串是否为合法六位 sRGB 十六进制颜色值。
    public static func isValidHexColor(_ value: String) -> Bool {
        value.count == CoreConstants.hexColorLength
            && value.range(of: CoreConstants.hexColorRegexPattern, options: .regularExpression) != nil
    }

    /// 判断浮点数是否有限且落在指定闭区间内。
    public static func isInRange(_ value: Double, min lower: Double, max upper: Double) -> Bool {
        value.isFinite && value >= lower && value <= upper
    }

    /// 校验背景图片焦点百分比坐标位于 0 到 100 闭区间内。
    private static func validateFocalPoint(_ focal: WidgetBackdropFocalPoint) throws {
        let validX = isInRange(
            focal.x,
            min: CoreConstants.widgetBackdropMinFocalPoint,
            max: CoreConstants.widgetBackdropMaxFocalPoint
        )
        let validY = isInRange(
            focal.y,
            min: CoreConstants.widgetBackdropMinFocalPoint,
            max: CoreConstants.widgetBackdropMaxFocalPoint
        )
        guard validX, validY else {
            throw SmartDesktopError.invalidParams("backdrop.image.focalPoint must be within 0...100")
        }
    }

    /// 校验背景图片模糊半径、不透明度、护盾下限与渐晕数值闭区间。
    private static func validateImageNumericBounds(_ image: WidgetBackdropImageConfig) throws {
        if let blur = image.blurRadiusPx, !isInRange(
            blur,
            min: CoreConstants.widgetBackdropMinBlurRadiusPx,
            max: CoreConstants.widgetBackdropMaxBlurRadiusPx
        ) {
            throw SmartDesktopError.invalidParams("backdrop.image.blurRadiusPx must be within 0...40")
        }
        if let opacity = image.opacity, !isInRange(
            opacity,
            min: CoreConstants.widgetBackdropMinOpacity,
            max: CoreConstants.widgetBackdropMaxOpacity
        ) {
            throw SmartDesktopError.invalidParams("backdrop.image.opacity must be within 0.25...1.0")
        }
        if let floor = image.scrimOpacityFloor, !isInRange(
            floor,
            min: CoreConstants.widgetBackdropMinScrimOpacityFloor,
            max: CoreConstants.widgetBackdropMaxScrimOpacityFloor
        ) {
            throw SmartDesktopError.invalidParams("backdrop.image.scrimOpacityFloor must be within 0.20...0.85")
        }
        if let vignette = image.vignette, !isInRange(
            vignette,
            min: CoreConstants.widgetBackdropMinVignette,
            max: CoreConstants.widgetBackdropMaxVignette
        ) {
            throw SmartDesktopError.invalidParams("backdrop.image.vignette must be within 0...1")
        }
    }

    /// 校验背景图片主色、平均亮度、高光九十分位亮度与可选提示词长度。
    private static func validateImageOpticalFields(_ image: WidgetBackdropImageConfig) throws {
        if let dominant = image.dominantColor, !isValidHexColor(dominant) {
            throw SmartDesktopError.invalidParams("backdrop.image.dominantColor must match #RRGGBB")
        }
        if let avg = image.avgLuminance, !isInRange(
            avg,
            min: CoreConstants.widgetBackdropMinLuminance,
            max: CoreConstants.widgetBackdropMaxLuminance
        ) {
            throw SmartDesktopError.invalidParams("backdrop.image.avgLuminance must be within 0...1")
        }
        if let p90 = image.p90Luminance, !isInRange(
            p90,
            min: CoreConstants.widgetBackdropMinLuminance,
            max: CoreConstants.widgetBackdropMaxLuminance
        ) {
            throw SmartDesktopError.invalidParams("backdrop.image.p90Luminance must be within 0...1")
        }
        if let prompt = image.prompt, prompt.count > CoreConstants.widgetAssetMaxPromptLength {
            throw SmartDesktopError.invalidParams("backdrop.image.prompt exceeds maximum length")
        }
    }
}
