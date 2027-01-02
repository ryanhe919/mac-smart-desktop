# 定义 SmartDesktop 前端与 Swift 测试覆盖率汇总报告使用的统一常量。

from __future__ import annotations

from pathlib import Path

REPO_ROOT: Path = Path(__file__).resolve().parents[2]  # 仓库根目录绝对路径
CANVAS_DIR: Path = REPO_ROOT / "canvas"  # Web 画布工程根目录路径
CANVAS_SUMMARY_PATH: Path = CANVAS_DIR / "coverage" / "coverage-summary.json"  # Vitest json-summary 覆盖率产物路径
MACOS_DIR: Path = REPO_ROOT / "macos"  # macOS Swift 工程根目录路径
MACOS_BUILD_DIR: Path = MACOS_DIR / ".build"  # SwiftPM 构建产物根目录路径
MACOS_SOURCES_DIR: Path = MACOS_DIR / "Sources"  # macOS 生产 Swift 源码根目录路径

COVERAGE_THRESHOLD_PCT: float = 90.0  # 低于该阈值的文件将列入重点关注清单（百分比）
FULL_COVERAGE_PCT: float = 100.0  # 分母为零时按完整覆盖计量的默认百分比

CANVAS_TOTAL_KEY: str = "total"  # coverage-summary.json 中的总体汇总键名
CANVAS_METRIC_COVERED_KEY: str = "covered"  # 单项覆盖率指标字典中的已覆盖计数键名
CANVAS_METRIC_TOTAL_KEY: str = "total"  # 单项覆盖率指标字典中的总计数键名
CANVAS_METRIC_LINES: str = "lines"  # 前端行覆盖率指标键名
CANVAS_METRIC_STATEMENTS: str = "statements"  # 前端语句覆盖率指标键名
CANVAS_METRIC_BRANCHES: str = "branches"  # 前端分支覆盖率指标键名
CANVAS_METRIC_FUNCTIONS: str = "functions"  # 前端函数覆盖率指标键名
CANVAS_CHECKED_METRICS: tuple[str, ...] = (
    CANVAS_METRIC_LINES,
    CANVAS_METRIC_BRANCHES,
    CANVAS_METRIC_FUNCTIONS,
)  # 判定前端文件低于 90% 阈值时核查的核心指标集合

SWIFT_TARGETS: tuple[str, ...] = (
    "SmartDesktopCore",
    "SmartDesktopLLM",
    "SmartDesktopCollectors",
    "SmartDesktopActions",
    "SmartDesktopApp",
)  # 纳入覆盖率统计的 macOS 生产 Target 名称顺序
SWIFT_PROFDATA_NAME: str = "default.profdata"  # SwiftPM 生成的 LLVM 覆盖率聚合文件名
SWIFT_PROFDATA_CANDIDATES: tuple[str, ...] = (
    "debug/codecov/default.profdata",
    "out/Products/Debug/codecov/default.profdata",
    "arm64-apple-macosx/debug/codecov/default.profdata",
    "x86_64-apple-macosx/debug/codecov/default.profdata",
)  # 常见 SwiftPM 构建布局下的 default.profdata 相对路径列表
SWIFT_BIN_DIR_CANDIDATES: tuple[str, ...] = (
    "debug",
    "out/Products/Debug",
    "arm64-apple-macosx/debug",
    "x86_64-apple-macosx/debug",
)  # 常见 SwiftPM 测试产物目录相对路径列表
XCTEST_GLOB_PATTERN: str = "*.xctest"  # macOS 测试包目录匹配通配符
XCTEST_MACOS_SUBDIR: tuple[str, str] = ("Contents", "MacOS")  # .xctest 包内可执行文件子路径分段
LLVM_COV_COMMAND: tuple[str, ...] = ("xcrun", "llvm-cov", "report")  # macOS LLVM 覆盖率报告执行命令前缀
LLVM_COV_IGNORE_REGEX: str = r"(\.build/checkouts|/\.build/|/macos/Tests/)"  # llvm-cov 排除外部依赖与测试目录的正则
LLVM_COV_NO_BRANCH_FLAG: str = "--show-branch-summary=false"  # 关闭 llvm-cov 分支列以固定十列输出格式的开关
LLVM_COV_HEADER_PREFIX: str = "Filename"  # llvm-cov 报告表头起始关键字
LLVM_COV_TOTAL_PREFIX: str = "TOTAL"  # llvm-cov 报告总计行起始关键字
LLVM_COV_DIVIDER_CHAR: str = "-"  # llvm-cov 报告分隔线重复字符
LLVM_COV_MIN_COLUMNS: int = 10  # llvm-cov 十列输出行拆分所需的最小字段数
LLVM_COV_NUMERIC_FIELDS: int = 9  # llvm-cov 文件名右侧紧随的数值列数量
SWIFT_SOURCE_EXTENSION: str = ".swift"  # Swift 源码文件扩展名
SWIFT_SOURCES_MARKER: str = "macos/Sources/"  # 从绝对路径提取 Swift 相对源码路径的定界前缀
SWIFT_PATH_SEPARATOR: str = "/"  # POSIX 源码路径分隔符
SWIFT_TOTAL_LABEL: str = "TOTAL"  # 汇总表格中总体统计行的显示标签

MODE_CANVAS: str = "canvas"  # 解析并输出 Canvas 覆盖率报告的子命令名
MODE_SWIFT: str = "swift"  # 调用 llvm-cov 并输出 Swift 覆盖率报告的子命令名

EXIT_OK: int = 0  # 覆盖率报告生成成功退出码
EXIT_ERROR: int = 1  # 覆盖率产物缺失或执行失败退出码
