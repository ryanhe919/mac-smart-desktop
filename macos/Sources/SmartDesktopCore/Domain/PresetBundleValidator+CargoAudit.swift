// 扩展 PresetBundleValidator 对导入 Cargo 插件的 Cargo.toml 执行构建脚本、外链与依赖白名单静态审计。
import Foundation

/// 为 PresetBundleValidator 扩展 Cargo.toml 零信任静态安全审计，拦截 build 脚本、宏与未授权依赖。
public extension PresetBundleValidator {
    /// 逐行审计 Cargo.toml 内容，仅允许零外部依赖或内置 sd_plugin_sdk 离线镜像，返回违规原因列表。
    static func auditCargoManifest(_ content: String) -> [String] {
        var violations: [String] = []
        let trimmedAll = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedAll.isEmpty else {
            return ["Cargo.toml must not be empty"]
        }
        if content.contains("\0")
            || content.contains(CoreConstants.presetCargoMultilineDoubleQuote)
            || content.contains(CoreConstants.presetCargoMultilineSingleQuote) {
            violations.append("Multi-line strings or NUL bytes are forbidden in Cargo.toml")
        }
        var currentSection = ""
        var hasPackageSection = false
        for rawLine in content.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let line = stripCargoComment(from: String(rawLine)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else {
                continue
            }
            if line.contains(CoreConstants.presetCargoBackslash) {
                violations.append("Backslash escapes are forbidden in Cargo.toml")
                continue
            }
            if let section = parseCargoSectionHeader(line) {
                currentSection = section
                if section == CoreConstants.presetCargoSectionPackage {
                    hasPackageSection = true
                }
                if !CoreConstants.presetCargoAllowedSections.contains(section) {
                    violations.append("Disallowed Cargo.toml section '[\(section)]'")
                }
                continue
            }
            violations.append(contentsOf: auditCargoKeyValueLine(line, in: currentSection))
        }
        if !hasPackageSection {
            violations.append("Cargo.toml is missing required [package] section")
        }
        return violations
    }

    /// 解析单条非节头 Cargo.toml 赋值语句并校验键值格式、全局禁令及当前节白名单约束。
    private static func auditCargoKeyValueLine(_ line: String, in section: String) -> [String] {
        guard !line.hasPrefix("[") else {
            return ["Malformed Cargo.toml section header '\(line)'"]
        }
        guard let pair = splitCargoKeyValue(line) else {
            return ["Unsupported or multi-line Cargo.toml syntax '\(line)'"]
        }
        guard hasBalancedTOMLDelimiters(pair.value) else {
            return ["Unbalanced or multi-line Cargo.toml value for '\(pair.key)'"]
        }
        let segments = normalizeTOMLKeySegments(pair.key)
        guard !segments.isEmpty else {
            return ["Invalid empty key in Cargo.toml"]
        }
        var violations: [String] = []
        for segment in segments where CoreConstants.presetCargoGloballyForbiddenKeys.contains(segment) {
            violations.append("Forbidden Cargo.toml directive '\(segment)'")
        }
        if !violations.isEmpty {
            return violations
        }
        return auditSectionScopedAssignment(
            section: section,
            segments: segments,
            value: pair.value
        )
    }

    /// 按所在 TOML 节分发执行 [package]、[dependencies]、[dependencies.sd_plugin_sdk] 与 [[bin]] 规则。
    private static func auditSectionScopedAssignment(
        section: String,
        segments: [String],
        value: String
    ) -> [String] {
        let joinedKey = segments.joined(separator: ".")
        switch section {
        case CoreConstants.presetCargoSectionPackage:
            if segments.count > 1
                || !CoreConstants.presetCargoPackageAllowedKeys.contains(joinedKey)
                || value.hasPrefix("{") {
                return ["Disallowed key '\(joinedKey)' in [package]"]
            }
            return []
        case CoreConstants.presetCargoSectionDependencies:
            return auditDependenciesEntry(segments: segments, value: value)
        case CoreConstants.presetCargoSectionSDKDependency:
            guard segments == [CoreConstants.presetCargoKeyPath], isAllowedSDKMirrorPath(value) else {
                return ["[dependencies.sd_plugin_sdk] only allows local offline mirror path"]
            }
            return []
        case CoreConstants.presetCargoSectionBin:
            return auditBinEntry(segments: segments, value: value)
        case CoreConstants.presetCargoSectionProfileRelease, CoreConstants.presetCargoSectionProfileDev:
            if segments.count > 1
                || !CoreConstants.presetCargoProfileAllowedKeys.contains(joinedKey)
                || value.hasPrefix("{") {
                return ["Disallowed key '\(joinedKey)' in [\(section)]"]
            }
            return []
        case "":
            return ["Top-level key '\(joinedKey)' outside allowed Cargo.toml section"]
        default:
            return []
        }
    }

