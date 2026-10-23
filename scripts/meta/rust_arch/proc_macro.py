"""Recognize the root exports that Rust requires for procedural macros."""

from __future__ import annotations

import re

from tree_sitter import Node


def _text(src: bytes, node: Node | None) -> str:
    return src[node.start_byte:node.end_byte].decode("utf-8", "replace") if node else ""


def _compact(src: bytes, node: Node | None) -> str:
    return re.sub(r"\s+", "", _text(src, node))


def _attached(attr: Node) -> Node | None:
    item = attr.next_named_sibling
    while item is not None and item.type in {"attribute_item", "line_comment", "block_comment"}:
        item = item.next_named_sibling
    return item


def _token_types(src: bytes, root: Node) -> set[str]:
    types = {"proc_macro::TokenStream", "::proc_macro::TokenStream"}
    for item in root.named_children:
        if item.type != "use_declaration":
            continue
        arg = _text(src, item.child_by_field_name("argument"))
        match = re.fullmatch(r"\s*(?:::)?proc_macro\s*::\s*TokenStream(?:\s+as\s+(\w+))?\s*", arg)
        if match:
            types.add(match[1] or "TokenStream")
    return types


def _is_delegate(src: bytes, item: Node, arity: int, token_types: set[str]) -> bool:
    if item.type != "function_item" or item.has_error:
        return False
    children = item.named_children
    visibility = next((c for c in children if c.type == "visibility_modifier"), None)
    if _text(src, visibility) != "pub":
        return False
    if any(c.type in {"function_modifiers", "type_parameters", "where_clause"} for c in children):
        return False
    if _compact(src, item.child_by_field_name("return_type")) not in token_types:
        return False
    params = item.child_by_field_name("parameters")
    args = []
    for param in params.named_children if params else []:
        pattern = param.child_by_field_name("pattern")
        if param.type != "parameter" or pattern is None or pattern.type != "identifier":
            return False
        if _compact(src, param.child_by_field_name("type")) not in token_types:
            return False
        args.append(_text(src, pattern))
    if len(args) != arity or len(set(args)) != arity:
        return False
    body = item.child_by_field_name("body")
    statements = [c for c in body.named_children if c.type not in {"line_comment", "block_comment"}] if body else []
    if len(statements) != 1:
        return False
    call = statements[0]
    if call.type != "call_expression":
        return False
    function = call.child_by_field_name("function")
    callee = _compact(src, function)
    if not re.fullmatch(r"(?:::)?[A-Za-z_]\w*(?:::[A-Za-z_]\w*)*", callee):
        return False
    name = _text(src, item.child_by_field_name("name"))
    if callee in {name, f"self::{name}", f"crate::{name}", f"::crate::{name}"}:
        return False
    arguments = call.child_by_field_name("arguments")
    actual = arguments.named_children if arguments else []
    return all(c.type == "identifier" for c in actual) and [_text(src, c) for c in actual] == args


def delegate_lines(src: bytes, root: Node) -> frozenset[int]:
    """Return only attributed, public, one-call TokenStream export lines.

    Cargo's actual ``[lib].proc-macro = true`` flag is checked by the caller.
    Helpers, extra statements, argument changes, and recursive calls stay B5.
    """
    token_types = _token_types(src, root)
    lines = set()
    for attr in root.named_children:
        if attr.type != "attribute_item":
            continue
        inner = next((c for c in attr.named_children if c.type == "attribute"), None)
        name = _compact(src, inner)
        if name == "proc_macro" or re.fullmatch(r"proc_macro_derive\(.+\)", name):
            arity = 1
        elif name == "proc_macro_attribute":
            arity = 2
        else:
            continue
        item = _attached(attr)
        if item is not None and _is_delegate(src, item, arity, token_types):
            lines.add(src.count(b"\n", 0, item.start_byte) + 1)
    return frozenset(lines)
