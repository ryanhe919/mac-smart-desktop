// 扩展 LLMTestConstants 收口三通道壁纸生图、网关故障切换、终检搭配评审与第十三工具测试常量。
import Foundation

/// 扩展大模型测试常量集合以集中管理壁纸生图协议、故障切换与 Agent 原子回滚样本。
extension LLMTestConstants {
    static let wallpaperMinValidBytes: Int = 2048 // 测试构造合法栅格壁纸字节的固定体积
    static let wallpaperPNGHeaderBytes: [UInt8] = [
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    ] // 测试构造合法 PNG 壁纸的文件头魔数
    static let wallpaperJPEGHeaderBytes: [UInt8] = [0xFF, 0xD8, 0xFF, 0xE0] // 测试构造合法 JPEG 壁纸的文件头魔数
    static let wallpaperPNGMarkerByte: UInt8 = 0x42 // 区分最新生成壁纸文件的确定性特征字节
    static let wallpaperOlderPNGMarkerByte: UInt8 = 0x11 // 区分旧版生成壁纸文件的确定性特征字节
    static let wallpaperPromptSample: String = "Calm dark sapphire silk liquid glass wallpaper" // 生图测试基础提示词
    static let wallpaperStyleHintSample: String = "minimalist deep ocean glow" // 第十三工具风格建议样本
    static let wallpaperSummarySample: String = "已生成深色液态玻璃适配壁纸" // 生图结构化响应中文摘要样本
    static let wallpaperTempDirPrefix: String = "smartdesktop-llm-wallpaper-test-" // 生图测试独立临时目录前缀
    static let wallpaperAgySuccessFileName: String = "agy-generated.png" // Antigravity 测试落盘 PNG 文件名
    static let wallpaperAgyJPEGFileName: String = "agy-generated.jpg" // Antigravity 测试落盘 JPEG 文件名
    static let wallpaperMissingPath: String = "/tmp/smartdesktop-definitely-missing-wallpaper-999.png" // 不存在壁纸路径负例
    static let wallpaperAgy503EmptyPathStdout: String = """
    {"status":"SUCCESS","structured_output":{"imagePath":"","summary":"unavailable"},"response":""}
    """ // 模拟 503 容量受限但外层返回 SUCCESS 且 imagePath 为空的实机场景输出
    static let wallpaperCodexThreadId: String = "thread-img-20261229-01" // Codex 生图测试 JSONL 线程标识
    static let wallpaperCodexThreadJSONL: String = """
    {"type":"thread.started","thread_id":"thread-img-20261229-01"}
    {"type":"turn.completed"}
    """ // Codex --json 首行携带 thread.started 事件的标准输出流样本
    static let wallpaperCodexOlderFileName: String = "exec-001-old.png" // Codex 线程目录较旧 PNG 文件名
    static let wallpaperCodexNewerFileName: String = "exec-002-new.png" // Codex 线程目录最新 PNG 文件名
    static let wallpaperCodexFallbackOutFileName: String = "codex-output-fallback.jpg" // Codex 二级回退 JPEG 文件名
    static let wallpaperCodexTempFallbackFileName: String = "codex-temp-fallback.png" // Codex 三级临时目录回退 PNG 文件名
    static let wallpaperCodexOlderDateOffsetSeconds: TimeInterval = -120.0 // 旧版 PNG 相对当前的修改时间负偏移秒数
    static let wallpaperGeminiImageModelOverride: String = "gemini-2.5-flash-image" // Gemini 生图模型测试名
    static let wallpaperHTTPStatusRateLimited: Int = 429 // 模拟 Gemini API 限流返回的 HTTP 429 状态码
    static let wallpaperGeminiNoImageJSON: String = """
    {"candidates":[{"content":{"parts":[{"text":"text only without image"}]}}]}
    """ // 缺少 inlineData 图像分片的 Gemini 响应负例 JSON
    static let wallpaperOriginalPath: String = "/tmp/sd-original-wallpaper.png" // Mock 壁纸管理器初始原壁纸路径
    static let wallpaperAppliedPathPrefix: String = "/tmp/sd-applied-wallpaper-" // Mock 壁纸管理器新应用壁纸路径前缀
    static let wallpaperVisionClampedHighJSON: String = """
    {"overallScore":92,"passed":true,"summary":"布局整齐但壁纸过杂","defects":[],\
    "wallpaperHarmony":{"score":145,"mismatch":true,"reason":"  背景过于杂乱  ",\
    "recommendedPrompt":"  Calm dark sapphire backdrop  "}}
    """ // 含越界高分 145 壁纸搭配评估的整桌视觉审校响应 JSON
    static let wallpaperVisionClampedLowJSON: String = """
    {"overallScore":88,"passed":true,"summary":"壁纸对比度过低","defects":[],\
    "wallpaperHarmony":{"score":-12,"mismatch":false,"reason":"暗部对比不足","recommendedPrompt":null}}
    """ // 含越界负分 -12 壁纸搭配评估的整桌视觉审校响应 JSON
    static let wallpaperVisionMismatchJSON: String = """
    {"overallScore":92,"passed":true,"summary":"布局齐平但壁纸不搭配","defects":[],\
    "wallpaperHarmony":{"score":55,"mismatch":true,"reason":"高饱和背景抢眼",\
    "recommendedPrompt":"Minimal dark obsidian liquid glass backdrop"}}
    """ // 命中壁纸不搭配并携带推荐提示词的终检响应 JSON
    static let wallpaperVisionLowScoreNoFlagJSON: String = """
    {"overallScore":90,"passed":true,"summary":"壁纸评分偏低","defects":[],\
    "wallpaperHarmony":{"score":68,"mismatch":false,"reason":"略微杂乱","recommendedPrompt":"Soft dark blue mist"}}
    """ // mismatch 为 false 但 score 低于 72 阈值仍应触发替换的终检响应 JSON
    static let wallpaperBeautifyRequestId: String = "req-beautify-wallpaper" // 终检自动换壁纸测试请求标识
    static let wallpaperAgentTurnMessage: String = "帮我生成并换一张适配深色玻璃的壁纸" // 对话助手换壁纸测试指令
    static let wallpaperAgentReplyDone: String = "已为你生成并替换适配壁纸。" // 对话助手换壁纸收敛回复样本
    static let wallpaperApplyErrorMessage: String = "simulated NSWorkspace wallpaper failure" // 模拟应用壁纸异常文案
    static let wallpaperExpectedRouteTaskKind: String = "wallpaper_image_gen" // 诊断路由日志预期任务类型标识
    static let wallpaperExpectedClampedMaxScore: Int = 100 // 越界壁纸分钳制上限预期值
    static let wallpaperExpectedClampedMinScore: Int = 0 // 越界壁纸分钳制下限预期值
    static let wallpaperMirroredRightRailX: Int = 8 // 镜像四四四 Bento 布局后项目舱预期右轨起始列

