// 将助手消息中的常用 Markdown 语法零依赖、XSS 安全地渲染为 Liquid Glass React 节点。
import { Fragment, type ReactNode, useMemo } from "react";
import { ASSISTANT_MARKDOWN_CONSTANTS } from "./constants";

/** 助手消息轻量 Markdown 渲染组件属性契约。 */
export interface AssistantMarkdownProps {
  content: string;
}

/** 行内纯文本、行内代码与加粗片段 AST 节点定义。 */
type MarkdownInlineNode =
  | { kind: "text"; key: string; value: string }
  | { kind: "code"; key: string; value: string }
  | { kind: "bold"; key: string; children: readonly MarkdownInlineNode[] };

/** 段落单行文本及稳定渲染键定义。 */
interface MarkdownTextLine {
  key: string;
  value: string;
}

/** 列表单项文本及稳定渲染键定义。 */
interface MarkdownListItem {
  key: string;
  value: string;
}

/** 块级段落、无序列表、有序列表与围栏代码块 AST 节点定义。 */
type MarkdownBlockNode =
  | { kind: "paragraph"; key: string; lines: readonly MarkdownTextLine[] }
  | { kind: "unordered-list"; key: string; items: readonly MarkdownListItem[] }
  | { kind: "ordered-list"; key: string; start: number; items: readonly MarkdownListItem[] }
  | { kind: "code-block"; key: string; code: string };

/** 块级解析单步消费结果结构定义。 */
interface BlockConsumeResult {
  block: MarkdownBlockNode;
  nextIndex: number;
}

/** 行内标记定位结果结构定义。 */
interface InlineMarkerMatch {
  index: number;
  kind: "code" | "bold";
}

/** 行内闭合片段消费结果结构定义。 */
interface InlineSpanConsumeResult {
  node: MarkdownInlineNode;
  nextIndex: number;
}

/** 向后查找与起始围栏匹配的闭合围栏行索引，未闭合时返回未命中哨兵值。 */
function findClosingFenceIndex(lines: readonly string[], startIndex: number): number {
  for (let idx = startIndex + 1; idx < lines.length; idx += 1) {
    const line = lines[idx];
    if (line !== undefined && ASSISTANT_MARKDOWN_CONSTANTS.CODE_FENCE_CLOSE_PATTERN.test(line)) {
      return idx;
    }
  }
  return ASSISTANT_MARKDOWN_CONSTANTS.NOT_FOUND_INDEX;
}

/** 判断指定行是否触发空行、列表或闭合围栏代码块的段落切分边界。 */
function isBlockBoundaryLine(lines: readonly string[], index: number): boolean {
  const line = lines[index];
  if (line === undefined || line.trim().length === 0) {
    return true;
  }
  if (
    ASSISTANT_MARKDOWN_CONSTANTS.UNORDERED_LIST_PATTERN.test(line) ||
    ASSISTANT_MARKDOWN_CONSTANTS.ORDERED_LIST_PATTERN.test(line)
  ) {
    return true;
  }
  if (ASSISTANT_MARKDOWN_CONSTANTS.CODE_FENCE_OPEN_PATTERN.test(line)) {
    return findClosingFenceIndex(lines, index) !== ASSISTANT_MARKDOWN_CONSTANTS.NOT_FOUND_INDEX;
  }
  return false;
}

/** 从指定行连续收集无序列表项并生成无序列表块。 */
function consumeUnorderedList(lines: readonly string[], startIndex: number): BlockConsumeResult {
  const items: MarkdownListItem[] = [];
  let idx = startIndex;
  while (idx < lines.length) {
    const line = lines[idx];
    const match =
      line === undefined ? null : ASSISTANT_MARKDOWN_CONSTANTS.UNORDERED_LIST_PATTERN.exec(line);
    const itemText = match?.[1];
    if (itemText === undefined) {
      break;
    }
    items.push({ key: `ul-item-${idx}`, value: itemText });
    idx += 1;
  }
  return { block: { kind: "unordered-list", key: `ul-${startIndex}`, items }, nextIndex: idx };
}

/** 从指定行连续收集有序列表项并解析起始编号。 */
function consumeOrderedList(lines: readonly string[], startIndex: number): BlockConsumeResult {
  const items: MarkdownListItem[] = [];
  let start: number = ASSISTANT_MARKDOWN_CONSTANTS.DEFAULT_ORDERED_START;
  let idx = startIndex;
  while (idx < lines.length) {
    const line = lines[idx];
    const match =
      line === undefined ? null : ASSISTANT_MARKDOWN_CONSTANTS.ORDERED_LIST_PATTERN.exec(line);
    const rawNumber = match?.[1];
    const itemText = match?.[2];
    if (rawNumber === undefined || itemText === undefined) {
      break;
    }
    if (items.length === 0) {
      const parsed = Number.parseInt(rawNumber, ASSISTANT_MARKDOWN_CONSTANTS.RADIX_DECIMAL);
      start = Number.isNaN(parsed) ? ASSISTANT_MARKDOWN_CONSTANTS.DEFAULT_ORDERED_START : parsed;
    }
    items.push({ key: `ol-item-${idx}`, value: itemText });
    idx += 1;
  }
  return {
    block: { kind: "ordered-list", key: `ol-${startIndex}`, start, items },
    nextIndex: idx,
  };
}

