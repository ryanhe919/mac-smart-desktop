# 定义 SmartDesktop 仓库规范巡检使用的统一常量与规则配置。

from __future__ import annotations

MAX_FILE_LINES: int = 450  # 单个源码文件允许的硬性最大行数
SOURCE_EXTENSIONS: tuple[str, ...] = (".swift", ".ts", ".tsx", ".py")  # 纳入规范巡检的源码文件扩展名
SWIFT_EXTENSION: str = ".swift"  # Swift 源码文件扩展名
PYTHON_EXTENSION: str = ".py"  # Python 源码文件扩展名
TS_EXTENSIONS: frozenset[str] = frozenset({".ts", ".tsx"})  # TypeScript 与 TSX 源码文件扩展名集合
IGNORED_DIR_NAMES: frozenset[str] = frozenset({".git", ".build", ".swiftpm", "DerivedData", "node_modules", "dist", ".vite", "coverage", "test-results", "playwright-report", "__pycache__", ".venv", "venv"})  # 巡检遍历时跳过的构建与缓存目录

CORE_SOURCE_PREFIX: str = "macos/Sources/SmartDesktopCore/"  # Swift 纯领域内核源码目录前缀
CANVAS_SOURCE_PREFIX: str = "canvas/src/"  # Web 画布生产源码目录前缀
CANVAS_BRIDGE_PREFIX: str = "canvas/src/bridge/"  # 允许访问原生 WebKit 桥接对象的唯一目录前缀
PRODUCTION_SWIFT_PREFIX: str = "macos/Sources/"  # 禁用裸打印语句的 Swift 生产源码目录前缀

SWIFT_IMPORT_PATTERN: str = r"^\s*(?:@\w+\s+)*(?:(?:public|internal|private|fileprivate|package)\s+)?import\s+(?:(?:typealias|struct|class|enum|protocol|let|var|func)\s+)?(AppKit|SwiftUI|WebKit)\b"  # 匹配 Swift 纯领域层违规框架导入的正则
WEBKIT_ACCESS_PATTERN: str = r"\bwindow\s*\??\.\s*webkit\b"  # 匹配画布非桥接层违规访问 window.webkit 的正则
SWIFT_FORBIDDEN_PRINT_PATTERN: str = r"(?<![A-Za-z0-9_.])print\s*\("  # 匹配 Swift 生产源码违规 print 调用的正则
TS_FORBIDDEN_CONSOLE_PATTERN: str = r"(?<![A-Za-z0-9_.])console\.log\s*\("  # 匹配 TypeScript 生产源码违规 console.log 调用的正则
PYTHON_ENCODING_PATTERN: str = r"^#.*coding[:=]\s*[-\w.]+"  # 匹配 Python 文件编码声明注释的正则
DIRECTIVE_COMMENT_PREFIXES: tuple[str, ...] = ("// @ts-", "/// <reference", "// eslint-", "// biome-")  # 不视作文件头功能注释的编译器与工具指令前缀

STRESS_GUARD_FILES: tuple[str, ...] = ("scripts/test-fast.sh", "scripts/test-e2e-visual.sh", "scripts/check-standards.sh", ".github/workflows/ci.yml", ".github/workflows/release.yml")  # 严禁接入压力测试的日常流程与发布文件列表
STRESS_REQUIRED_FILES: frozenset[str] = frozenset({"scripts/test-fast.sh", ".github/workflows/ci.yml"})  # 仓库中必须存在的压测隔离核心守卫文件集合
STRESS_WORKFLOW_FILE: str = ".github/workflows/stress-manual.yml"  # 仅允许手动触发的压力测试工作流路径
STRESS_ALLOWED_TRIGGER: str = "workflow_dispatch"  # 压力测试工作流唯一允许的触发事件名称
WORKFLOW_ON_PATTERN: str = r"^(?:on|\"on\"|'on')\s*:(.*)$"  # 匹配 GitHub Actions 顶层触发器声明行的正则
STRESS_FORBIDDEN_TOKENS: tuple[str, ...] = ("tests/stress", "test-stress-manual")  # 日常脚本与默认 CI 中严禁出现的压测触发标识

TOKEN_WORD: str = "WORD"  # 词法标识符或关键字标记类型
TOKEN_PUNCT: str = "PUNCT"  # 词法标点与运算符标记类型
TOKEN_STRING: str = "STRING"  # 词法字符串与正则字面量标记类型
TOKEN_COMMENT: str = "COMMENT"  # 词法注释标记类型

