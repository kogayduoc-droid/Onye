import importlib.util
from pathlib import Path
import unittest

try:
    from tree_sitter import Language, Parser
    import tree_sitter_swift
except ImportError:
    Parser = None

spec = importlib.util.spec_from_file_location("contracts", Path(__file__).resolve().parents[1] / "check_swift_contracts.py")
contracts = importlib.util.module_from_spec(spec)
spec.loader.exec_module(contracts)


@unittest.skipIf(Parser is None, "tree-sitter và tree-sitter-swift chưa cài")
class SwiftContractTests(unittest.TestCase):
    def problems(self, code):
        source = code.encode()
        parser = Parser(Language(tree_sitter_swift.language()))
        return [(name, missing) for _, name, missing in contracts.missing_required_arguments(parser.parse(source).root_node, source)]

    def test_missing_label_is_detected_on_direct_and_member_calls(self):
        self.assertEqual(self.problems('library.importM3U(name: x, parsed: p, keepMissing: false)'), [("importM3U", {"expected"})])
        self.assertEqual(self.problems('saveQueueAsPlaylist(name: "x")'), [("saveQueueAsPlaylist", {"expected"})])
        self.assertEqual(self.problems('library.saveCollectionAsPlaylist(name: x, items: y)'), [("saveCollectionAsPlaylist", {"expected"})])

    def test_valid_calls_and_nested_labels(self):
        self.assertEqual(self.problems('library.importM3U(name: f(expected: 1), parsed: x, keepMissing: false, expected: plan)'), [])
        self.assertEqual(self.problems('library.importM3U(name: f(expected: 1), parsed: x, keepMissing: false)'), [("importM3U", {"expected"})])

    def test_declarations_comments_and_unrelated_calls_are_ignored(self):
        text = '''// library.importM3U(name: x)
func importM3U(name: String, expected: Int) {}
otherFunction(name: "importM3U", expected: 1)
'''
        self.assertEqual(self.problems(text), [])

    def test_missing_and_valid_calls_in_same_file(self):
        text = '''library.saveQueueAsPlaylist(name: "a", expected: plan)
library.saveQueueAsPlaylist(name: "b")'''
        self.assertEqual(self.problems(text), [("saveQueueAsPlaylist", {"expected"})])