/** 从指定行连续收集普通文本行直至遇到段落切分边界。 */
function consumeParagraph(lines: readonly string[], startIndex: number): BlockConsumeResult {
  const collected: MarkdownTextLine[] = [];
  let idx = startIndex;
  while (idx < lines.length) {
    if (idx > startIndex && isBlockBoundaryLine(lines, idx)) {
      break;
    }
    const line = lines[idx];
    if (line !== undefined) {
      collected.push({ key: `line-${idx}`, value: line });
    }
    idx += 1;
  }
  return {
    block: { kind: "paragraph", key: `p-${startIndex}`, lines: collected },
    nextIndex: idx,
  };
}

/** 将助手消息文本按块级语法解析为段落、列表与围栏代码块序列。 */
function parseMarkdownBlocks(content: string): readonly MarkdownBlockNode[] {
  const lines = content.split(ASSISTANT_MARKDOWN_CONSTANTS.LINE_BREAK_PATTERN);
  const blocks: MarkdownBlockNode[] = [];
  let idx = 0;
  while (idx < lines.length) {
    const line = lines[idx];
    if (line === undefined || line.trim().length === 0) {
      idx += 1;
      continue;
    }
    if (ASSISTANT_MARKDOWN_CONSTANTS.CODE_FENCE_OPEN_PATTERN.test(line)) {
      const closeIdx = findClosingFenceIndex(lines, idx);
      if (closeIdx !== ASSISTANT_MARKDOWN_CONSTANTS.NOT_FOUND_INDEX) {
        blocks.push({
          kind: "code-block",
          key: `code-${idx}`,
          code: lines.slice(idx + 1, closeIdx).join(ASSISTANT_MARKDOWN_CONSTANTS.NEWLINE_JOINER),
        });
        idx = closeIdx + 1;
        continue;
      }
    }
    if (ASSISTANT_MARKDOWN_CONSTANTS.UNORDERED_LIST_PATTERN.test(line)) {
      const result = consumeUnorderedList(lines, idx);
      blocks.push(result.block);
      idx = result.nextIndex;
      continue;
    }
    if (ASSISTANT_MARKDOWN_CONSTANTS.ORDERED_LIST_PATTERN.test(line)) {
      const result = consumeOrderedList(lines, idx);
      blocks.push(result.block);
      idx = result.nextIndex;
      continue;
    }
    const result = consumeParagraph(lines, idx);
    blocks.push(result.block);
    idx = result.nextIndex;
  }
  return blocks;
}

/** 查找自指定偏移起最近出现的行内代码或加粗起始标记位置。 */
function findNextInlineMarker(
  text: string,
  fromIndex: number,
  allowBold: boolean,
): InlineMarkerMatch | null {
  const codeIdx = text.indexOf(ASSISTANT_MARKDOWN_CONSTANTS.INLINE_CODE_MARKER, fromIndex);
  const boldIdx = allowBold
    ? text.indexOf(ASSISTANT_MARKDOWN_CONSTANTS.INLINE_BOLD_MARKER, fromIndex)
    : ASSISTANT_MARKDOWN_CONSTANTS.NOT_FOUND_INDEX;
  if (
    codeIdx === ASSISTANT_MARKDOWN_CONSTANTS.NOT_FOUND_INDEX &&
    boldIdx === ASSISTANT_MARKDOWN_CONSTANTS.NOT_FOUND_INDEX
  ) {
    return null;
  }
  if (boldIdx === ASSISTANT_MARKDOWN_CONSTANTS.NOT_FOUND_INDEX) {
    return { index: codeIdx, kind: "code" };
  }
  if (codeIdx === ASSISTANT_MARKDOWN_CONSTANTS.NOT_FOUND_INDEX) {
    return { index: boldIdx, kind: "bold" };
  }
  return codeIdx < boldIdx ? { index: codeIdx, kind: "code" } : { index: boldIdx, kind: "bold" };
}

