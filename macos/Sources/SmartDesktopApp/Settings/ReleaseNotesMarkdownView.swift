// 将发布说明 Markdown AST 渲染为适配 OhMyMac 主题与无障碍降透明的原生 SwiftUI 富文本视图。
import SmartDesktopCore
import SwiftUI

/// 原生渲染 GitHub Releases Markdown 块级与行内富文本内容的设置页子视图。
struct ReleaseNotesMarkdownView: View {
    /// 已解析完成的发布说明块级 AST 节点数组。
    let blocks: [ReleaseNotesMarkdownBlock]

    /// 读取系统级降低透明度无障碍开关状态。
    @Environment(\.accessibilityReduceTransparency) private var systemReducedTransparency
    /// 读取应用级主题同步的降低透明度状态。
    @Environment(\.sdReducedTransparency) private var themeReducedTransparency

    /// 从原始 Markdown 文本解析并初始化发布说明渲染视图。
    init(markdown: String) {
        self.init(blocks: ReleaseNotesMarkdownParser.parse(markdown))
    }

    /// 使用预解析的块级 AST 数组初始化发布说明渲染视图。
    init(blocks: [ReleaseNotesMarkdownBlock]) {
        self.blocks = blocks
    }

    /// 排布全部 Markdown 块级元素并开启原生文本复制选择能力。
    var body: some View {
        VStack(alignment: .leading, spacing: UpdateSettingsText.markdownBlockSpacing) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                blockView(block, isFirst: index == 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    /// 聚合系统与应用级降透明开关以决定高对比实底样式。
    private var isReducedTransparency: Bool {
        systemReducedTransparency || themeReducedTransparency
    }

    /// 返回与外层更新说明底框清晰分层的代码区自适应实底颜色。
    private var codeSurfaceColor: Color {
        isReducedTransparency ? SettingsTheme.paper : SettingsTheme.field
    }

    /// 根据单个块级 AST 节点类型分发至对应原生布局视图。
    @ViewBuilder
    private func blockView(_ block: ReleaseNotesMarkdownBlock, isFirst: Bool) -> some View {
        switch block {
        case let .heading(level, inlines):
            headingView(level: level, inlines: inlines, isFirst: isFirst)
        case let .paragraph(inlines):
            richText(inlines, fontSize: SettingsMetrics.font.sub, foreground: SettingsTheme.ink)
        case let .unorderedList(items):
            unorderedListView(items)
        case let .orderedList(start, items):
            orderedListView(start: start, items: items)
        case let .codeBlock(language, code):
            codeBlockView(language: language, code: code)
        case let .blockquote(inlines):
            blockquoteView(inlines)
        case .divider:
            Rectangle()
                .fill(SettingsTheme.line)
                .frame(height: SettingsMetrics.divider.thickness)
                .padding(.vertical, UpdateSettingsText.markdownDividerVerticalPadding)
                .accessibilityHidden(true)
        }
    }

    /// 渲染分级加粗标题并在非首块位置增加柔和上分隔间距。
    private func headingView(level: Int, inlines: [ReleaseNotesMarkdownInline], isFirst: Bool) -> some View {
        let fontSize = level <= UpdateSettingsText.markdownHeadingLargeMaxLevel
            ? SettingsMetrics.font.body
            : SettingsMetrics.font.sub
        return richText(inlines, fontSize: fontSize, isBold: true, foreground: SettingsTheme.ink)
            .padding(.top, isFirst ? 0 : UpdateSettingsText.markdownHeadingTopSpacing)
            .accessibilityAddTraits(.isHeader)
    }

    /// 渲染带悬挂对齐圆点与缩进层级的无序列表。
    private func unorderedListView(_ items: [ReleaseNotesMarkdownListItem]) -> some View {
        VStack(alignment: .leading, spacing: UpdateSettingsText.markdownListItemSpacing) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: UpdateSettingsText.markdownListMarkerGap) {
                    Text(item.indentLevel == 0 ? UpdateSettingsText.markdownPrimaryBullet : UpdateSettingsText.markdownNestedBullet)
                        .font(.system(size: SettingsMetrics.font.sub, weight: .semibold))
                        .foregroundStyle(SettingsTheme.detail)
                        .frame(width: UpdateSettingsText.markdownListBulletWidth, alignment: .center)
                    richText(item.inlines, fontSize: SettingsMetrics.font.sub, foreground: SettingsTheme.ink)
                }
                .padding(.leading, CGFloat(item.indentLevel) * UpdateSettingsText.markdownListIndentStep)
            }
        }
    }

    /// 渲染带等宽数字编号与按缩进层级独立计数的有序列表。
    private func orderedListView(start: Int, items: [ReleaseNotesMarkdownListItem]) -> some View {
        let numbers = ReleaseNotesMarkdownParser.resolveOrderedListNumbers(start: start, items: items)
        return VStack(alignment: .leading, spacing: UpdateSettingsText.markdownListItemSpacing) {
            ForEach(Array(items.enumerated()), id: \.offset) { offset, item in
                HStack(alignment: .firstTextBaseline, spacing: UpdateSettingsText.markdownListMarkerGap) {
                    Text("\(numbers[offset])\(UpdateSettingsText.markdownOrderedMarkerSuffix)")
                        .font(.system(size: SettingsMetrics.font.sub))
                        .monospacedDigit()
                        .foregroundStyle(SettingsTheme.detail)
                        .frame(minWidth: UpdateSettingsText.markdownListOrderedMinWidth, alignment: .trailing)
                    richText(item.inlines, fontSize: SettingsMetrics.font.sub, foreground: SettingsTheme.ink)
                }
                .padding(.leading, CGFloat(item.indentLevel) * UpdateSettingsText.markdownListIndentStep)
            }
        }
    }

    /// 渲染带左侧细垂直强调条与柔和内缩的引用块。
    private func blockquoteView(_ inlines: [ReleaseNotesMarkdownInline]) -> some View {
        let barShape = RoundedRectangle(cornerRadius: UpdateSettingsText.markdownQuoteBarCornerRadius, style: .continuous)
        let barColor = isReducedTransparency
            ? SettingsTheme.accentBlue
            : SettingsTheme.accentBlue.opacity(UpdateSettingsText.markdownQuoteBarOpacity)
        return richText(inlines, fontSize: SettingsMetrics.font.sub, foreground: SettingsTheme.detail)
            .padding(.leading, UpdateSettingsText.markdownQuoteLeadingPadding)
            .padding(.vertical, UpdateSettingsText.markdownQuoteVerticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                barShape
                    .fill(barColor)
                    .frame(width: UpdateSettingsText.markdownQuoteBarWidth)
            }
    }

    /// 渲染带可选语言标识、水平滚动与圆角内嵌底衬的等宽代码块。
    private func codeBlockView(language: String?, code: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: UpdateSettingsText.markdownCodeBlockCornerRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: UpdateSettingsText.markdownCodeBlockHeaderGap) {
            if let language, !language.isEmpty {
                Text(language)
                    .font(.system(size: SettingsMetrics.font.micro, weight: .medium, design: .monospaced))
                    .foregroundStyle(SettingsTheme.detail)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                    .foregroundStyle(SettingsTheme.ink)
                    .fixedSize(horizontal: true, vertical: true)
            }
        }
        .padding(.horizontal, UpdateSettingsText.markdownCodeBlockPaddingH)
        .padding(.vertical, UpdateSettingsText.markdownCodeBlockPaddingV)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(codeSurfaceColor, in: shape)
        .overlay(shape.strokeBorder(SettingsTheme.edge, lineWidth: SettingsMetrics.divider.thickness))
    }

    /// 将行内节点序列转换为防垂直截断的 SwiftUI 富文本视图。
    private func richText(
        _ inlines: [ReleaseNotesMarkdownInline],
        fontSize: CGFloat,
        isBold: Bool = false,
        foreground: Color
    ) -> some View {
        let context = InlineStyleContext(fontSize: fontSize, isBold: isBold, baseForeground: foreground)
        return Text(buildAttributedString(from: inlines, context: context))
            .tint(SettingsTheme.accentBlue)
            .lineSpacing(UpdateSettingsText.markdownLineSpacing)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 承载递归构建富文本属性串过程中的继承排版上下文。
    private struct InlineStyleContext {
        /// 当前文本段使用的字号大小。
        let fontSize: CGFloat
        /// 指示当前文本段是否继承粗体字重。
        var isBold: Bool = false
        /// 指示当前文本段是否继承斜体字形。
        var isItalic: Bool = false
        /// 指示当前文本段是否继承删除线装饰。
        var isStrikethrough: Bool = false
        /// 当前文本段默认使用的自适应前景色。
        let baseForeground: Color

        /// 返回基于当前上下文应用局部样式覆盖后的新副本。
        func applying(_ mutate: (inout InlineStyleContext) -> Void) -> InlineStyleContext {
            var copy = self
            mutate(&copy)
            return copy
        }
    }

    /// 递归组装整组行内 AST 节点对应的 SwiftUI AttributedString。
    private func buildAttributedString(
        from inlines: [ReleaseNotesMarkdownInline],
        context: InlineStyleContext
    ) -> AttributedString {
        var combined = AttributedString()
        for inline in inlines {
            combined.append(renderInline(inline, context: context))
        }
        return combined
    }

    /// 将单个行内 AST 节点转换为带字体、颜色、底衬与链接属性的富文本段。
    private func renderInline(_ inline: ReleaseNotesMarkdownInline, context: InlineStyleContext) -> AttributedString {
        switch inline {
        case let .text(string):
            return styledRun(string, context: context, foreground: context.isStrikethrough ? SettingsTheme.detail : context.baseForeground)
        case let .bold(children):
            return buildAttributedString(from: children, context: context.applying { $0.isBold = true })
        case let .italic(children):
            return buildAttributedString(from: children, context: context.applying { $0.isItalic = true })
        case let .strikethrough(children):
            return buildAttributedString(from: children, context: context.applying { $0.isStrikethrough = true })
        case let .code(snippet):
            var run = AttributedString(snippet)
            run.font = .system(size: SettingsMetrics.font.mono, design: .monospaced)
            run.foregroundColor = SettingsTheme.ink
            run.backgroundColor = codeSurfaceColor
            if context.isStrikethrough { run.strikethroughStyle = .single }
            return run
        case let .link(label, url):
            var run = styledRun(label, context: context, foreground: SettingsTheme.accentBlue)
            run.link = url
            run.underlineStyle = .single
            return run
        }
    }

    /// 按继承排版上下文构造普通文本或链接标签的基础富文本段。
    private func styledRun(_ text: String, context: InlineStyleContext, foreground: Color) -> AttributedString {
        var run = AttributedString(text)
        let baseFont = Font.system(size: context.fontSize, weight: context.isBold ? .semibold : .regular)
        run.font = context.isItalic ? baseFont.italic() : baseFont
        run.foregroundColor = foreground
        if context.isStrikethrough { run.strikethroughStyle = .single }
        return run
    }
}