SWIFT_FUNC_KEYWORDS: frozenset[str] = frozenset({"func", "init", "deinit", "subscript"})  # Swift 开启函数或初始化器声明的关键字
SWIFT_ACCESSOR_KEYWORDS: frozenset[str] = frozenset({"get", "set", "willSet", "didSet"})  # Swift 属性访问器块关键字
SWIFT_ACCESSOR_MODIFIERS: frozenset[str] = frozenset({"private", "fileprivate", "internal", "public", "package", "mutating", "nonmutating", "async", "throws"})  # Swift 属性访问器前可出现的修饰符关键字
SWIFT_VAR_KEYWORD: str = "var"  # Swift 可变或计算属性声明关键字
SWIFT_RESET_KEYWORDS: frozenset[str] = frozenset({"let", "typealias", "associatedtype", "case", "class", "struct", "enum", "protocol", "actor", "extension", "import"})  # Swift 重置未闭合函数或属性头状态的声明关键字

TS_CONTROL_KEYWORDS: frozenset[str] = frozenset({"if", "for", "while", "switch", "catch", "else", "do", "try", "finally", "with", "case", "return", "new", "typeof", "throw", "await", "yield", "delete", "void", "in", "of"})  # TypeScript 控制流与非方法前缀关键字
TS_REGEX_PREV_KEYWORDS: frozenset[str] = frozenset({"return", "typeof", "case", "in", "of", "void", "delete", "throw", "yield", "await", "else", "do", "new"})  # TypeScript 中其后斜杠可开启正则字面量的关键字
TS_REGEX_PREV_PUNCT: frozenset[str] = frozenset({"(", "[", "{", ",", ";", ":", "=", "!", "&", "|", "?", "+", "-", "*", "%", "^", "~", "=>"})  # TypeScript 中其后斜杠可开启正则字面量的标点（排除 JSX 尖括号）
TS_METHOD_INVALID_PREV: frozenset[str] = frozenset({".", "?", "new", "return", "typeof", "throw", "await", "case", "in", "of", "extends", "implements"})  # TypeScript 方法名前不可能紧邻的运算符或关键字
TS_TYPE_DECL_KEYWORDS: frozenset[str] = frozenset({"interface", "type"})  # TypeScript 类型声明关键字
TS_STMT_START_KEYWORDS: frozenset[str] = frozenset({"export", "const", "let", "var", "function", "class", "import", "return"})  # TypeScript 开启新顶层语句以重置类型声明状态的关键字

RULE_HEADER_COMMENT: str = "HEADER_COMMENT"  # 缺少文件头一句功能注释的违规编码
RULE_BODY_COMMENT: str = "BODY_COMMENT"  # 函数或方法体内存在违规注释的违规编码
RULE_FILE_LENGTH: str = "FILE_LENGTH"  # 单文件超过硬性行数上限的违规编码
RULE_LAYER_DEPENDENCY: str = "LAYER_DEPENDENCY"  # 违反分层单向依赖红线的违规编码
RULE_FORBIDDEN_LOG: str = "FORBIDDEN_LOG"  # 生产目录使用违规裸打印语句的违规编码
RULE_STRESS_ISOLATION: str = "STRESS_ISOLATION"  # 违反压力测试隔离红线的违规编码
RULE_SYNTAX_ERROR: str = "SYNTAX_ERROR"  # 源码无法解析导致巡检中断的违规编码

LAYER_AND_LOG_RULES: tuple[tuple[str, str, frozenset[str], str, str, str], ...] = (
    (CORE_SOURCE_PREFIX, "", frozenset({SWIFT_EXTENSION}), SWIFT_IMPORT_PATTERN, RULE_LAYER_DEPENDENCY, "SmartDesktopCore 禁止导入 AppKit/SwiftUI/WebKit"),
    (CANVAS_SOURCE_PREFIX, CANVAS_BRIDGE_PREFIX, TS_EXTENSIONS, WEBKIT_ACCESS_PATTERN, RULE_LAYER_DEPENDENCY, "canvas/src 除 bridge/ 外禁止直接访问 window.webkit"),
    (PRODUCTION_SWIFT_PREFIX, "", frozenset({SWIFT_EXTENSION}), SWIFT_FORBIDDEN_PRINT_PATTERN, RULE_FORBIDDEN_LOG, "生产源码禁止使用 print()，请改用 os.Logger"),
    (CANVAS_SOURCE_PREFIX, "", TS_EXTENSIONS, TS_FORBIDDEN_CONSOLE_PATTERN, RULE_FORBIDDEN_LOG, "生产源码禁止使用 console.log()，请改用 canvasLogger"),
)  # 跨层依赖禁令与生产日志禁令的统一规则表

EXIT_OK: int = 0  # 规范巡检全部通过时的退出码
EXIT_VIOLATION: int = 1  # 规范巡检发现违规项时的退出码
