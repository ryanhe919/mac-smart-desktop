// 验证发布说明 Markdown 解析器的链接安全边界、有序列表边界与嵌套、复合强调及线性时间防 DoS 回归。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 ReleaseNotesMarkdownParser 安全加固、有序列表边界嵌套、复杂嵌套强调与恶意输入性能的回归测试套件。
struct ReleaseNotesMarkdownHardeningTests {
    /// 验证危险协议变体、凭证信息、反斜杠与控制字符均在链接与裸链接入口被严格拦截或截断。
    @Test
    func linkSecurityBlocksUnsafeURLsAndControlCharacters() throws {
        for blockedInput in CoreTestConstants.mdSecurityBlockedLinkInputs {
            #expect(
                ReleaseNotesMarkdownParser.parse(blockedInput)
                    == [.paragraph([.text(CoreTestConstants.mdBlockedLinkFallbackText)])]
            )
        }

        for blockedAutolink in CoreTestConstants.mdBareAutolinkBlockedInputs {
            #expect(
                ReleaseNotesMarkdownParser.parse(blockedAutolink)
                    == [.paragraph([.text(blockedAutolink)])]
            )
        }

        let cleanURL = try #require(URL(string: CoreTestConstants.mdBareAutolinkNulURL))
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdBareAutolinkNulInput)
                == [.paragraph([
                    .link(label: CoreTestConstants.mdBareAutolinkNulURL, url: cleanURL),
                    .text(CoreTestConstants.mdBareAutolinkNulSuffix),
                ])]
        )
    }

    /// 验证双引号与单引号可选链接标题正确剥离及路径中包含 @ 符号的合法地址正常放行。
    @Test
    func linkParserAllowsQuotedTitlesAndPathAtSign() throws {
        let docsURL = try #require(URL(string: CoreTestConstants.mdTitleLinkURL))
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdTitleDoubleQuotedLinkInput)
                == [.paragraph([.link(label: CoreTestConstants.mdTitleLinkLabel, url: docsURL)])]
        )
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdTitleSingleQuotedLinkInput)
                == [.paragraph([.link(label: CoreTestConstants.mdTitleLinkLabel, url: docsURL)])]
        )

        let pathAtURL = try #require(URL(string: CoreTestConstants.mdPathAtSignURL))
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdPathAtSignLinkInput)
                == [.paragraph([.link(label: CoreTestConstants.mdPathAtSignLinkLabel, url: pathAtURL)])]
        )
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdPathAtSignURL)
                == [.paragraph([.link(label: CoreTestConstants.mdPathAtSignURL, url: pathAtURL)])]
        )
    }

    /// 验证有序列表九位上限规则、多级缩进独立编号、退回外层重置及 Int.max 饱和防溢出。
    @Test
    func orderedListBoundsNestedResolutionAndSaturation() throws {
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdOrderedIntMaxParagraphInput)
                == [.paragraph([.text(CoreTestConstants.mdOrderedIntMaxParagraphInput)])]
        )
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdOrderedTenDigitParagraphInput)
                == [.paragraph([.text(CoreTestConstants.mdOrderedTenDigitParagraphInput)])]
        )
        #expect(
            ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdOrderedNineDigitValidInput)
                == [.orderedList(
                    start: CoreTestConstants.mdOrderedNineDigitStart,
                    items: [ReleaseNotesMarkdownListItem(indentLevel: 0, inlines: [.text(CoreTestConstants.mdOrderedBoundaryItemText)])]
                )]
        )

        let nestedList = try #require(extractOrderedList(from: ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdOrderedNestedResolveInput)))
        #expect(
            ReleaseNotesMarkdownParser.resolveOrderedListNumbers(start: nestedList.start, items: nestedList.items)
                == CoreTestConstants.mdOrderedNestedExpectedNumbers
        )

        let resetList = try #require(extractOrderedList(from: ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdOrderedOutdentResetInput)))
        #expect(
            ReleaseNotesMarkdownParser.resolveOrderedListNumbers(start: resetList.start, items: resetList.items)
                == CoreTestConstants.mdOrderedOutdentResetExpectedNumbers
        )

        let saturatedItems = CoreTestConstants.mdOrderedSaturationLabels.map {
            ReleaseNotesMarkdownListItem(indentLevel: 0, inlines: [.text($0)])
        }
        #expect(
            ReleaseNotesMarkdownParser.resolveOrderedListNumbers(start: Int.max, items: saturatedItems)
                == CoreTestConstants.mdOrderedSaturationExpectedNumbers
        )
    }

    /// 验证三星号、三下划线及末尾对齐混合粗斜体嵌套结构的正确 AST 解析。
    @Test
    func nestedEmphasisParsesTripleDelimitersAndMixedNesting() {
        let expectedTriple: [ReleaseNotesMarkdownBlock] = [
            .paragraph([.bold([.italic([.text(CoreTestConstants.mdNestedBoldItalicText)])])]),
        ]
        #expect(ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdNestedTripleStarInput) == expectedTriple)
        #expect(ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdNestedTripleUnderscoreInput) == expectedTriple)

        let expectedBoldWithInnerItalic: [ReleaseNotesMarkdownBlock] = [
            .paragraph([
                .bold([
                    .text(CoreTestConstants.mdNestedFixedPrefix),
                    .italic([.text(CoreTestConstants.mdNestedCriticalText)]),
                ]),
            ]),
        ]
        #expect(ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdNestedBoldInnerStarInput) == expectedBoldWithInnerItalic)
        #expect(ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdNestedBoldInnerUnderscoreInput) == expectedBoldWithInnerItalic)

        let expectedItalicWithInnerBold: [ReleaseNotesMarkdownBlock] = [
            .paragraph([
                .italic([
                    .text(CoreTestConstants.mdNestedItalicPrefix),
                    .bold([.text(CoreTestConstants.mdNestedItalicInnerBoldText)]),
                ]),
            ]),
        ]
        #expect(ReleaseNotesMarkdownParser.parse(CoreTestConstants.mdNestedItalicInnerBoldInput) == expectedItalicWithInnerBold)
    }

    /// 验证高频未闭合强调标记、括号与互异反引号序列等恶意 DoS 输入可在线性时间内干净完成。
    @Test
    func adversarialInlineInputCompletesRapidlyAndCleanly() {
        let payload = buildAdversarialInput()
        var parsedBlocks: [ReleaseNotesMarkdownBlock] = []
        let elapsed = ContinuousClock().measure {
            parsedBlocks = ReleaseNotesMarkdownParser.parse(payload)
        }
        #expect(parsedBlocks == [.paragraph([.text(payload)])])
        #expect(elapsed < Duration.seconds(CoreTestConstants.mdAdversarialMaxElapsedSeconds))
    }

    /// 从仅含单个有序列表块的解析结果中提取起始编号与列表项数组。
    private func extractOrderedList(
        from blocks: [ReleaseNotesMarkdownBlock]
    ) -> (start: Int, items: [ReleaseNotesMarkdownListItem])? {
        guard case let .orderedList(start, items) = blocks.first, blocks.dropFirst().isEmpty else {
            return nil
        }
        return (start, items)
    }

    /// 构造组合未闭合强调标记、未闭合链接括号与互异长度反引号的恶意线性压测输入。
    private func buildAdversarialInput() -> String {
        let stars = String(repeating: CoreTestConstants.mdAdversarialStarToken, count: CoreTestConstants.mdAdversarialRepeatCount)
        let underscores = String(repeating: CoreTestConstants.mdAdversarialUnderscoreToken, count: CoreTestConstants.mdAdversarialRepeatCount)
        let brackets = String(repeating: CoreTestConstants.mdAdversarialBracketToken, count: CoreTestConstants.mdAdversarialRepeatCount)
        let backticks = (CoreConstants.markdownSingleDelimiterWidth ... CoreTestConstants.mdAdversarialMaxBacktickRun)
            .map { String(repeating: CoreConstants.markdownBacktickChar, count: $0) }
            .joined(separator: CoreTestConstants.mdAdversarialBacktickSeparator)
        return stars + underscores + brackets + backticks
    }
}
