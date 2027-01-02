// 扩展 SmartDesktopApp 常量收口方案管理分页、导出导入弹窗、安全提示与菜单栏文案常量。
import CoreGraphics
import Foundation

/// 扩展 AppConstants 收口菜单栏方案管理条目与方案窗口尺寸常量。
public extension AppConstants {
    static let menuTitleExportPreset: String = "导出桌面方案…" // 菜单栏打开桌面方案导出弹窗的条目文案
    static let menuTitleImportPreset: String = "导入方案…" // 菜单栏选择并导入外部方案包的条目文案
    static let presetExportWindowTitle: String = "导出桌面方案" // 独立浮动导出方案窗口标题
    static let presetImportWindowTitle: String = "导入桌面方案" // 独立浮动导入预览窗口标题
    static let presetSheetWindowWidth: CGFloat = 680 // 方案导出与导入浮动窗口默认宽度
    static let presetSheetWindowHeight: CGFloat = 640 // 方案导出与导入浮动窗口默认高度
    static let presetSheetWindowMinWidth: CGFloat = 600 // 方案弹窗最小缩放宽度
    static let presetSheetWindowMinHeight: CGFloat = 520 // 方案弹窗最小缩放高度
    static let presetBridgeExportUnavailableMessage: String =
        "方案导出窗口服务尚未初始化，请稍后重试。" // 未绑定导出弹窗回调时的 Bridge 错误文案
    static let presetBridgeExportWidgetIdsKey: String = "widgetIds" // preset.exportWidgets 唯一允许的参数键名
    static let presetFileNameInvalidChars: String = "/\\:?%*|\"<>" // 清洗导出方案文件名时替换掉的非法字符集
    static let presetFileNameReplacementDash: String = "-" // 替换非法文件名字符使用的连字符
}

/// 定义原生设置「方案管理」分页与导出、导入预览 Liquid Glass 弹窗的全部文案、图标与几何常量。
public enum PresetSettingsText {
    public static let tabTitle: String = "方案管理" // 设置侧边栏方案管理分页标题
    public static let tabSubtitle: String = "本地多套桌面方案一键切换、导出分享与零信任安全导入" // 顶栏副标题
    public static let tabSymbol: String = "square.stack.3d.up.fill" // 方案管理分页 SF Symbol 图标名
    public static let tabGradient: (UInt32, UInt32) = (0x0EA5E9, 0x2563EB) // 方案管理天蓝至钴蓝方标渐变色对
    public static let toolbarImport: String = "导入方案…" // 顶栏右侧快速导入外部方案包按钮文案

    public static let heroTitle: String = "桌面方案库与跨设备分享" // 方案管理页 Hero 概览卡主标题
    public static let heroSubtitle: String =
        "使用统一 .sdpreset 便携格式保存多套工作台布局、外观、朦胧背景图与绑定 Rust 插件源码，随时一键切换或分享给其他 Mac。" // Hero 说明
    public static let heroSaveCurrentBtn: String = "保存当前桌面" // Hero 快速保存当前桌面到本地方案库按钮
    public static let heroExportBtn: String = "导出方案…" // Hero 打开完整导出弹窗按钮
    public static let heroImportBtn: String = "导入方案…" // Hero 打开外部导入选择面板按钮

    public static let undoBannerTitleFormat: String = "刚刚已应用方案「%@」" // 可撤销横幅主标题模板
    public static let undoBannerSubtitle: String =
        "如效果不理想，可一键无损还原导入前的全部桌面组件、默认外观与壁纸。" // 可撤销横幅说明
    public static let undoBannerAction: String = "撤销最近导入" // 一键撤销最近导入按钮文案
    public static let undoBannerSuccessNotice: String = "已无损还原至导入前的桌面状态。" // 撤销成功提示