    /// 校验 [dependencies] 节内仅允许引用内置离线 sd_plugin_sdk 镜像，拒绝一切 crates.io/git/任意 path 依赖。
    private static func auditDependenciesEntry(segments: [String], value: String) -> [String] {
        guard segments.first == CoreConstants.presetCargoSDKCrateName else {
            return ["External Cargo dependency '\(segments.joined(separator: "."))' is forbidden"]
        }
        if segments.count == 2 {
            guard segments[1] == CoreConstants.presetCargoKeyPath, isAllowedSDKMirrorPath(value) else {
                return ["Dependency sd_plugin_sdk only allows local offline mirror path"]
            }
            return []
        }
        guard segments.count == 1 else {
            return ["Unsupported nested dependency key '\(segments.joined(separator: "."))'"]
        }
        return auditSDKInlineTable(value)
    }

    /// 校验内联表形式的 sd_plugin_sdk 依赖仅声明精确的离线镜像 path 且不含版本或外链键。
    private static func auditSDKInlineTable(_ rawValue: String) -> [String] {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"), trimmed.hasSuffix("}") else {
            return ["Dependency sd_plugin_sdk must use local offline mirror path table"]
        }
        let inner = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = splitOutsideQuotes(inner, separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard parts.count == 1,
              let pair = splitCargoKeyValue(parts[0]),
              normalizeTOMLKeySegments(pair.key) == [CoreConstants.presetCargoKeyPath],
              isAllowedSDKMirrorPath(pair.value) else {
            return ["Dependency sd_plugin_sdk only allows { path = \"\(CoreConstants.presetCargoAllowedSDKPath)\" }"]
        }
        return []
    }

    /// 校验 [[bin]] 节内仅允许安全入口名称与指向 src/*.rs 的受控源码路径。
    private static func auditBinEntry(segments: [String], value: String) -> [String] {
        let key = segments.joined(separator: ".")
        if key == CoreConstants.presetCargoKeyName || key == CoreConstants.presetCargoKeyRequiredFeatures {
            return []
        }
        if key == CoreConstants.presetCargoKeyPath {
            guard let path = unquoteTOMLString(value),
                  path.hasPrefix(CoreConstants.presetPluginSourcePrefix),
                  matchesRegex(CoreConstants.presetPluginSourceFileRegexPattern, in: path) else {
                return ["Disallowed [[bin]] path outside allowlisted src/*.rs"]
            }
            return []
        }
        return ["Disallowed key '\(key)' in [[bin]]"]
    }

    /// 校验 TOML 字符串值是否精确指向内置 sd_plugin_sdk 离线源码镜像相对路径。
    private static func isAllowedSDKMirrorPath(_ rawValue: String) -> Bool {
        guard let unquoted = unquoteTOMLString(rawValue) else {
            return false
        }
        let normalized = unquoted.hasSuffix("/") ? String(unquoted.dropLast()) : unquoted
        return normalized == CoreConstants.presetCargoAllowedSDKPath
    }

    /// 剥离 TOML 行中位于字符串字面量之外的井号注释内容。
    private static func stripCargoComment(from line: String) -> String {
        var inDouble = false
        var inSingle = false
        var escaped = false
        var result = ""
        for ch in line {
            if escaped {
                result.append(ch)
                escaped = false
                continue
            }
            if inDouble, ch == "\\" {
                result.append(ch)
                escaped = true
                continue
            }
            if !inSingle, ch == "\"" {
                inDouble.toggle()
            } else if !inDouble, ch == "'" {
                inSingle.toggle()
            } else if !inDouble, !inSingle, ch == "#" {
                break
            }
            result.append(ch)
        }
        return result
    }

    /// 解析规范化的单层或数组表 TOML 节头，非节头行返回空值。
    private static func parseCargoSectionHeader(_ line: String) -> String? {
        guard line.hasPrefix("["), line.hasSuffix("]") else {
            return nil
        }
        let inner: Substring = if line.hasPrefix("[["), line.hasSuffix("]]") {
            line.dropFirst(2).dropLast(2)
        } else {
            line.dropFirst().dropLast()
        }
        let segments = normalizeTOMLKeySegments(String(inner))
        return segments.isEmpty ? nil : segments.joined(separator: ".")
    }

    /// 按字符串字面量之外的首个等号将 TOML 赋值行切分为键与值两部分。
    private static func splitCargoKeyValue(_ line: String) -> (key: String, value: String)? {
        var inDouble = false
        var inSingle = false
        var escaped = false
        for index in line.indices {
            let ch = line[index]
            if escaped {
                escaped = false
                continue
            }
            if inDouble, ch == "\\" {
                escaped = true
                continue
            }
            if !inSingle, ch == "\"" {
                inDouble.toggle()
            } else if !inDouble, ch == "'" {
                inSingle.toggle()
            } else if !inDouble, !inSingle, ch == "=" {
                let key = line[..<index].trimmingCharacters(in: .whitespacesAndNewlines)
                let val = line[line.index(after: index)...].trimmingCharacters(in: .whitespacesAndNewlines)
                return key.isEmpty || val.isEmpty ? nil : (key, val)
            }
        }
        return nil
    }

    /// 校验 TOML 值表达式中的引号、花括号与方括号在单行内完全闭合平衡。
    private static func hasBalancedTOMLDelimiters(_ value: String) -> Bool {
        var inDouble = false
        var inSingle = false
        var escaped = false
        var braceDepth = 0
        var bracketDepth = 0
        for ch in value {
            if escaped {
                escaped = false
                continue
            }
            if inDouble, ch == "\\" {
                escaped = true
                continue
            }
            if !inSingle, ch == "\"" {
                inDouble.toggle()
            } else if !inDouble, ch == "'" {
                inSingle.toggle()
            } else if !inDouble, !inSingle {
                braceDepth += (ch == "{" ? 1 : (ch == "}" ? -1 : 0))
                bracketDepth += (ch == "[" ? 1 : (ch == "]" ? -1 : 0))
                if braceDepth < 0 || bracketDepth < 0 {
                    return false
                }
            }
        }
        return !inDouble && !inSingle && !escaped && braceDepth == 0 && bracketDepth == 0
    }

    /// 将点分 TOML 键或节头拆分为去引号、去空白且小写化的段数组。
    private static func normalizeTOMLKeySegments(_ rawKey: String) -> [String] {
        let parts = splitOutsideQuotes(rawKey, separator: ".")
        var normalized: [String] = []
        for part in parts {
            let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return []
            }
            let unquoted = unquoteTOMLString(trimmed) ?? trimmed
            normalized.append(unquoted.lowercased())
        }
        return normalized
    }

    /// 剥离 TOML 单引号或双引号字符串的成对外层定界符。
    private static func unquoteTOMLString(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            return nil
        }
        if trimmed.hasPrefix("\""), trimmed.hasSuffix("\"") {
            return String(trimmed.dropFirst().dropLast())
        }
        if trimmed.hasPrefix("'"), trimmed.hasSuffix("'") {
            return String(trimmed.dropFirst().dropLast())
        }
        return nil
    }

    /// 按位于字符串字面量与花括号外部的指定分隔符切分 TOML 片段。
    private static func splitOutsideQuotes(_ text: String, separator: Character) -> [String] {
        var parts: [String] = []
        var current = ""
        var inDouble = false
        var inSingle = false
        var escaped = false
        for ch in text {
            if escaped {
                current.append(ch)
                escaped = false
                continue
            }
            if inDouble, ch == "\\" {
                current.append(ch)
                escaped = true
                continue
            }
            if !inSingle, ch == "\"" {
                inDouble.toggle()
            } else if !inDouble, ch == "'" {
                inSingle.toggle()
            } else if !inDouble, !inSingle, ch == separator {
                parts.append(current)
                current = ""
                continue
            }
            current.append(ch)
        }
        parts.append(current)
        return parts
    }
}
