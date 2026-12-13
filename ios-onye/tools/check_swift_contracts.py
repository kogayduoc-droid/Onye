"""Một số kiểm tra nhãn gọi hàm quan trọng; không thay thế Swift typechecker."""

# Chỉ kiểm tra các tên duy nhất đã được rà, không khái quát cho mọi overload.
REQUIRED_LABELS = {
    "importM3U": {"expected"},
    "saveQueueAsPlaylist": {"expected"},
    "saveCollectionAsPlaylist": {"expected"},
}


def _text(node, source):
    return source[node.start_byte:node.end_byte].decode("utf-8", errors="replace")


def _callee_name(node, source):
    if node.type == "simple_identifier":
        return _text(node, source)
    if node.type == "navigation_expression":
        suffix = next((c for c in reversed(node.named_children) if c.type == "navigation_suffix"), None)
        if suffix:
            identifier = next((c for c in suffix.named_children if c.type == "simple_identifier"), None)
            if identifier:
                return _text(identifier, source)
    return None


def missing_required_arguments(root, source):
    """Yield (node, function, missing labels) for known direct/member calls only."""
    stack = [root]
    while stack:
        node = stack.pop()
        stack.extend(reversed(node.named_children))
        if node.type != "call_expression" or not node.named_children:
            continue
        name = _callee_name(node.named_children[0], source)
        if name not in REQUIRED_LABELS:
            continue
        labels = set()
        for suffix in (c for c in node.named_children if c.type == "call_suffix"):
            for args in (c for c in suffix.named_children if c.type == "value_arguments"):
                for arg in (c for c in args.named_children if c.type == "value_argument"):
                    label = arg.child_by_field_name("name")
                    if label:
                        labels.add(_text(label, source))
        missing = REQUIRED_LABELS[name] - labels
        if missing:
            yield node, name, missing