    public static let librarySectionTitle: String = "本地方案库" // 本地方案库分区标题
    public static let libraryCountFormat: String = "共 %d 套方案" // 本地方案库计数角标模板
    public static let libraryEmptyTitle: String = "尚未保存任何本地方案" // 空方案库主标题
    public static let libraryEmptySubtitle: String =
        "点击上方「保存当前桌面」将现在的工作台存为模板，或导入他人分享的 .sdpreset 方案包。" // 空方案库说明
    public static let libraryActionApply: String = "应用" // 本地方案卡片一键应用按钮
    public static let libraryActionRename: String = "重命名" // 本地方案卡片重命名按钮
    public static let libraryActionExport: String = "导出" // 本地方案卡片另存导出按钮
    public static let libraryActionShare: String = "分享" // 本地方案卡片调起系统分享按钮
    public static let libraryActionDelete: String = "删除" // 本地方案卡片删除按钮
    public static let libraryRenameTitle: String = "重命名本地方案" // 重命名弹窗标题
    public static let libraryRenamePlaceholder: String = "输入新的方案名称" // 重命名输入框占位符
    public static let libraryRenameConfirm: String = "保存名称" // 重命名确认按钮
    public static let libraryRenameSuccessFormat: String = "已重命名方案为「%@」。" // 重命名方案成功内联提示模板
    public static let libraryExportSuccessFormat: String = "已导出方案文件：%@" // 导出方案文件成功提示模板
    public static let librarySavedSuccessFormat: String = "已保存到本地方案库「%@」" // 保存到本地方案库成功提示模板
    public static let libraryDateFormat: String = "MM-dd HH:mm" // 本地方案更新时间紧凑展示格式模板
    public static let libraryDeleteConfirmTitle: String = "确认删除本地方案？" // 删除确认弹窗标题
    public static let libraryDeleteConfirmMsg: String =
        "仅移除本地 .sdpreset 文件，绝不影响当前桌面正在显示的小组件。" // 删除确认说明
    public static let libraryDefaultDesktopName: String = "我的工作台方案" // 整桌导出默认预填方案名
    public static let libraryDefaultSubsetName: String = "精选小组件方案" // 子集导出默认预填方案名

    public static let exportTitle: String = "导出桌面方案" // 导出弹窗主标题
    public static let exportSubtitle: String =
        "打包勾选的小组件布局、外观、背景图与绑定 Rust 插件源码为 .sdpreset 文件" // 导出弹窗副标题
    public static let exportNameLabel: String = "方案名称" // 导出表单名称字段标签
    public static let exportNamePlaceholder: String = "例如：深度开发工作台" // 导出表单名称占位符
    public static let exportDescLabel: String = "方案简介（可选）" // 导出表单简介字段标签
    public static let exportDescPlaceholder: String = "简短描述这套桌面的使用场景与亮点" // 导出表单简介占位符
    public static let exportAuthorLabel: String = "作者署名（可选）" // 导出表单署名字段标签
    public static let exportAuthorPlaceholder: String = "默认留空，不会自动读取系统用户名" // 导出表单署名占位符
    public static let exportWidgetsSection: String = "选择要打包的小组件" // 导出组件勾选区标题
    public static let exportSelectAll: String = "全选" // 全选组件按钮
    public static let exportSelectNone: String = "清空" // 清空勾选按钮
    public static let exportOptionsSection: String = "打包选项与隐私边界" // 导出选项区标题
    public static let exportIncludeArchivedTitle: String = "包含历史抽屉组件" // 包含历史抽屉开关标题
    public static let exportIncludeArchivedSub: String = "将当前收纳在历史抽屉中的备份组件一并打包" // 开关副标题
    public static let exportIncludeDefaultAppTitle: String = "包含默认组件外观" // 包含默认外观开关标题
    public static let exportIncludeDefaultAppSub: String = "导出新组件默认外观样式偏好（不含显示器 ID）" // 副标题
    public static let exportIncludeStateTitle: String = "包含组件私有数据（如便签文本）" // 包含私有数据开关标题
    public static let exportIncludeStateSub: String = "默认关闭。开启后将携带便签内容与沙箱持久化状态" // 副标题
    public static let exportIncludeWallpaperTitle: String = "打包当前桌面壁纸" // 包含壁纸开关标题
    public static let exportIncludeWallpaperSub: String = "仅支持 8 MB 以内的 PNG / JPEG / WebP 栅格壁纸" // 副标题
    public static let exportPrivacyWarningTitle: String = "检测到待导出组件私有数据可能包含敏感信息" // 隐私告警标题
    public static let exportPrivacyPromise: String =
        "隐私承诺：永远不会导出 Keychain API Key、AI 模型配置、工作区目录、Git 历史、活动记录、用户记忆及任何可执行二进制。" // 底部承诺条
    public static let exportSaveLibraryBtn: String = "保存到本地方案库" // 保存至本地方案库主按钮
    public static let exportSaveFileBtn: String = "导出为 .sdpreset…" // 导出到外部文件主按钮
    public static let exportSuccessTitle: String = "方案已就绪" // 导出成功态标题
    public static let exportSuccessRevealBtn: String = "在访达中显示" // 导出成功定位文件按钮
    public static let exportSuccessShareBtn: String = "分享 / 隔空投送" // 导出成功分享按钮
    public static let exportDoneBtn: String = "完成" // 关闭弹窗按钮
    public static let exportCancelBtn: String = "取消" // 取消按钮

