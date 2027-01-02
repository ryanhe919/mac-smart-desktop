// 扩展 SmartDesktopApp 常量并收口软件更新服务、安装脚本、菜单栏与设置界面文案常量。
import CoreGraphics
import Foundation

/// 扩展 AppConstants 定义软件更新菜单项、Info.plist 键名、解压校验与原地替换脚本常量。
public extension AppConstants {
    static let menuTitleCheckForUpdates: String = "检查更新…" // 菜单栏默认检查更新条目文案
    static let menuTitleUpdateAvailableFormat: String = "发现新版本 v%@…" // 检测到新版本时的菜单栏高亮条目格式
    static let infoPlistBundleIdentifierKey: String = "CFBundleIdentifier" // 应用包 Info.plist 的 Bundle ID 键名
    static let infoPlistShortVersionKey: String = "CFBundleShortVersionString" // 应用包 Info.plist 的短版本号键名
    static let infoPlistRelativePath: String = "Contents/Info.plist" // 应用包内 Info.plist 的相对路径
    static let bundleMacOSRelativePath: String = "Contents/MacOS" // 应用包内可执行文件目录的相对路径
    static let bundleFrameworksRelativePath: String = "Contents/Frameworks" // 应用包内嵌套框架与动态库目录的相对路径
    static let bundleHelpersRelativePath: String = "Contents/Helpers" // 应用包内嵌套辅助可执行程序目录的相对路径
    static let nestedLibraryExtensions: Set<String> = ["dylib", "so"] // Inside-Out 签名核验识别的嵌套动态库扩展名集合
    static let machOMagicHeaderByteCount: Int = 4 // 判断 Mach-O 或 FAT 二进制魔数所需读取的头部字节数
    static let machOMagicHeaders: Set<Data> = [
        Data([0xFE, 0xED, 0xFA, 0xCE]),
        Data([0xCE, 0xFA, 0xED, 0xFE]),
        Data([0xFE, 0xED, 0xFA, 0xCF]),
        Data([0xCF, 0xFA, 0xED, 0xFE]),
        Data([0xCA, 0xFE, 0xBA, 0xBE]),
        Data([0xBE, 0xBA, 0xFE, 0xCA]),
        Data([0xCA, 0xFE, 0xBA, 0xBF]),
        Data([0xBF, 0xBA, 0xFE, 0xCA]),
    ] // Mach-O 32/64 位及 FAT 通用二进制 4 字节文件头魔数集合
    static let updateStagingDirectoryPrefix: String = "SmartDesktopUpdate-" // 更新下载与解压使用的临时目录名前缀
    static let updateDownloadFileSuffix: String = ".zip" // 流式下载更新压缩包的临时文件后缀
    static let updateExtractedSubdirectory: String = "extracted" // 临时目录中存放解压后应用包的子目录名
    static let updateBackupSuffix: String = ".previous-backup" // 原地替换前旧版应用包备份目录名后缀
    static let updateDittoExecutablePath: String = "/usr/bin/ditto" // 解压 macOS 应用压缩包使用的系统 ditto 路径
    static let updateDittoExtractFlag: String = "-xk" // ditto 解压保留权限与符号链接的参数标志
    static let updateShellExecutablePath: String = "/bin/sh" // 执行脱离进程原地替换脚本的系统 Shell 路径
    static let updateShellCommandFlag: String = "-c" // POSIX Shell 执行内联脚本参数标志
    static let updateShellPlaceholderArg: String = "_" // POSIX Shell 位置参数零号占位参数
    static let updateDownloadBufferSize: Int = 65_536 // 流式下载写入磁盘使用的单次缓冲字节数
    static let updateCryptoChunkSize: Int = 65_536 // 计算文件 SHA-256 摘要单次读取的缓冲字节数
    static let updateProgressEmitStep: Double = 0.01 // 触发下载进度回调更新的最小百分比变化步长
    static let updateSHA256ByteHexFormat: String = "%02x" // SHA-256 字节转两位小写十六进制格式化模板
    static let updateSHA1ByteHexFormat: String = "%02x" // SHA-1 字节转两位小写十六进制格式化模板
    static let updateCodesignExecutablePath: String = "/usr/bin/codesign" // 检查与核验 macOS 应用包代码签名的系统 codesign 路径
    static let updateCodesignDisplayFlag: String = "-dv" // codesign 显示详细签名元数据的标志
    static let updateCodesignVerboseFlag: String = "--verbose=2" // codesign 输出签名类型与团队标识详尽字段的级别参数
    static let updateCodesignExtractCertsPrefix: String = "--extract-certificates=" // codesign 导出签名证书链 DER 文件的参数前缀
    static let updateCodesignRequirementDisplayFlag: String = "-d" // codesign 仅读取签名属性不执行校验的模式标志
    static let updateCodesignRequirementFlag: String = "-r" // codesign 读取内部指定代码需求的标志
    static let updateCodesignStdoutTarget: String = "-" // codesign 将指定代码需求输出至标准输出的目标占位符
    static let updateCodesignVerifyFlag: String = "--verify" // codesign 校验应用包代码签名完整性的操作标志
    static let updateCodesignDeepFlag: String = "--deep" // codesign 深度递归校验嵌套组件与二进制签名的标志
    static let updateCodesignStrictFlag: String = "--strict" // codesign 启用严格密封资源与代码目录完整性校验的标志
    static let updateCodesignCertTempDirPrefix: String = "SmartDesktopCert-" // 临时导出叶证书 DER 文件的受控目录名前缀
    static let updateCodesignCertFilePrefix: String = "codesign" // codesign 导出证书链文件使用的统一名称前缀
    static let updateCodesignLeafCertFileName: String = "codesign0" // codesign 导出的首张叶证书 DER 文件名
    static let updateReplaceScript: String = """
    PID="$1"
    STAGED="$2"
    TARGET="$3"
    BACKUP="$4"
    TRIES=0
    while kill -0 "$PID" 2>/dev/null && [ "$TRIES" -lt 150 ]; do
      sleep 0.2
      TRIES=$((TRIES + 1))
    done
    if kill -0 "$PID" 2>/dev/null; then
      exit 1
    fi
    rm -rf "$BACKUP"
    if ! mv "$TARGET" "$BACKUP"; then
      exit 1
    fi
    /usr/bin/xattr -dr com.apple.quarantine "$STAGED" 2>/dev/null || true
    if ! mv "$STAGED" "$TARGET"; then
      rm -rf "$TARGET"
      if ! (/usr/bin/ditto "$STAGED" "$TARGET" && rm -rf "$STAGED"); then
        rm -rf "$TARGET"
        mv "$BACKUP" "$TARGET"
        exit 1
      fi
    fi
    rm -rf "$BACKUP"
    rmdir "$(dirname "$STAGED")" 2>/dev/null || true
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$TARGET" 2>/dev/null || true
    /usr/bin/open "$TARGET"
    """ // 通过位置参数等待旧进程退出、清除隔离属性、跨卷回退原子替换应用包、刷新注册并重启新版本的替换脚本
}

