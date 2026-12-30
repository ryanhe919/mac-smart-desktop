# 校验 Python、Swift 与 TypeScript 源码的函数、方法与计算属性体内零注释规范。

from __future__ import annotations

import ast
from dataclasses import dataclass
import io
import tokenize

import constants
from cstyle_lexer import Token


# 表示单条源码规范违规记录。
@dataclass(frozen=True)
class Violation:
    rule: str
    path: str
    line: int
    message: str


# 校验 Python 文件所有函数与方法体内（含末尾缩进段）是否存在违规注释。
def check_python_body_comments(rel_path: str, source: str) -> list[Violation]:
    try:
        tree = ast.parse(source)
    except SyntaxError as exc:
        return [Violation(constants.RULE_SYNTAX_ERROR, rel_path, exc.lineno or 1, f"Python 语法解析失败: {exc.msg}")]
    lines = source.splitlines()
    ranges = [
        (node.lineno, extend_python_func_end(lines, node.end_lineno, node.col_offset))
        for node in ast.walk(tree)
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)) and node.end_lineno is not None
    ]
    return [
        Violation(constants.RULE_BODY_COMMENT, rel_path, tok.start[0], "函数或方法体内禁止编写注释")
        for tok in tokenize.generate_tokens(io.StringIO(source).readline)
        if tok.type == tokenize.COMMENT and any(start <= tok.start[0] <= end for start, end in ranges)
    ]


# 将 Python 函数体的结束行号延伸至末尾更深缩进的注释行。
def extend_python_func_end(lines: list[str], end_line: int, def_col: int) -> int:
    effective_end = end_line
    for line_no in range(end_line + 1, len(lines) + 1):
        raw_line = lines[line_no - 1]
        stripped = raw_line.lstrip(" \t")
        if not stripped:
            continue
        indent = len(raw_line) - len(stripped)
        if stripped.startswith("#") and indent > def_col:
            effective_end = line_no
            continue
        break
    return effective_end


# 校验 Swift 文件所有函数、计算属性与访问器体内是否存在违规注释。
def check_swift_body_comments(rel_path: str, tokens: list[Token]) -> list[Violation]:
    violations: list[Violation] = []
    brace_stack: list[bool] = []
    pending_func, pending_var, paren_depth, prev_code = False, False, 0, None
    for idx, tok in enumerate(tokens):
        if tok.kind == constants.TOKEN_COMMENT:
            if brace_stack and brace_stack[-1]:
                violations.append(Violation(constants.RULE_BODY_COMMENT, rel_path, tok.line, "函数或方法体内禁止编写注释"))
            continue
        if tok.kind == constants.TOKEN_WORD:
            pending_func, pending_var = update_swift_pending(tok, prev_code, tokens, idx, paren_depth, pending_func, pending_var)
        elif tok.kind == constants.TOKEN_PUNCT:
            paren_depth, pending_func, pending_var = handle_swift_punct(
                tok.text, tokens, idx, paren_depth, pending_func, pending_var, brace_stack
            )
        prev_code = tok
    return violations


# 根据 Swift 关键字更新待匹配函数体与计算属性体状态。
def update_swift_pending(
    tok: Token,
    prev_code: Token | None,
    tokens: list[Token],
    idx: int,
    paren_depth: int,
    pending_func: bool,
    pending_var: bool,
) -> tuple[bool, bool]:
    is_member = prev_code is not None and prev_code.text == "."
    if tok.text in constants.SWIFT_FUNC_KEYWORDS and not is_member:
        return True, False
    next_tok = next((tokens[i].text for i in range(idx + 1, len(tokens)) if tokens[i].kind != constants.TOKEN_COMMENT), "")
    if tok.text in constants.SWIFT_ACCESSOR_KEYWORDS and next_tok in ("{", "("):
        return True, False
    if paren_depth == 0 and tok.text == constants.SWIFT_VAR_KEYWORD and not is_member:
        return False, True
    if paren_depth == 0 and tok.text in constants.SWIFT_RESET_KEYWORDS:
        return False, False
    return pending_func, pending_var


# 判断 Swift 属性左花括号内部是否声明显式访问器块。
def is_swift_accessor_block(tokens: list[Token], brace_idx: int) -> bool:
    idx = brace_idx + 1
    while idx < len(tokens):
        tok = tokens[idx]
        if tok.kind == constants.TOKEN_COMMENT:
            idx += 1
            continue
        if tok.kind == constants.TOKEN_PUNCT and tok.text == "@":
            idx += 2
            continue
        if tok.kind == constants.TOKEN_WORD and tok.text in constants.SWIFT_ACCESSOR_MODIFIERS:
            idx += 1
            continue
        return tok.kind == constants.TOKEN_WORD and tok.text in constants.SWIFT_ACCESSOR_KEYWORDS
    return False


# 处理 Swift 括号与花括号层级并更新函数及计算属性作用域栈。
def handle_swift_punct(
    text: str,
    tokens: list[Token],
    idx: int,
    paren_depth: int,
    pending_func: bool,
    pending_var: bool,
    brace_stack: list[bool],
) -> tuple[int, bool, bool]:
    if text == "(":
        return paren_depth + 1, pending_func, pending_var
    if text == ")":
        return max(0, paren_depth - 1), pending_func, pending_var
    if text == ";" and paren_depth == 0:
        return paren_depth, False, False
    if text == "{":
        inherited = bool(brace_stack and brace_stack[-1])
        if pending_func and paren_depth == 0:
            brace_stack.append(True)
            return paren_depth, False, False
        if pending_var and paren_depth == 0:
            opens_computed = not is_swift_accessor_block(tokens, idx)
            brace_stack.append(True if opens_computed else inherited)
            return paren_depth, False, False
        brace_stack.append(inherited)
        return paren_depth, pending_func, pending_var
    if text == "}":
        if brace_stack:
            brace_stack.pop()
        return paren_depth, False, False
    return paren_depth, pending_func, pending_var