    public static let importTitle: String = "导入桌面方案预览" // 导入预览弹窗主标题
    public static let importSubtitle: String =
        "已完成零信任归档校验、SHA-256 核对与本地静态安全重审" // 导入预览弹窗副标题
    public static let importModeSection: String = "选择导入方式" // 导入模式分区标题
    public static let importModeReplaceTitle: String = "替换当前桌面" // 替换模式标题
    public static let importModeReplaceSub: String = "当前活跃组件将安全收纳至历史抽屉，绝不删除" // 替换模式副标题
    public static let importModeMergeTitle: String = "追加到当前桌面" // 合并模式标题
    public static let importModeMergeSub: String = "保留全部现有组件与锁定锚点，新卡片自动寻位" // 合并模式副标题
    public static let importLockedAnchorHintFormat: String = "当前桌面有 %d 个已锁定组件，追加模式将严守锚点不动。" // 锁定提示
    public static let importWidgetsSection: String = "方案包含的小组件" // 导入组件勾选区标题
    public static let importPluginsSection: String = "绑定的 Rust 插件（纯源码 · 强制待批准）" // 插件矩阵区标题
    public static let importPluginPendingBanner: String =
        "安全策略：外部导入的 Rust 插件一律保持「待批准 / 未启用」，忽略自动批准设置，需您审核后手动启用。" // 插件安全提示
    public static let importPluginNoToolchainBanner: String =
        "本机暂未检测到 Rust 工具链：将保留源码与样本预览数据，待工具链就绪后即可编译运行。" // 无工具链提示
    public static let importPluginStatusNew: String = "全新安装" // 新插件标签
    public static let importPluginStatusReuse: String = "同哈希自动复用" // 同哈希复用标签
    public static let importPluginStatusConflict: String = "同名源码差异" // 异源码冲突标签
    public static let importPluginStatusBlocked: String = "审计拦截" // 审计失败标签
    public static let importPluginPolicyKeep: String = "保留本地版本" // 冲突策略：保留本地
    public static let importPluginPolicyOverwrite: String = "备份快照后覆盖" // 冲突策略：快照覆盖
    public static let importExtrasSection: String = "附加应用选项" // 导入附加开关区标题
    public static let importApplyAppearanceTitle: String = "同步应用方案默认组件外观" // 应用默认外观开关
    public static let importApplyWallpaperTitle: String = "同时应用方案配套壁纸" // 应用壁纸开关
    public static let importApplyWallpaperSub: String = "将保留原壁纸记录，支持一键撤销还原" // 壁纸开关副标题
    public static let importSaveLibraryTitle: String = "同时保存到本地方案库" // 同步入库开关标题
    public static let importSaveLibrarySub: String = "方便日后在「设置 → 方案管理」随时一键切换" // 同步入库副标题
    public static let importAuditPassedBadge: String = "审计通过" // 组件审计通过微标签
    public static let importAuditBlockedBadge: String = "安全拦截" // 组件审计拦截微标签
    public static let importPrivateStateBadge: String = "含私有数据" // 携带私有状态微标签
    public static let importSandboxBadge: String = "沙箱" // 沙箱模式微标签
    public static let importSchemaBadge: String = "内置" // 声明式模式微标签
    public static let importPluginBadge: String = "插件" // 绑定插件微标签
    public static let exportBackdropBadge: String = "背景图" // 导出组件清单中的自定义背景图微标签
    public static let importConflictPolicyLabel: String = "冲突处理" // 同名异源码插件冲突分段器标签
    public static let importBoundPluginBlockedReason: String =
        "• 绑定的 Rust 插件未通过静态安全审计，此卡片已禁止导入。" // 绑定插件被拦截时的红字原因文案
    public static let importAlertTitle: String = "无法导入方案包" // 归档安检或全量审计拦截原生弹窗标题
    public static let importApplyBtn: String = "立即导入方案" // 执行导入主按钮
    public static let importImportingBtn: String = "正在安全导入…" // 导入执行中文案
    public static let importSuccessFormat: String = "成功导入 %d 个小组件，已即时刷新桌面。" // 导入成功反馈模板

