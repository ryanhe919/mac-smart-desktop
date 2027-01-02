// 提供提示词模板名格式化、脱敏偏好记忆条目构建、紧凑 JSON 编码与网格边界校验复用辅助函数。
import Foundation
import SmartDesktopCore

/// 集中封装跨提示词构建器、工具执行器与视觉门禁复用的格式化与网格合法性校验纯函数。
enum PromptFormattingSupport {
    /// 返回声明式 Schema 规格对应的标准模板名称字符串。
    static func schemaTemplateName(_ spec: SchemaSpec) -> String {
        switch spec {
        case .projectPods:
            SchemaTemplateKind.projectPods.rawValue
        case .devPorts:
            SchemaTemplateKind.devPorts.rawValue
        case .contextBrief:
            SchemaTemplateKind.contextBrief.rawValue
        case .inboxDock:
            SchemaTemplateKind.inboxDock.rawValue
        case .quickNote:
            SchemaTemplateKind.quickNote.rawValue
        case .blocks:
            SchemaTemplateKind.blocks.rawValue
        }
    }

    /// 将本地用户偏好记忆执行二次脱敏并格式化为限条无空项的 Markdown 列表行数组。
    static func formattedUserMemoryEntries(
        _ memories: [UserMemoryItem],
        redactor: PrivacyRedactor
    ) -> [String] {
        guard !memories.isEmpty else {
            return []
        }
        return memories.prefix(CoreConstants.userMemoryMaxEntries).compactMap { item in
            let key = redactor.redactText(item.key).trimmingCharacters(in: .whitespacesAndNewlines)
            let value = redactor.redactText(item.value).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty, !value.isEmpty else {
                return nil
            }
            return "- \(key): \(value)"
        }
    }

    /// 将任意可编码对象序列化为紧凑 UTF-8 JSON 字符串，编码失败时回退指定占位文本。
    static func encodeCompactJSON(
        _ value: some Encodable,
        using encoder: JSONEncoder = JSONEncoder(),
        fallback: String = "{}"
    ) -> String {
        guard let data = try? encoder.encode(value),
              let text = String(data: data, encoding: .utf8) else {
            return fallback
        }
        return text
    }

    /// 判断网格矩形是否满足最小 2x2 尺寸且完整落在当前桌面画布行列边界内。
    static func isValidGridRect(_ rect: GridRect, in grid: GridConfig) -> Bool {
        rect.w >= CoreConstants.layoutMinWidgetDimension
            && rect.h >= CoreConstants.layoutMinWidgetDimension
            && rect.x >= 0
            && rect.y >= 0
            && rect.x + rect.w <= grid.columns
            && rect.y + rect.h <= grid.rows
    }

    /// 校验可选网格矩形满足最小尺寸与画布边界，合法时原样返回否则返回空值。
    static func validatedGridRect(_ rect: GridRect?, in grid: GridConfig) -> GridRect? {
        guard let rect, isValidGridRect(rect, in: grid) else {
            return nil
        }
        return rect
    }
}