# 校验 TypeScript 与 TSX 文件所有函数与方法体内是否存在违规注释。
def check_ts_body_comments(rel_path: str, tokens: list[Token]) -> list[Violation]:
    violations: list[Violation] = []
    brace_stack: list[bool] = []
    code_tokens: list[Token] = []
    pending_depth: int | None = None
    in_type_decl, paren_depth = False, 0
    for tok in tokens:
        if tok.kind == constants.TOKEN_COMMENT:
            if brace_stack and brace_stack[-1]:
                violations.append(Violation(constants.RULE_BODY_COMMENT, rel_path, tok.line, "函数或方法体内禁止编写注释"))
            continue
        if tok.kind == constants.TOKEN_WORD and not brace_stack and tok.text in constants.TS_STMT_START_KEYWORDS:
            in_type_decl = False
        if tok.kind == constants.TOKEN_WORD and tok.text == "function":
            pending_depth = paren_depth
        elif tok.kind == constants.TOKEN_WORD and not brace_stack and tok.text in constants.TS_TYPE_DECL_KEYWORDS:
            in_type_decl = True
        elif tok.kind == constants.TOKEN_PUNCT:
            paren_depth, pending_depth, in_type_decl = handle_ts_punct(
                tok.text, paren_depth, pending_depth, in_type_decl, brace_stack, code_tokens
            )
        code_tokens.append(tok)
    return violations


# 处理 TypeScript 标点并判断当前花括号是否开启函数体。
def handle_ts_punct(text: str, paren_depth: int, pending_depth: int | None, in_type_decl: bool, brace_stack: list[bool], code_tokens: list[Token]) -> tuple[int, int | None, bool]:
    if text == "(":
        return paren_depth + 1, pending_depth, in_type_decl
    if text == ")":
        return max(0, paren_depth - 1), pending_depth, in_type_decl
    if text == ";" and not brace_stack:
        return paren_depth, pending_depth, False
    if text == "{":
        is_ret_obj = bool(code_tokens and code_tokens[-1].text == ":" and pending_depth == paren_depth)
        opens = False if is_ret_obj else is_ts_function_brace(pending_depth, paren_depth, in_type_decl, code_tokens)
        brace_stack.append(bool(brace_stack and brace_stack[-1]) or opens)
        next_pending = None if (pending_depth == paren_depth and not is_ret_obj) else pending_depth
        return paren_depth, next_pending, in_type_decl
    if text == "}":
        if brace_stack:
            brace_stack.pop()
        return paren_depth, pending_depth, in_type_decl if brace_stack else False
    return paren_depth, pending_depth, in_type_decl


# 判断 TypeScript 左花括号是否对应函数、箭头函数或类方法体。
def is_ts_function_brace(pending_depth: int | None, paren_depth: int, in_type_decl: bool, code_tokens: list[Token]) -> bool:
    if in_type_decl:
        return False
    if pending_depth == paren_depth:
        return True
    if not code_tokens:
        return False
    return code_tokens[-1].text == "=>" or is_ts_method_signature(code_tokens)


# 判断前序代码标记序列是否以 TypeScript 方法签名结尾。
def is_ts_method_signature(code_tokens: list[Token]) -> bool:
    close_idx = find_method_close_paren(code_tokens)
    open_idx = None if close_idx is None else find_matching_open(code_tokens, close_idx, "(", ")")
    if open_idx is None or open_idx == 0:
        return False
    name_idx = open_idx - 1
    if code_tokens[name_idx].text == ">":
        generic_open = find_matching_open(code_tokens, name_idx, "<", ">")
        if generic_open is None or generic_open == 0:
            return False
        name_idx = generic_open - 1
    name_tok = code_tokens[name_idx]
    if name_tok.kind != constants.TOKEN_WORD or name_tok.text in constants.TS_CONTROL_KEYWORDS:
        return False
    return name_idx == 0 or code_tokens[name_idx - 1].text not in constants.TS_METHOD_INVALID_PREV


# 定位紧邻左花括号之前的参数列表右括号索引。
def find_method_close_paren(code_tokens: list[Token]) -> int | None:
    if code_tokens[-1].text == ")":
        return len(code_tokens) - 1
    depth = 0
    for idx in range(len(code_tokens) - 1, -1, -1):
        text = code_tokens[idx].text
        if text in (")", "]", ">", "}"):
            depth += 1
        elif text in ("(", "[", "<", "{"):
            if depth == 0:
                return None
            depth -= 1
        elif depth == 0 and text == ":":
            return idx - 1 if idx > 0 and code_tokens[idx - 1].text == ")" else None
        elif depth == 0 and text in (";", "=", "?", "=>"):
            return None
    return None


# 向前回溯定位与闭合符号匹配的起始符号索引。
def find_matching_open(code_tokens: list[Token], close_idx: int, open_ch: str, close_ch: str) -> int | None:
    depth = 0
    for idx in range(close_idx, -1, -1):
        text = code_tokens[idx].text
        if text == close_ch:
            depth += 1
        elif text == open_ch:
            depth -= 1
            if depth == 0:
                return idx
    return None
