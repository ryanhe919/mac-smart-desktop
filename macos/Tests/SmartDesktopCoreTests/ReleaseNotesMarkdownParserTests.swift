// 验证发布说明 Markdown 解析器的块级语法、行内富文本、词边界保护、安全链接与真实发布样例。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 ReleaseNotesMarkdownParser 块级与行内解析规则及单一信任边界安全降级的单元测试套件。
struct ReleaseNotesMarkdownParserTests {
    /// 验证空串、纯空白输入返回空块列表且 CRLF 与 CR 换行均正确归一化为 LF。
    @Test
    func emptyWhitespaceAndLineEndingNormalization() {
        #expect(ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdEmptyInput).isEmpty)
        #expect(ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdWhitespaceOnlyInput).isEmpty)

        let crlfBlocks = ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdCRLFInput)
        #expect(crlfBlocks == [
            .paragraph([.text(CoreTestConstants.mdCRLFExpectedFirstParagraph)]),
            .paragraph([.text(CoreTestConstants.mdCRLFExpectedSecondParagraph)]),
        ])

        let crBlocks = ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdCRInput)
        #expect(crBlocks == [
            .paragraph([.text(CoreTestConstants.mdCRExpectedFirstParagraph)]),
            .paragraph([.text(CoreTestConstants.mdCRExpectedSecondParagraph)]),
        ])
    }

    /// 验证 ATX H1 至 H6 标题解析、非空白标签排除、尾部井号剥离与合法井号保留。
    @Test
    func atxHeadingsLevelsDecorationAndNonHeadingHashtags() {
        let allLevels = ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdHeadingsAllLevelsInput)
        let expectedLevels = CoreTestConstants.mdHeadingsExpectedTitles.enumerated().map { offset, title in
            ReleaseNotesMarkdownBlock.heading(level: offset + CoreConstants.markdownMinHeadingLevel, inlines: [.text(title)])
        }
        #expect(allLevels == expectedLevels)

        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdHeadingNonHeadingHashtag)
                == [.paragraph([.text(CoreTestConstants.mdHeadingNonHeadingHashtag)])]
        )
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdHeadingSevenHashes)
                == [.paragraph([.text(CoreTestConstants.mdHeadingSevenHashes)])]
        )
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdHeadingTrailingDecoration)
                == [.heading(level: 2, inlines: [.text(CoreTestConstants.mdHeadingTrailingDecorationExpected)])]
        )
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdHeadingCSharp)
                == [.heading(level: 2, inlines: [.text(CoreTestConstants.mdHeadingCSharpExpected)])]
        )
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdHeadingInlineInput)
                == [.heading(level: 3, inlines: [
                    .text(CoreTestConstants.mdHeadingInlinePrefix),
                    .bold([.text(CoreTestConstants.mdHeadingInlineBold)]),
                    .text(CoreTestConstants.mdHeadingInlineSpace),
                    .code(CoreTestConstants.mdHeadingInlineCode),
                ])]
        )
    }

    /// 验证多种水平分隔线语法识别且不与相邻无序列表产生歧义冲突。
    @Test
    func horizontalDividersAndListSeparation() {
        for dividerCase in CoreTestConstants.mdDividerCases {
            #expect(ReleaseNotesMarkdownParser.parse(dividerCase) == [.divider])
        }

        let separated = ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdDividerAfterListInput)
        #expect(separated == [
            .unorderedList([ReleaseNotesMarkdownListItem(indentLevel: 0, inlines: [.text(CoreTestConstants.mdDividerListItemText)])]),
            .divider,
            .paragraph([.text(CoreTestConstants.mdDividerAfterText)]),
        ])

        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdNotDividerShortDashes)
                == [.paragraph([.text(CoreTestConstants.mdNotDividerShortDashes)])]
        )
    }

    /// 验证连续段落保留软换行并在遭遇各类块级起始语法时立即正确切分。
    @Test
    func paragraphsPreserveSoftLineBreaksAndStopAtBlockBoundaries() {
        let blocks = ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdParagraphBoundariesInput)
        #expect(blocks == [
            .paragraph([.text(CoreTestConstants.mdParagraphSoftBreakText)]),
            .heading(level: 2, inlines: [.text(CoreTestConstants.mdBoundaryHeadingText)]),
            .paragraph([.text(CoreTestConstants.mdBoundaryParaCText)]),
            .blockquote([.text(CoreTestConstants.mdBoundaryQuoteText)]),
            .paragraph([.text(CoreTestConstants.mdBoundaryParaDText)]),
            .unorderedList([ReleaseNotesMarkdownListItem(indentLevel: 0, inlines: [.text(CoreTestConstants.mdBoundaryBulletText)])]),
            .paragraph([.text(CoreTestConstants.mdBoundaryParaEText)]),
            .orderedList(
                start: CoreTestConstants.mdOrderedDefaultStart,
                items: [ReleaseNotesMarkdownListItem(indentLevel: 0, inlines: [.text(CoreTestConstants.mdBoundaryStepText)])]
            ),
            .paragraph([.text(CoreTestConstants.mdBoundaryParaFText)]),
            .divider,
            .paragraph([.text(CoreTestConstants.mdBoundaryParaGText)]),
            .codeBlock(language: nil, code: CoreTestConstants.mdBoundaryCodeText),
        ])
    }

    /// 验证连续引用块行合并为单个节点并完整解析内部行内富文本样式。
    @Test
    func blockquotesMergeConsecutiveLinesAndParseInlines() {
        let blocks = ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdBlockquoteMultiLineInput)
        #expect(blocks == [
            .blockquote([
                .text(CoreTestConstants.mdBlockquoteFirstLine),
                .bold([.text(CoreTestConstants.mdBlockquoteStrong)]),
                .text(CoreTestConstants.mdBlockquoteConnector),
                .code(CoreTestConstants.mdBlockquoteInlineCode),
                .text(CoreTestConstants.mdBlockquoteTail),
            ]),
        ])
    }

    /// 验证无序与有序列表多标记、空格与制表符嵌套层级、超深钳制及自定义起始编号。
    @Test
    func unorderedAndOrderedListsWithIndentationAndDepthClamping() {
        let unorderedBlocks = ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdUnorderedListIndentInput)
        let expectedUnorderedItems = CoreTestConstants.mdUnorderedExpectedItems.map { item in
            ReleaseNotesMarkdownListItem(indentLevel: item.indent, inlines: [.text(item.text)])
        }
        #expect(unorderedBlocks == [.unorderedList(expectedUnorderedItems)])

        let defaultOrdered = ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdOrderedDefaultInput)
        #expect(defaultOrdered == [
            .orderedList(start: CoreTestConstants.mdOrderedDefaultStart, items: [
                ReleaseNotesMarkdownListItem(indentLevel: 0, inlines: [.text(CoreTestConstants.mdOrderedFirstText)]),
                ReleaseNotesMarkdownListItem(indentLevel: 0, inlines: [.text(CoreTestConstants.mdOrderedSecondText)]),
            ]),
        ])

        let customOrdered = ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdOrderedCustomStartInput)
        #expect(customOrdered == [
            .orderedList(start: CoreTestConstants.mdOrderedCustomStart, items: [
                ReleaseNotesMarkdownListItem(indentLevel: 0, inlines: [.text(CoreTestConstants.mdOrderedThirdText)]),
                ReleaseNotesMarkdownListItem(indentLevel: 1, inlines: [.text(CoreTestConstants.mdOrderedNestedText)]),
                ReleaseNotesMarkdownListItem(indentLevel: 0, inlines: [.text(CoreTestConstants.mdOrderedFifthText)]),
            ]),
        ])
    }

    /// 验证反引号与波浪号围栏代码块、无语言块、未闭合截断优雅消费及单行三反引号防误判。
    @Test
    func fencedCodeBlocksLanguagesUnclosedEOFAndSingleLineInline() {
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdFenceBashInput)
                == [.codeBlock(language: CoreTestConstants.mdFenceBashLang, code: CoreTestConstants.mdFenceBashCode)]
        )
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdFenceTildeSwiftInput)
                == [.codeBlock(language: CoreTestConstants.mdFenceSwiftLang, code: CoreTestConstants.mdFenceSwiftCode)]
        )
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdFenceNoLangInput)
                == [.codeBlock(language: nil, code: CoreTestConstants.mdFenceNoLangCode)]
        )
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdFenceUnclosedInput)
                == [.codeBlock(language: CoreTestConstants.mdFenceUnclosedLang, code: CoreTestConstants.mdFenceUnclosedCode)]
        )
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdSingleLineTripleBacktickInput)
                == [.paragraph([.code(CoreTestConstants.mdSingleLineInlineCodeExpected)])]
        )
    }

    /// 验证反斜杠转义、双反引号包裹反引号及行内代码内部标记按字面保留。
    @Test
    func inlineEscapesAndCodeSpans() {
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdEscapesInput)
                == [.paragraph([.text(CoreTestConstants.mdEscapesExpected)])]
        )

        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdInlineCodeDoubleTicksInput)
                == [.paragraph([
                    .code(CoreTestConstants.mdInlineCodeFirst),
                    .text(CoreTestConstants.mdNestedAnd),
                    .code(CoreTestConstants.mdInlineCodeSecond),
                    .text(CoreTestConstants.mdNestedAnd),
                    .code(CoreTestConstants.mdInlineCodeLiteralBold),
                ])]
        )
    }

    /// 验证粗体、斜体、删除线、粗斜体及粗体内嵌套代码斜体链接的行内解析结果。
    @Test
    func inlineFormattedAndNestedSpans() throws {
        let space = CoreTestConstants.mdHeadingInlineSpace
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdInlineStylesInput)
                == [.paragraph([
                    .bold([.text(CoreTestConstants.mdStyleBold)]),
                    .text(space),
                    .bold([.text(CoreTestConstants.mdStyleStrong)]),
                    .text(space),
                    .italic([.text(CoreTestConstants.mdStyleItal)]),
                    .text(space),
                    .italic([.text(CoreTestConstants.mdStyleEmph)]),
                    .text(space),
                    .strikethrough([.text(CoreTestConstants.mdStyleDel)]),
                    .text(space),
                    .bold([.italic([.text(CoreTestConstants.mdStyleBoth)])]),
                ])]
        )

        let docsURL = try #require(URL(string: CoreTestConstants.mdNestedLinkURL))
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdNestedInBoldInput)
                == [.paragraph([
                    .bold([
                        .text(CoreTestConstants.mdNestedPrefix),
                        .code(CoreTestConstants.mdNestedCode),
                        .text(CoreTestConstants.mdNestedMiddle),
                        .italic([.text(CoreTestConstants.mdStyleItal)]),
                        .text(CoreTestConstants.mdNestedAnd),
                        .link(label: CoreTestConstants.mdNestedLinkLabel, url: docsURL),
                    ]),
                ])]
        )
    }

    /// 验证下划线标识符词边界保护、未闭合标记及超深递归嵌套的安全降级行为。
    @Test
    func wordBoundaryProtectionAndSafeDegradation() {
        for literal in CoreTestConstants.mdWordBoundaryLiterals {
            #expect(ReleaseNotesMarkdownParser.parse(literal) == [.paragraph([.text(literal)])])
        }

        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdWordBoundaryItalicInput)
                == [.paragraph([
                    .text(CoreTestConstants.mdWordBoundaryPrefix),
                    .italic([.text(CoreTestConstants.mdWordBoundaryInner)]),
                    .text(CoreTestConstants.mdWordBoundarySuffix),
                ])]
        )

        for unclosed in CoreTestConstants.mdUnclosedMarkers {
            #expect(ReleaseNotesMarkdownParser.parse(unclosed) == [.paragraph([.text(unclosed)])])
        }

        let deepExpected: [ReleaseNotesMarkdownBlock] = [
            .paragraph([
                .bold([
                    .text(CoreTestConstants.mdOverDeepAOpen),
                    .strikethrough([
                        .text(CoreTestConstants.mdOverDeepBOpen),
                        .italic([
                            .text(CoreTestConstants.mdOverDeepCOpen),
                            .italic([
                                .text(
                                    CoreTestConstants.mdOverDeepDOpen
                                        + CoreTestConstants.mdOverDeepLiteralInner
                                        + CoreTestConstants.mdOverDeepDClose
                                ),
                            ]),
                            .text(CoreTestConstants.mdOverDeepCClose),
                        ]),
                        .text(CoreTestConstants.mdOverDeepBClose),
                    ]),
                    .text(CoreTestConstants.mdOverDeepAClose),
                ]),
            ]),
        ]
        #expect(ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdOverDeepNestingInput) == deepExpected)
    }

    /// 验证 Markdown 链接单一信任边界放行 HTTP/HTTPS 并安全降级危险协议与非法地址。
    @Test
    func markdownLinksEnforceSingleTrustBoundary() throws {
        let httpsURL = try #require(URL(string: CoreTestConstants.mdAllowedHTTPSLinkURL))
        let httpURL = try #require(URL(string: CoreTestConstants.mdAllowedHTTPLinkURL))
        let betaURL = try #require(URL(string: CoreTestConstants.mdEscapedBracketLinkURL))

        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdAllowedHTTPSLinkInput)
                == [.paragraph([.link(label: CoreTestConstants.mdAllowedHTTPSLinkLabel, url: httpsURL)])]
        )
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdAllowedHTTPLinkInput)
                == [.paragraph([.link(label: CoreTestConstants.mdAllowedHTTPLinkLabel, url: httpURL)])]
        )
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdEscapedBracketLinkInput)
                == [.paragraph([.link(label: CoreTestConstants.mdEscapedBracketLinkLabel, url: betaURL)])]
        )

        for blockedInput in CoreTestConstants.mdBlockedLinkInputs {
            #expect(
                ReleaseNotesMarkdownParser.parse(blockedInput)
                    == [.paragraph([.text(CoreTestConstants.mdBlockedLinkFallbackText)])]
            )
        }
    }

    /// 验证真实 GitHub Releases 样例解析、中英文裸链接尾随标点剥离与平衡括号 URL 保留。
    @Test
    func gitHubReleasesRealSampleAndBareAutolinkPunctuation() throws {
        let sampleBlocks = ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdGitHubReleaseRealSample)
        #expect(sampleBlocks.count == CoreTestConstants.mdReleaseSampleBlockCount)
        #expect(sampleBlocks[0] == .heading(level: 3, inlines: [.text(CoreTestConstants.mdReleaseSampleInstallHeading)]))

        let prURL = try #require(URL(string: CoreTestConstants.mdReleaseSamplePRURL))
        let changelogURL = try #require(URL(string: CoreTestConstants.mdReleaseSampleChangelogURL))
        #expect(containsInline(.code(CoreTestConstants.mdReleaseSampleStateDBCode), in: sampleBlocks[3]))
        #expect(containsInline(.link(label: CoreTestConstants.mdReleaseSamplePRURL, url: prURL), in: sampleBlocks[5]))
        #expect(containsInline(.link(label: CoreTestConstants.mdReleaseSampleChangelogURL, url: changelogURL), in: sampleBlocks[6]))

        let repoURL = try #require(URL(string: CoreTestConstants.mdAllowedHTTPSLinkURL))
        let notesURL = try #require(URL(string: CoreTestConstants.mdAutolinkSecondURL))
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdAutolinkPunctuationInput)
                == [.paragraph([
                    .text(CoreTestConstants.mdAutolinkChinesePrefix),
                    .link(label: CoreTestConstants.mdAllowedHTTPSLinkURL, url: repoURL),
                    .text(CoreTestConstants.mdAutolinkMiddleText),
                    .link(label: CoreTestConstants.mdAutolinkSecondURL, url: notesURL),
                    .text(CoreTestConstants.mdAutolinkTrailingText),
                ])]
        )

        let wikiURL = try #require(URL(string: CoreTestConstants.mdAutolinkWikipediaURL))
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdAutolinkWikipediaInput)
                == [.paragraph([
                    .text(CoreTestConstants.mdAutolinkReadPrefix),
                    .link(label: CoreTestConstants.mdAutolinkWikipediaURL, url: wikiURL),
                    .text(CoreTestConstants.mdNestedAnd),
                    .link(label: CoreTestConstants.mdAutolinkWikipediaURL, url: wikiURL),
                    .text(CoreTestConstants.mdAutolinkPeriodSuffix),
                ])]
        )
    }

    /// 递归判断单个块级 AST 节点内是否包含指定的目标行内节点。
    private func containsInline(_ target: ReleaseNotesMarkdownInline, in block: ReleaseNotesMarkdownBlock) -> Bool {
        switch block {
        case let .heading(_, inlines), let .paragraph(inlines), let .blockquote(inlines):
            return inlines.contains(target)
        case let .unorderedList(items), let .orderedList(_, items):
            return items.contains { $0.inlines.contains(target) }
        case .codeBlock, .divider:
            return false
        }
    }
}
