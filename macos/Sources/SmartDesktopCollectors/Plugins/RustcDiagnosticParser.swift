// 解析 rustc --error-format=json 输出的编译诊断并生成供 AI 自愈消费的紧凑可读文本。
import Foundation
import SmartDesktopCore

/// 表示单条经结构化提取后的 rustc 编译错误诊断摘要。
public struct RustcParsedDiagnostic: Sendable, Equatable {
    public let code: String?
    public let fileName: String?
    public let line: Int?
    public let column: Int?
    public let message: String
    public let sourceLine: String?
    public let suggestedReplacement: String?

    /// 使用错误码、位置、消息、源码行与建议替换文本初始化诊断摘要。
    public init(
        code: String?,
        fileName: String?,
        line: Int?,
        column: Int?,
        message: String,
        sourceLine: String?,
        suggestedReplacement: String?
    ) {
        self.code = code
        self.fileName = fileName
        self.line = line
        self.column = column
        self.message = message
        self.sourceLine = sourceLine
        self.suggestedReplacement = suggestedReplacement
    }
}

/// 解析 rustc --error-format=json 每行 JSON 诊断并在非 JSON 时回退普通脱敏报错。
public enum RustcDiagnosticParser {
    /// 优先解析 rustc JSON 错误诊断并格式化至 2500 字符内，非 JSON 时无缝回退脱敏截断。
    public static func formatCompilerError(
        _ rawStderr: String,
        homeDirectoryPath: String,
        maxChars: Int = CollectorsConstants.rustcDiagnosticMaxChars
    ) -> String {
        let parsed = parseDiagnostics(rawStderr, homeDirectoryPath: homeDirectoryPath)
        guard !parsed.isEmpty else {
            return RustPluginCompiler.sanitizeCompilerError(rawStderr, homeDirectoryPath: homeDirectoryPath)
        }
        let formatted = parsed.map(renderDiagnostic).joined(separator: "\n")
        return String(formatted.prefix(maxChars))
    }

    /// 从 rustc JSON 输出中按行提取最多前 6 条 level 为 error 的结构化诊断记录。
    public static func parseDiagnostics(
        _ rawStderr: String,
        homeDirectoryPath: String,
        maxItems: Int = CollectorsConstants.rustcMaxJSONDiagnostics
    ) -> [RustcParsedDiagnostic] {
        let decoder = JSONDecoder()
        var results: [RustcParsedDiagnostic] = []
        for rawLine in rawStderr.split(whereSeparator: \.isNewline) {
            guard results.count < maxItems else {
                break
            }
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("{"),
                  let data = trimmed.data(using: .utf8),
                  let entry = try? decoder.decode(RawRustcDiagnostic.self, from: data),
                  entry.level == CollectorsConstants.rustcDiagnosticErrorLevel,
                  let message = entry.message,
                  !message.isEmpty else {
                continue
            }
            results.append(buildDiagnostic(from: entry, homeDirectoryPath: homeDirectoryPath))
        }
        return results
    }

    /// 将解码后的原始 rustc JSON 条目提炼为强类型紧凑诊断记录。
    private static func buildDiagnostic(
        from entry: RawRustcDiagnostic,
        homeDirectoryPath: String
    ) -> RustcParsedDiagnostic {
        let primarySpan = entry.spans?.first(where: { $0.isPrimary == true }) ?? entry.spans?.first
        let rawFile = primarySpan?.fileName.map { redactHome($0, homeDirectoryPath: homeDirectoryPath) }
        let rawSourceLine = primarySpan?.text?.first?.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let suggestion = extractSuggestedReplacement(from: entry, primarySpan: primarySpan)
        return RustcParsedDiagnostic(
            code: entry.code?.code,
            fileName: rawFile,
            line: primarySpan?.lineStart,
            column: primarySpan?.columnStart,
            message: redactHome(entry.message ?? "", homeDirectoryPath: homeDirectoryPath),
            sourceLine: rawSourceLine?.isEmpty == true ? nil : rawSourceLine,
            suggestedReplacement: suggestion
        )
    }

    /// 从主 span 或子 help 诊断中提取首个非空 suggested_replacement 修复建议。
    private static func extractSuggestedReplacement(
        from entry: RawRustcDiagnostic,
        primarySpan: RawRustcSpan?
    ) -> String? {
        if let direct = primarySpan?.suggestedReplacement, !direct.isEmpty {
            return direct
        }
        for child in entry.children ?? [] {
            for span in child.spans ?? [] {
                if let replacement = span.suggestedReplacement, !replacement.isEmpty {
                    return replacement
                }
            }
        }
        return nil
    }

    /// 将单条强类型诊断渲染为紧凑易读的单段文本。
    private static func renderDiagnostic(_ item: RustcParsedDiagnostic) -> String {
        var headerParts: [String] = []
        if let code = item.code, !code.isEmpty {
            headerParts.append("[\(code)]")
        }
        if let file = item.fileName, let line = item.line, let col = item.column {
            headerParts.append("\(file):\(line):\(col)")
        } else if let line = item.line, let col = item.column {
            headerParts.append("line \(line):\(col)")
        }
        headerParts.append(item.message)
        var lines = [headerParts.joined(separator: " ")]
        if let src = item.sourceLine {
            lines.append("  | \(src)")
        }
        if let fix = item.suggestedReplacement {
            lines.append("  suggestion: \(fix)")
        }
        return lines.joined(separator: "\n")
    }

    /// 将错误文本中的用户主目录绝对路径脱敏替换为波浪号前缀。
    private static func redactHome(_ text: String, homeDirectoryPath: String) -> String {
        guard !homeDirectoryPath.isEmpty else {
            return text
        }
        return text.replacingOccurrences(of: homeDirectoryPath, with: "~")
    }
}

/// 映射 rustc --error-format=json 单行诊断对象的解码结构体。
private struct RawRustcDiagnostic: Decodable {
    let level: String?
    let message: String?
    let code: RawRustcCode?
    let spans: [RawRustcSpan]?
    let children: [RawRustcChild]?
}

/// 映射 rustc JSON 诊断中错误码对象的解码结构体。
private struct RawRustcCode: Decodable {
    let code: String?
}

/// 映射 rustc JSON 诊断中源码跨度与修复建议的解码结构体。
private struct RawRustcSpan: Decodable {
    let fileName: String?
    let lineStart: Int?
    let columnStart: Int?
    let isPrimary: Bool?
    let text: [RawRustcSpanText]?
    let suggestedReplacement: String?

    private enum CodingKeys: String, CodingKey {
        case fileName = "file_name"
        case lineStart = "line_start"
        case columnStart = "column_start"
        case isPrimary = "is_primary"
        case text
        case suggestedReplacement = "suggested_replacement"
    }
}

/// 映射 rustc JSON 诊断中源码片段单行文本的解码结构体。
private struct RawRustcSpanText: Decodable {
    let text: String
}

/// 映射 rustc JSON 诊断中嵌套子提示或帮助条目的解码结构体。
private struct RawRustcChild: Decodable {
    let level: String?
    let message: String?
    let spans: [RawRustcSpan]?
}
