# 提供 Swift 与 TypeScript 源码的轻量词法扫描与非代码区掩码工具。

from __future__ import annotations

from dataclasses import dataclass

import constants


# 表示词法扫描生成的单个源码标记。
@dataclass(frozen=True)
class Token:
    kind: str
    text: str
    line: int
    start: int
    end: int


# 维护 C 风格语言词法扫描过程中的位置与模板插值状态。
class CStyleLexer:
    # 初始化词法扫描器状态。
    def __init__(self, source: str, is_swift: bool) -> None:
        self.source = source
        self.length = len(source)
        self.is_swift = is_swift
        self.pos = 0
        self.line = 1
        self.tokens: list[Token] = []
        self.template_stack: list[int] = []

    # 执行完整词法扫描并返回标记列表。
    def tokenize(self) -> list[Token]:
        while self.pos < self.length:
            ch = self.source[self.pos]
            if ch in " \t\r\n":
                self._advance(1)
            elif self._try_read_comment() or self._try_read_literal() or self._try_read_word():
                continue
            else:
                self._read_punct()
        return self.tokens

    # 前进指定字符数并累计源码行号。
    def _advance(self, count: int) -> str:
        end = min(self.pos + count, self.length)
        chunk = self.source[self.pos:end]
        self.line += chunk.count("\n")
        self.pos = end
        return chunk

    # 按起止位置向结果流追加单个标记。
    def _emit(self, kind: str, start: int, start_line: int) -> None:
        self.tokens.append(Token(kind, self.source[start:self.pos], start_line, start, self.pos))

    # 尝试读取单行注释或支持嵌套的块级注释。
    def _try_read_comment(self) -> bool:
        start, start_line = self.pos, self.line
        if self.source.startswith("//", self.pos):
            while self.pos < self.length and self.source[self.pos] != "\n":
                self._advance(1)
            self._emit(constants.TOKEN_COMMENT, start, start_line)
            return True
        if not self.source.startswith("/*", self.pos):
            return False
        self._advance(2)
        depth = 1
        while self.pos < self.length and depth > 0:
            if self.is_swift and self.source.startswith("/*", self.pos):
                depth += 1
                self._advance(2)
            elif self.source.startswith("*/", self.pos):
                depth -= 1
                self._advance(2)
            else:
                self._advance(1)
        self._emit(constants.TOKEN_COMMENT, start, start_line)
        return True

    # 尝试读取字符串、模板字面量或 TypeScript 正则字面量。
    def _try_read_literal(self) -> bool:
        ch = self.source[self.pos]
        if self.is_swift and (self.source.startswith('"""', self.pos) or self._starts_swift_raw_string()):
            self._read_swift_raw_or_multiline()
            return True
        if ch == '"' or (not self.is_swift and ch == "'" and not (self.pos > 0 and self.source[self.pos - 1].isalnum())):
            self._read_quoted(ch)
            return True
        if not self.is_swift and ch == "`":
            self._read_template_chunk()
            return True
        if not self.is_swift and ch == "/" and self._can_start_regex():
            self._read_regex()
            return True
        return False

    # 判断当前位置是否为 Swift 原始字符串前缀。
    def _starts_swift_raw_string(self) -> bool:
        idx = self.pos
        while idx < self.length and self.source[idx] == "#":
            idx += 1
        return idx > self.pos and idx < self.length and self.source[idx] == '"'

    # 读取 Swift 原始字符串或三引号多行字符串字面量。
    def _read_swift_raw_or_multiline(self) -> None:
        start, start_line = self.pos, self.line
        hashes = 0
        while self.pos < self.length and self.source[self.pos] == "#":
            hashes += 1
            self._advance(1)
        is_triple = self.source.startswith('"""', self.pos)
        quote = '"""' if is_triple else '"'
        delimiter = quote + ("#" * hashes)
        self._advance(len(quote))
        while self.pos < self.length and not self.source.startswith(delimiter, self.pos):
            if hashes == 0 and self.source[self.pos] == "\\" and self.pos + 1 < self.length:
                self._advance(2)
            else:
                self._advance(1)
        self._advance(len(delimiter))
        self._emit(constants.TOKEN_STRING, start, start_line)

    # 读取单行引号字符串并在未转义换行处止步。
    def _read_quoted(self, quote: str) -> None:
        start, start_line = self.pos, self.line
        self._advance(1)
        while self.pos < self.length:
            ch = self.source[self.pos]
            if ch == "\\" and self.pos + 1 < self.length:
                self._advance(2)
            elif ch == "\n":
                break
            else:
                self._advance(1)
                if ch == quote:
                    break
        self._emit(constants.TOKEN_STRING, start, start_line)

    # 读取 TypeScript 模板字面量片段并支持插值嵌套。
    def _read_template_chunk(self) -> None:
        start, start_line = self.pos, self.line
        self._advance(1)
        while self.pos < self.length:
            ch = self.source[self.pos]
            if ch == "\\" and self.pos + 1 < self.length:
                self._advance(2)
            elif self.source.startswith("${", self.pos):
                self._advance(2)
                self.template_stack.append(1)
                break
            else:
                self._advance(1)
                if ch == "`":
                    break
        self._emit(constants.TOKEN_STRING, start, start_line)

    # 根据前序非注释标记与同行闭合斜杠判断当前位置是否开启正则字面量。
    def _can_start_regex(self) -> bool:
        prev = next((tok for tok in reversed(self.tokens) if tok.kind != constants.TOKEN_COMMENT), None)
        if prev is not None:
            if prev.kind == constants.TOKEN_PUNCT and prev.text not in constants.TS_REGEX_PREV_PUNCT:
                return False
            if prev.kind == constants.TOKEN_WORD and prev.text not in constants.TS_REGEX_PREV_KEYWORDS:
                return False
            if prev.kind == constants.TOKEN_STRING:
                return False
        return self._has_closing_regex_slash()

    # 向后探测当前行内是否存在未被转义且位于字符类之外的正则闭合斜杠。
    def _has_closing_regex_slash(self) -> bool:
        idx = self.pos + 1
        in_class = False
        while idx < self.length and self.source[idx] != "\n":
            ch = self.source[idx]
            if ch == "\\" and idx + 1 < self.length:
                idx += 2
                continue
            if ch == "[":
                in_class = True
            elif ch == "]":
                in_class = False
            elif ch == "/" and not in_class:
                return True
            idx += 1
        return False

    # 读取 TypeScript 正则字面量及其后缀标志。
    def _read_regex(self) -> None:
        start, start_line = self.pos, self.line
        self._advance(1)
        in_class = False
        while self.pos < self.length and self.source[self.pos] != "\n":
            ch = self.source[self.pos]
            if ch == "\\" and self.pos + 1 < self.length:
                self._advance(2)
                continue
            self._advance(1)
            if ch == "[":
                in_class = True
            elif ch == "]":
                in_class = False
            elif ch == "/" and not in_class:
                break
        while self.pos < self.length and self.source[self.pos].isalpha():
            self._advance(1)
        self._emit(constants.TOKEN_STRING, start, start_line)

    # 尝试读取标识符或数字标记。
    def _try_read_word(self) -> bool:
        ch = self.source[self.pos]
        if not (ch.isalnum() or ch in "_$"):
            return False
        start, start_line = self.pos, self.line
        while self.pos < self.length and (self.source[self.pos].isalnum() or self.source[self.pos] in "_$"):
            self._advance(1)
        self._emit(constants.TOKEN_WORD, start, start_line)
        return True

    # 读取标点符号并维护模板插值花括号配对。
    def _read_punct(self) -> None:
        start, start_line = self.pos, self.line
        if not self.is_swift and self.source.startswith("=>", self.pos):
            self._advance(2)
            self._emit(constants.TOKEN_PUNCT, start, start_line)
            return
        ch = self._advance(1)
        if not self.is_swift and self.template_stack and self._close_template_expr(ch):
            return
        self._emit(constants.TOKEN_PUNCT, start, start_line)

    # 维护模板插值花括号计数并在闭合时续读后续模板文本。
    def _close_template_expr(self, ch: str) -> bool:
        if ch == "{":
            self.template_stack[-1] += 1
            return False
        if ch != "}":
            return False
        self.template_stack[-1] -= 1
        if self.template_stack[-1] == 0:
            self.template_stack.pop()
            self.pos -= 1
            self._read_template_chunk()
            return True
        return False


# 将源码中的注释与字符串字符替换为空格以保留精确行号。
def mask_non_code(source: str, tokens: list[Token]) -> str:
    chars = list(source)
    for tok in tokens:
        if tok.kind not in (constants.TOKEN_COMMENT, constants.TOKEN_STRING):
            continue
        for idx in range(tok.start, tok.end):
            if chars[idx] != "\n":
                chars[idx] = " "
    return "".join(chars)