    static let wallpaperDisallowedHomePicturesPath: String = "~/Pictures/private.png" // 应被安全拒绝的用户图片目录负例路径
    static let wallpaperDisallowedEtcPasswdPath: String = "/etc/passwd" // 应被安全拒绝的系统敏感文件负例路径
    static let wallpaperDisallowedEtcHostsPath: String = "/etc/hosts" // 应被 Codex 安全拒绝的系统主机文件负例路径
    static let wallpaperTraversalRelativePath: String = "../escape.png" // 含父目录穿越段的非法相对路径负例
    static let wallpaperBackslashRelativePath: String = #"sub\image.png"# // 含反斜杠的非法路径负例
    static let wallpaperAllowedSubdirName: String = "allowed-root" // 注入允许生图根目录测试子文件夹名
    static let wallpaperOutsideSubdirName: String = "outside-secret" // 位于允许目录外的隔离敏感目录名
    static let wallpaperSymlinkEscapeName: String = "escape-link.png" // 指向允许根目录外文件的符号链接名
    static let wallpaperTinyFileName: String = "tiny-invalid.png" // 小于最小体积阈值的非法小图文件名
    static let wallpaperTinyFileBytes: Int = 128 // 小于 1024 字节最小体积下限的非法图像体积
    static let wallpaperWhitespaceSummary: String = "   \n\t  " // 验证纯空白生图摘要应归一为 nil 的样本
    static let wallpaperNestedWorkdirSubdir: String = "nested" // 验证 Codex 二级 -o 路径回退使用的工作目录子文件夹名
    static let wallpaperCodexValidUUIDThreadId: String = "01a2c251-b7d5-70c2-93e2-754964d655b6" // 合法 Codex UUID 线程标识
    static let wallpaperCodexInvalidThreadIds: [String] = [
        "../escape",
        "a/b",
        #"a\b"#,
        ".",
        "..",
        "a..b",
    ] // 应被 CodexCLIProvider.extractThreadId 严格拒绝的全部非法穿越线程标识负例
    static let wallpaperCodexTildeCachePrefix: String = "Library/Caches/smartdesktop-codex-tilde-" // 验证 ~ 展开的临时缓存前缀
    static let wallpaperCodexEmptyCandidateName: String = "exec-004-empty.png" // 零字节损坏候选图像文件名
    static let wallpaperCodexCorruptCandidateName: String = "exec-003-corrupt.png" // 损坏魔数候选图像文件名
    static let wallpaperCodexValidOlderCandidateName: String = "exec-001-valid.png" // 同线程目录次新合法候选 PNG 文件名
    static let wallpaperCodexCorruptByte: UInt8 = 0x33 // 填充损坏魔数候选文件使用的非图像特征字节
    static let wallpaperCodexMiddleDateOffsetSeconds: TimeInterval = -60.0 // 次新损坏候选相对当前的修改时间偏移秒数
    static let wallpaperInvalidOutputErrorMessage: String = "corrupted wallpaper image bytes" // 模拟首个生图通道吐出坏图的错误文案
    static let wallpaperUnexpectedErrorMessage: String = "unexpected low-level socket reset" // 模拟非领域意外异常的描述文案
    static let wallpaperAspectRatio16x10: String = "16:10" // 应被 Gemini 生图安全映射为 16:9 的桌面屏幕宽高比样本
    static let wallpaperInvalidGeminiModel: String = "../evil?x=1" // 含路径穿越与查询串注入的非法 Gemini 模型名负例
    static let wallpaperBase64PadChar: String = "A" // 构造超长 Base64 响应载荷使用的合法 Base64 填充字符
    static let wallpaperSecondMarkerByte: UInt8 = 0x77 // 区分同轮二次换壁纸或次轮背景壁纸的特征字节
    static let wallpaperRound1RequestId: String = "req-async-beautify-1" // 并发取消测试首轮直接美化请求标识
    static let wallpaperRound2RequestId: String = "req-async-beautify-2" // 并发取消测试次轮直接美化请求标识
    static let wallpaperArchiveOnlyMessage: String = "帮我把收件箱小组件先收纳起来" // 纯小组件变更撤销测试对话指令
    static let wallpaperArchiveOnlyReply: String = "已为你收纳收件箱小组件。" // 纯小组件变更测试收敛回复文案
    static let wallpaperLocalOnlyReply: String = "离线模式不支持生图，未修改当前桌面壁纸。" // 离线生图失败测试收敛回复文案
    static let wallpaperDoubleApplyReply: String = "已整理组件并连续更新了两版壁纸。" // 同轮双次换壁纸测试收敛回复文案
    static let wallpaperApplyPathErrorMessage: String = "simulated restore wallpaper failure" // 模拟撤销恢复壁纸抛错的异常文案
}