/// 定义原生设置通用分页「软件更新」卡片与更新服务的中文文案、图标与几何常量。
public enum UpdateSettingsText {
    public static let sectionHeader: String = "软件更新" // 通用设置分页软件更新分组标题
    public static let currentVersionTitleFormat: String = "SmartDesktop v%@" // 当前运行版本主标题格式
    public static let autoCheckTitle: String = "自动检查更新" // 自动检查更新开关行标题
    public static let autoCheckSub: String = "启动后与每 24 小时在后台静默检查 GitHub Releases 新版本" // 自动检查副标题
    public static let checkNowButton: String = "检查更新" // 手动立即检查更新按钮文案
    public static let checkingButton: String = "检查中…" // 检查更新进行中按钮文案
    public static let downloadButton: String = "下载并安装" // 发现新版本后开始下载准备按钮文案
    public static let installAndRelaunchButton: String = "立即重启并更新" // 校验就绪后触发原地重启更新主按钮文案
    public static let skipVersionButton: String = "跳过此版本" // 静默忽略当前发现版本的次按钮文案
    public static let openReleasePageButton: String = "查看发布页" // 在浏览器打开 GitHub Release 详情页按钮文案
    public static let retryButton: String = "重试" // 检查或下载失败后重试按钮文案
    public static let pillIdle: String = "未检查" // 尚未执行检查时的中性状态胶囊文案
    public static let pillChecking: String = "检查中…" // 检查中状态胶囊文案
    public static let pillUpToDate: String = "已是最新版本" // 已是最新版本绿色状态胶囊文案
    public static let pillAvailableFormat: String = "有新版本 v%@" // 发现可用新版本琥珀状态胶囊格式
    public static let pillDownloadingFormat: String = "下载中 %d%%" // 流式下载进度状态胶囊格式
    public static let pillVerifying: String = "正在校验…" // SHA-256 完整性校验与解压状态胶囊文案
    public static let pillReady: String = "就绪，等待重启" // 校验解压完成等待重启状态胶囊文案
    public static let pillInstalling: String = "正在重启更新…" // 正在退出并替换启动状态胶囊文案
    public static let pillFailed: String = "检查失败" // 检查或下载失败红胶囊文案
    public static let subtitleIdle: String = "点击右侧按钮立即检查 GitHub Releases 最新正式版本" // 空闲态说明副标题
    public static let subtitleChecking: String = "正在连接 GitHub Releases 获取最新正式版本信息…" // 检查中说明副标题
    public static let subtitleUpToDateFormat: String = "当前已是最新正式版本 · 上次检查 %@" // 最新版上次检查时间副标题
    public static let subtitleAvailableFormat: String = "最新版本 v%@（%@）已发布" // 发现新版本体积副标题格式
    public static let subtitleDownloadingFormat: String = "正在下载 v%@（%d%%）…" // 下载进度说明副标题格式
    public static let subtitleVerifyingFormat: String = "正在校验 v%@ 的 SHA-256 摘要并解压应用包…" // 校验中副标题格式
    public static let subtitleReadyFormat: String = "v%@ 已通过完整性校验，点击「立即重启并更新」完成升级" // 就绪态副标题格式
    public static let subtitleInstallingFormat: String = "正在替换应用包并重新启动 v%@…" // 正在重启更新副标题格式
    public static let releaseNotesHeader: String = "更新说明" // 新版本发布说明预览标题
    public static let releaseNotesEmpty: String = "该版本未附带详细更新说明，可前往发布页查看完整变更记录。" // 空发布说明占位文案
    public static let cannotSelfReplaceHint: String =
        "当前运行于开发态或只读目录，暂不支持原地自动替换，请前往 GitHub 发布页手动下载安装。" // 非可写应用包环境降级引导文案
    public static let errorNetwork: String = "无法连接 GitHub 检查更新，请检查网络环境后重试。" // 网络不可达错误提示
    public static let errorRateLimited: String = "GitHub API 请求频率暂时受限，请稍后再试或直接查看发布页。" // API 限流提示
    public static let errorNotFound: String = "GitHub Releases 暂未发布可供下载的正式版本。" // 暂无 Release 提示
    public static let errorServerFormat: String = "更新服务器返回异常响应（HTTP %d）。" // 非预期 HTTP 状态码提示
    public static let errorInvalidRelease: String = "发布元数据格式异常或未找到适配当前芯片架构的安装包。" // 解析失败提示
    public static let errorChecksumMismatch: String = "安装包 SHA-256 校验未通过，已自动删除临时文件，请重新下载。" // 哈希不匹配提示
    public static let errorChecksumMissing: String = "发布版本缺少可验证的 SHA-256 校验和，已取消安装以保障安全。" // 校验和缺失拦截提示
    public static let errorUntrustedRedirect: String = "安装包下载被重定向至不受信任的域名，已安全中止下载。" // 非白名单重定向拦截提示
    public static let errorArchiveTooLarge: String = "安装包体积超过安全上限，已中止下载。" // 压缩包超限提示
    public static let errorInstallPrepareFailed: String = "新版本应用包解压或签名信息校验失败，请重试或手动下载。" // 解压校验失败提示
    public static let errorSignatureMismatch: String =
        "新版本安装包签名证书与当前应用不一致，已中止更新以保护系统授权安全。" // 安装包代码签名完整性失败或证书不一致拦截提示
    public static let errorScheduleReplaceFailed: String = "无法启动原地更新脚本，请检查应用所在目录写入权限。" // 替换脚本启动失败提示
    public static let symbolSoftwareUpdate: String = "arrow.triangle.2.circlepath.circle.fill" // 软件更新主行方标图标
    public static let symbolAutoCheck: String = "clock.arrow.circlepath" // 自动检查更新行方标图标
    public static let symbolReleaseNotes: String = "doc.plaintext" // 更新说明预览区标题图标
    public static let checkedTimeFormat: String = "HH:mm" // 上次检查时间的时分格式化模板
    public static let releaseNotesMaxHeight: CGFloat = 220 // 发布说明滚动预览框最大高度
    public static let releaseNotesCornerRadius: CGFloat = 8 // 发布说明预览框圆角半径
    public static let releaseNotesPadding: CGFloat = 10 // 发布说明预览框内边距
    public static let markdownBlockSpacing: CGFloat = 7 // Markdown 块级元素之间的垂直间距
    public static let markdownHeadingTopSpacing: CGFloat = 5 // 非首块标题上方增加的柔和分隔留白
    public static let markdownLineSpacing: CGFloat = 3 // Markdown 正文、引用与列表项的行间距
    public static let markdownListItemSpacing: CGFloat = 4 // 同一列表内部相邻列表项的垂直间距
    public static let markdownListMarkerGap: CGFloat = 6 // 列表圆点或序号与正文之间的水平间距
    public static let markdownListBulletWidth: CGFloat = 10 // 无序列表悬挂对齐符号列固定宽度
    public static let markdownListOrderedMinWidth: CGFloat = 18 // 有序列表等宽数字序号列最小对齐宽度
    public static let markdownListIndentStep: CGFloat = 14 // 嵌套列表每缩进一级的左侧递进偏移量
    public static let markdownPrimaryBullet: String = "•" // 顶层无序列表项实心圆点标记
    public static let markdownNestedBullet: String = "◦" // 嵌套无序列表项空心圆点标记
    public static let markdownOrderedMarkerSuffix: String = "." // 有序列表等宽数字编号尾随英文句点后缀
    public static let markdownHeadingLargeMaxLevel: Int = 2 // 使用正文加粗大号字阶的最高标题层级
    public static let markdownQuoteBarWidth: CGFloat = 2.5 // 引用块左侧垂直强调条宽度
    public static let markdownQuoteBarCornerRadius: CGFloat = 1.25 // 引用块左侧垂直强调条圆角半径
    public static let markdownQuoteLeadingPadding: CGFloat = 10 // 引用块正文相对左侧强调条的柔和内缩距离
    public static let markdownQuoteVerticalPadding: CGFloat = 2 // 引用块上下微调内边距
    public static let markdownQuoteBarOpacity: Double = 0.65 // 标准透明度下引用块强调蓝条透明度
    public static let markdownCodeBlockPaddingH: CGFloat = 10 // 代码块容器水平内边距
    public static let markdownCodeBlockPaddingV: CGFloat = 8 // 代码块容器垂直内边距
    public static let markdownCodeBlockCornerRadius: CGFloat = 8 // 代码块圆角容器的连续圆角半径
    public static let markdownCodeBlockHeaderGap: CGFloat = 4 // 代码块可选语言标签与代码正文之间的垂直间距
    public static let markdownDividerVerticalPadding: CGFloat = 3 // Markdown 水平分隔线上下留白间距
    public static let percentMultiplier: Double = 100.0 // 小数下载进度换算为整型百分比乘数
    public static let bytesPerMegabyte: Double = 1_048_576.0 // 字节换算为兆字节的分母常数
    public static let sizeMBFormat: String = "%.1f MB" // 安装包体积兆字节格式化模板
    public static let unknownSizeLabel: String = "未知大小" // 安装包体积缺失时的占位文本
    public static let notesBoxLightOpacity: Double = 0.04 // 亮色模式下更新说明框背景透明度
    public static let notesBoxDarkOpacity: Double = 0.05 // 暗色模式下更新说明框背景透明度
    public static let notesBorderOpacity: Double = 0.10 // 更新说明框细边框透明度
    public static let cancelDownloadButton: String = "取消下载" // 下载更新安装包期间中止下载的次级按钮文案
    public static let pillDownloadFailed: String = "下载失败" // 下载安装包阶段失败红胶囊文案
    public static let pillVerifyFailed: String = "校验失败" // 摘要或签名校验阶段失败红胶囊文案
    public static let pillInstallFailed: String = "安装失败" // 调度原地替换安装阶段失败红胶囊文案
    public static let pillSkippedFormat: String = "已跳过 v%@" // 用户跳过当前新版本后明确展示的状态胶囊模板
    public static let subtitleSkippedFormat: String = "已静默跳过 v%@，点击右侧「恢复提醒」可重新获取该版本更新" // 已跳过版本状态副标题模板
    public static let restoreSkippedButton: String = "恢复提醒" // 清除已跳过版本标记并重新检查更新的按钮文案
    public static let expandNotesButton: String = "展开全部更新说明" // 更新说明折叠态展开按钮文案
    public static let collapseNotesButton: String = "收起更新说明" // 更新说明展开态收起按钮文案
    public static let collapsedNotesBlockLimit: Int = 4 // 更新说明默认折叠展示的块级元素最大条数
    public static let expandErrorButton: String = "展开详情" // 更新错误详情展开按钮文案
    public static let collapseErrorButton: String = "收起" // 更新错误详情收起按钮文案
    public static let errorExpandCharThreshold: Int = 72 // 更新错误文本超过该字符数时展示展开收起按钮
}
