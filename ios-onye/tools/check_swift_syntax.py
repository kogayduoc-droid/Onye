#!/usr/bin/env python3
"""Kiểm tra cú pháp bằng tree-sitter, không thay thế Swift compiler hoặc Xcode."""
from pathlib import Path
import sys
from check_swift_contracts import missing_required_arguments
try:
    from tree_sitter import Language, Parser
    import tree_sitter_swift
except ImportError:
    print("Cần cài: python3 -m pip install tree-sitter tree-sitter-swift", file=sys.stderr)
    raise SystemExit(2)

root = Path(__file__).resolve().parent.parent
parser = Parser(Language(tree_sitter_swift.language()))
files = sorted((root / "MochyPort").glob("*.swift")) + sorted((root / "Tests").glob("*.swift"))
failed = False

def errors(node):
    if node.type == "ERROR" or node.is_missing:
        yield node
    for child in node.children:
        yield from errors(child)

def shadowed_parameters(node, source):
    # Heuristic: biến cục bộ ngay trong thân hàm trùng tên tham số dễ che mất kiểu gốc.
    # Không thay thế phân tích kiểu/biên dịch và không xét binding trong guard/if.
    if node.type == "function_declaration":
        names = set()
        for parameter in (c for c in node.children if c.type == "parameter"):
            identifiers = [c for c in parameter.children if c.type == "simple_identifier"]
            if identifiers:
                names.add(source[identifiers[-1].start_byte:identifiers[-1].end_byte])
        body = node.child_by_field_name("body")
        if body:
            for statements in (c for c in body.children if c.type == "statements"):
                for declaration in (c for c in statements.children if c.type == "property_declaration"):
                    name = declaration.child_by_field_name("name")
                    if name and source[name.start_byte:name.end_byte] in names:
                        yield name
    for child in node.children:
        yield from shadowed_parameters(child, source)

for path in files:
    source = path.read_bytes()
    tree = parser.parse(source)
    problems = list(errors(tree.root_node))
    shadows = list(shadowed_parameters(tree.root_node, source))
    contracts = list(missing_required_arguments(tree.root_node, source))
    print(f"{path.relative_to(root)}: {'OK' if not problems and not shadows and not contracts else 'LỖI'}")
    for problem in problems:
        line, column = problem.start_point
        print(f"  dòng {line + 1}, cột {column + 1}: {problem.type}")
    for shadow in shadows:
        line, column = shadow.start_point
        name = source[shadow.start_byte:shadow.end_byte].decode("utf-8", errors="replace")
        print(f"  dòng {line + 1}, cột {column + 1}: biến '{name}' che tham số hàm")
    for call, name, missing in contracts:
        line, column = call.start_point
        print(f"  dòng {line + 1}, cột {column + 1}: gọi {name} thiếu nhãn: {', '.join(sorted(missing))}")
    failed |= bool(problems or shadows or contracts)
print("Chỉ kiểm tra cú pháp, che tham số và một số nhãn gọi hàm; không kiểm tra kiểu, liên kết iOS SDK hoặc hành vi ứng dụng.")
raise SystemExit(1 if failed else 0)