    public static let exportStatePrivacyWarningFormat: String =
        "「%@」的私有数据中检测到疑似本地路径、凭据或隐私域名。" // 私有状态含敏感内容时的风险提示模板
    public static let exportNameLengthError: String = "方案名称长度必须在 1 到 80 个字符之间。" // 方案名称越界校验错误文案
    public static let exportNoWidgetSelectedError: String = "请至少选择一个要导出的小组件。" // 未勾选导出组件时的错误文案
    public static let exportWriteFailedPrefix: String = "导出方案文件失败：" // 外部导出落盘失败错误前缀
    public static let exportWallpaperMissingPathError: String =
        "未能读取当前桌面壁纸路径，请取消勾选「打包当前桌面壁纸」或更换常见栅格壁纸。" // 无法定位系统壁纸时的错误文案
    public static let exportWallpaperReadFailedPrefix: String = "读取当前壁纸文件失败：" // 读取当前壁纸失败错误前缀
    public static let exportWallpaperSizeError: String =
        "当前桌面壁纸体积超出 1 KB – 8 MB 导出上限，无法随方案打包。" // 壁纸体积超限错误文案
    public static let exportWallpaperFormatError: String =
        "当前壁纸不是受支持的 PNG、JPEG 或 WebP 格式。" // 壁纸格式不合法错误文案
    public static let importNotRegularFileError: String = "所选方案路径不是常规文件。" // 选择路径非常规文件时的错误文案
    public static let importOversizedArchiveError: String = "方案包超过 32 MB 压缩体积上限。" // 方案包体积超限错误文案
    public static let importReadArchiveFailedPrefix: String = "无法读取方案包文件：" // 读取方案包文件失败前缀
    public static let importAllWidgetsBlockedError: String =
        "方案包中所有小组件均未通过本地静态安全重审，已阻断导入。" // 全量组件被审计拦截时的错误文案
    public static let importNoSelectableWidgetError: String = "未选择任何通过安全审计的小组件。" // 导入请求未包含合法组件时的错误文案
    public static let importMissingSourceFileFormat: String = "缺少源码文件 %@" // 审计插件源码缺失时的违规提示模板
    public static let importMissingCargoManifestReason: String = "缺少或无法解码 Cargo.toml" // Cargo 插件清单缺失审计违规文案
    public static let importMissingCargoRustSourceReason: String = "Cargo 插件缺少 src/*.rs 源码文件" // Cargo 插件缺少源码审计违规文案
    public static let importCargoAuditPrefix: String = "[Cargo.toml] " // Cargo.toml 静态审计违规条目统一前缀