/** 尝试消费闭合的行内代码或加粗片段，未闭合或内容为空时安全返回空值。 */
function tryConsumeInlineSpan(
  text: string,
  markerIndex: number,
  kind: "code" | "bold",
  keyPrefix: string,
): InlineSpanConsumeResult | null {
  const marker =
    kind === "code"
      ? ASSISTANT_MARKDOWN_CONSTANTS.INLINE_CODE_MARKER
      : ASSISTANT_MARKDOWN_CONSTANTS.INLINE_BOLD_MARKER;
  const markerLen =
    kind === "code"
      ? ASSISTANT_MARKDOWN_CONSTANTS.INLINE_CODE_MARKER_LENGTH
      : ASSISTANT_MARKDOWN_CONSTANTS.INLINE_BOLD_MARKER_LENGTH;
  const contentStart = markerIndex + markerLen;
  const closeIndex = text.indexOf(marker, contentStart);
  if (closeIndex === ASSISTANT_MARKDOWN_CONSTANTS.NOT_FOUND_INDEX || closeIndex === contentStart) {
    return null;
  }
  const inner = text.slice(contentStart, closeIndex);
  const nextIndex = closeIndex + markerLen;
  if (kind === "code") {
    return {
      node: { kind: "code", key: `${keyPrefix}-c-${markerIndex}`, value: inner },
      nextIndex,
    };
  }
  return {
    node: {
      kind: "bold",
      key: `${keyPrefix}-b-${markerIndex}`,
      children: parseInlineTokens(inner, false, `${keyPrefix}-b-${markerIndex}`),
    },
    nextIndex,
  };
}

/** 将单行文本解析为纯文本、行内代码与加粗节点序列，未闭合标记安全降级为普通文本。 */
function parseInlineTokens(
  text: string,
  allowBold: boolean,
  keyPrefix: string,
): readonly MarkdownInlineNode[] {
  const nodes: MarkdownInlineNode[] = [];
  let plainStart = 0;
  let cursor = 0;
  while (cursor < text.length) {
    const marker = findNextInlineMarker(text, cursor, allowBold);
    if (marker === null) {
      break;
    }
    const span = tryConsumeInlineSpan(text, marker.index, marker.kind, keyPrefix);
    if (span === null) {
      cursor =
        marker.index +
        (marker.kind === "code"
          ? ASSISTANT_MARKDOWN_CONSTANTS.INLINE_CODE_MARKER_LENGTH
          : ASSISTANT_MARKDOWN_CONSTANTS.INLINE_BOLD_MARKER_LENGTH);
      continue;
    }
    if (marker.index > plainStart) {
      nodes.push({
        kind: "text",
        key: `${keyPrefix}-t-${plainStart}`,
        value: text.slice(plainStart, marker.index),
      });
    }
    nodes.push(span.node);
    plainStart = span.nextIndex;
    cursor = span.nextIndex;
  }
  if (plainStart < text.length) {
    nodes.push({
      kind: "text",
      key: `${keyPrefix}-t-${plainStart}`,
      value: text.slice(plainStart),
    });
  }
  return nodes;
}

/** 将行内 AST 节点序列渲染为安全的 React 虚拟 DOM 节点。 */
function renderInlineNodes(nodes: readonly MarkdownInlineNode[]): readonly ReactNode[] {
  return nodes.map((node) => {
    if (node.kind === "code") {
      return (
        <code key={node.key} className="sd-md-inline-code">
          {node.value}
        </code>
      );
    }
    if (node.kind === "bold") {
      return (
        <strong key={node.key} className="sd-md-strong">
          {renderInlineNodes(node.children)}
        </strong>
      );
    }
    return <Fragment key={node.key}>{node.value}</Fragment>;
  });
}

/** 将单个块级 Markdown 节点渲染为对应的段落、列表或围栏代码块元素。 */
function renderBlockNode(block: MarkdownBlockNode): ReactNode {
  if (block.kind === "code-block") {
    return (
      <pre key={block.key} className="sd-md-code-block sd-widget-scroll">
        <code className="sd-md-code-content">{block.code}</code>
      </pre>
    );
  }
  if (block.kind === "unordered-list") {
    return (
      <ul key={block.key} className="sd-md-list sd-md-list--unordered">
        {block.items.map((item) => (
          <li key={item.key} className="sd-md-list-item">
            {renderInlineNodes(parseInlineTokens(item.value, true, item.key))}
          </li>
        ))}
      </ul>
    );
  }
  if (block.kind === "ordered-list") {
    return (
      <ol
        key={block.key}
        {...(block.start === ASSISTANT_MARKDOWN_CONSTANTS.DEFAULT_ORDERED_START
          ? {}
          : { start: block.start })}
        className="sd-md-list sd-md-list--ordered"
      >
        {block.items.map((item) => (
          <li key={item.key} className="sd-md-list-item">
            {renderInlineNodes(parseInlineTokens(item.value, true, item.key))}
          </li>
        ))}
      </ol>
    );
  }
  return (
    <p key={block.key} className="sd-md-paragraph">
      {block.lines.map((line, lineIdx) => (
        <Fragment key={line.key}>
          {lineIdx > 0 ? <br /> : null}
          {renderInlineNodes(parseInlineTokens(line.value, true, line.key))}
        </Fragment>
      ))}
    </p>
  );
}

/** 安全渲染助手回复中的段落、列表、加粗、行内代码与围栏代码块。 */
export function AssistantMarkdown({ content }: AssistantMarkdownProps) {
  const blocks = useMemo(() => parseMarkdownBlocks(content), [content]);
  if (blocks.length === 0) {
    return null;
  }
  return (
    <div className="sd-assistant-msg-body sd-assistant-markdown">
      {blocks.map((block) => renderBlockNode(block))}
    </div>
  );
}