    public static let symbolCheckShield: String = "checkmark.shield.fill" // 安全审计通过盾牌系统图标
    public static let symbolCheckCircle: String = "checkmark.circle.fill" // 选中与成功对勾系统图标
    public static let symbolCircle: String = "circle" // 未选中圆圈系统图标
    public static let symbolNoSign: String = "nosign" // 禁止勾选拦截系统图标
    public static let symbolErrorOctagon: String = "xmark.octagon.fill" // 错误诊断提示系统图标
    public static let symbolWarningTriangle: String = "exclamationmark.triangle.fill" // 隐私风险警告三角图标
    public static let symbolLockShield: String = "lock.shield.fill" // 强制待批准安全盾牌图标
    public static let symbolInfoCircle: String = "info.circle.fill" // 信息提示圆标系统图标
    public static let symbolUndoCircle: String = "arrow.uturn.backward.circle.fill" // 一键撤销圆标系统图标
    public static let symbolEmptyStack: String = "square.stack.3d.up" // 空方案库占位图标
    public static let symbolModeReplace: String = "arrow.triangle.2.circlepath" // 替换当前桌面模式图标
    public static let symbolModeMerge: String = "plus.square.on.square" // 追加保留模式图标
    public static let symbolTileLock: String = "lock.fill" // 迷你预览卡片锁定徽标图标
    public static let symbolTileSandbox: String = "sparkles" // 迷你预览卡片沙箱徽标图标
    public static let symbolTilePlugin: String = "hammer.fill" // 迷你预览卡片插件徽标图标

    public static let savePanelTitle: String = "导出桌面方案文件" // NSSavePanel 标题
    public static let savePanelPrompt: String = "导出" // NSSavePanel 确认按钮
    public static let openPanelMessage: String = "选择一个 .sdpreset 桌面方案包进行安全预检与导入" // NSOpenPanel 提示语
    public static let openPanelPrompt: String = "打开预览" // NSOpenPanel 确认按钮

    public static let badgeWallpaper: String = "含壁纸" // 方案摘要壁纸微标签
    public static let badgeState: String = "含便签数据" // 方案摘要私有状态微标签
    public static let badgeWidgetsFormat: String = "%d 卡片" // 卡片数徽章模板
    public static let badgePluginsFormat: String = "%d 插件" // 插件数徽章模板
    public static let fileSizeBytesPerKB: Double = 1_024.0 // 字节转千字节换算基数
    public static let fileSizeBytesPerMB: Double = 1_048_576.0 // 字节转兆字节换算基数
    public static let fileSizeMBFormat: String = "%.1f MB" // 兆字节格式化模板
    public static let fileSizeKBFormat: String = "%.0f KB" // 千字节格式化模板
    public static let miniPreviewCardHeight: CGFloat = 112 // 迷你网格预览卡片标准高度
    public static let miniPreviewCompactHeight: CGFloat = 86 // 本地方案列表项迷你网格预览高度
    public static let miniPreviewCornerRadius: CGFloat = 14 // 迷你网格预览外框连续圆角半径
    public static let miniPreviewTileRadius: CGFloat = 6 // 迷你网格内部单张小组件圆角半径
    public static let miniPreviewCompactTileRadius: CGFloat = 4 // 紧凑迷你预览内部瓦片圆角半径
    public static let miniPreviewInset: CGFloat = 8 // 迷你网格预览内边距点数
    public static let miniPreviewCompactInset: CGFloat = 6 // 紧凑迷你网格预览内边距点数
    public static let miniPreviewCellGap: CGFloat = 4 // 迷你网格预览单元格间距点数
    public static let miniPreviewCompactCellGap: CGFloat = 2.5 // 紧凑迷你网格预览单元格间距点数
    public static let miniPreviewMinTileDimension: CGFloat = 8 // 迷你预览单张瓦片最小宽高下限点数
    public static let miniPreviewWallpaperDarkScrim: Double = 0.24 // 暗色模式下壁纸迷你预览压暗遮罩透明度
    public static let miniPreviewWallpaperLightScrim: Double = 0.08 // 亮色模式下壁纸迷你预览压暗遮罩透明度
    public static let miniPreviewDotSizeRegular: CGFloat = 5 // 标准迷你预览瓦片色点直径点数
    public static let miniPreviewDotSizeCompact: CGFloat = 4 // 紧凑迷你预览瓦片色点直径点数
    public static let miniPreviewTitleFontSize: CGFloat = 8.5 // 迷你预览瓦片标题字号
    public static let miniPreviewTitleInkOpacity: Double = 0.92 // 迷你预览瓦片标题文字不透明度
    public static let miniPreviewBarMinTileHeight: CGFloat = 26 // 显示装饰占位细条的最小瓦片高度点数
    public static let miniPreviewBarOpacity: Double = 0.22 // 迷你预览装饰占位细条不透明度
    public static let miniPreviewBarMinWidth: CGFloat = 12 // 迷你预览装饰占位细条最小宽度点数
    public static let miniPreviewBarWidthRatio: CGFloat = 0.52 // 迷你预览装饰占位细条占瓦片宽比例
    public static let miniPreviewBarHeight: CGFloat = 2.5 // 迷你预览装饰占位细条高度点数
    public static let miniPreviewTilePadHRegular: CGFloat = 5 // 标准迷你预览瓦片水平内边距点数
    public static let miniPreviewTilePadHCompact: CGFloat = 3 // 紧凑迷你预览瓦片水平内边距点数
    public static let miniPreviewTilePadVRegular: CGFloat = 4 // 标准迷你预览瓦片垂直内边距点数
    public static let miniPreviewTilePadVCompact: CGFloat = 2.5 // 紧凑迷你预览瓦片垂直内边距点数
    public static let miniPreviewBorderDarkOpacity: Double = 0.42 // 暗色模式迷你瓦片描边不透明度
    public static let miniPreviewBorderLightOpacity: Double = 0.32 // 亮色模式迷你瓦片描边不透明度
    public static let miniPreviewBorderWidth: CGFloat = 0.6 // 迷你瓦片描边线宽点数
    public static let miniPreviewBadgeFontRegular: CGFloat = 7.5 // 标准迷你瓦片右上角徽标字号
    public static let miniPreviewBadgeFontCompact: CGFloat = 6.5 // 紧凑迷你瓦片右上角徽标字号
    public static let miniPreviewPluginIconOpacity: Double = 0.78 // 迷你瓦片插件图标不透明度
    public static let miniPreviewTintedFillDarkOpacity: Double = 0.28 // 暗色模式着色预设瓦片底色不透明度
    public static let miniPreviewTintedFillLightOpacity: Double = 0.22 // 亮色模式着色预设瓦片底色不透明度
    public static let miniPreviewNeutralFillDarkOpacity: Double = 0.16 // 暗色模式常规玻璃瓦片底色不透明度
    public static let miniPreviewNeutralFillLightOpacity: Double = 0.68 // 亮色模式常规玻璃瓦片底色不透明度
    public static let sheetFormLabelWidth: CGFloat = 120 // 导出表单左侧标签固定宽度点数
    public static let sheetBlockedReasonLeadingPad: CGFloat = 26 // 审计拦截原因相对复选框的左缩进点数
    public static let libraryCardPreviewWidth: CGFloat = 146 // 本地方案卡片左侧迷你网格缩略图宽度点数
    public static let renameSheetWidth: CGFloat = 360 // 本地方案重命名弹窗固定宽度点数
    public static let renameSheetPadding: CGFloat = 20 // 本地方案重命名弹窗四周内边距点数
    public static let alertDismissBtn: String = "好" // 方案错误原生告警弹窗确认关闭按钮文案
    public static let switchWindowConfirmTitle: String = "放弃当前未完成的方案操作？" // 已有未提交方案弹窗时切换入口的二次确认标题
    public static let switchWindowConfirmMsg: String = "当前弹窗中存在尚未提交的修改，切换后将关闭当前弹窗并丢弃草稿。" // 切换未提交方案弹窗确认说明
    public static let switchWindowConfirmAction: String = "放弃并切换" // 确认放弃当前方案草稿并切换的破坏性按钮文案
    public static let switchWindowKeepAction: String = "继续当前弹窗" // 保留当前未完成方案弹窗的取消按钮文案
    public static let inspectLoadingTitle: String = "正在安全审查方案包…" // 后台解压、核对哈希与静态安全重审时的加载标题
    public static let inspectLoadingSubtitle: String = "正在核验归档完整性、SHA-256 摘要并执行零信任静态代码审计，请稍候。" // 后台审查加载说明
    public static let exportWorkingBtn: String = "正在导出…" // 导出打包进行中的主按钮加载文案
    public static let exportEmptyActiveTitle: String = "当前桌面暂无活跃小组件" // 活跃组件数为零时的导出空态标题
    public static let exportEmptyActiveWithArchiveSub: String = "可勾选下方「包含历史抽屉组件」将收纳备份导出为方案包。" // 零活跃组件但存在归档组件时的提示
    public static let exportEmptyActiveNoArchiveSub: String = "请先在桌面创建或从历史抽屉恢复至少 1 个小组件后再导出。" // 活跃与归档均为零时的提示
    public static let exportDisabledNeedName: String = "请输入方案名称" // 导出按钮禁用原因：名称为空
    public static let exportDisabledNeedWidget: String = "至少选择 1 个组件（或勾选包含历史抽屉组件）" // 导出按钮禁用原因：未选组件
    public static let exportNameCounterFormat: String = "%d / %d" // 方案名称字数上限实时计数格式
    public static let importDisabledNeedWidget: String = "请至少选择 1 个通过安全审计的小组件" // 导入按钮禁用原因：未选组件
    public static let importArchivedBadge: String = "历史抽屉" // 导入预览组件行标识归档组件的微标签文案
    public static let importActiveBadge: String = "桌面" // 导入预览组件行标识活跃桌面组件的微标签文案
    public static let importOverflowDetailFormat: String = "另有 %d 个组件因空间上限已自动收纳至历史抽屉。" // 导入溢出归档组件明细模板
    public static let importPendingPluginsDetailFormat: String = "已安装 %d 个待审核 Rust 插件（需审核启用后运行）。" // 导入待授权插件数明细模板
    public static let importGoToPluginsBtn: String = "前往 Rust 插件页" // 导入成功横幅直达设置 Rust 插件分页按钮文案
    public static let importUndoingBtn: String = "正在撤销…" // 方案导入撤销执行中的按钮加载文案
    public static let importWallpaperWarningPrefix: String = "壁纸未应用（不影响已导入组件）：" // 导入后置壁纸应用非致命告警前缀
    public static let importLibrarySaveWarningPrefix: String = "未能同步存入本地方案库（不影响已导入组件）：" // 导入后置入库非致命告警前缀
    public static let importNonFatalWarningsHeader: String = "附带提醒（桌面组件已成功生效）" // 导入成功横幅内非致命警告小节标题
    public static let heroSaveOrExportBtn: String = "保存 / 导出当前桌面…" // 方案管理页 Hero 合并后的主导出入口按钮文案
    public static let sheetHeaderTopPadding: CGFloat = 28 // 隐藏系统标题栏后弹窗顶栏避让窗口控制钮的顶部内边距点数
}
