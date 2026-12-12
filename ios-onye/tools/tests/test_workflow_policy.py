from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[3]


class WorkflowPolicyTests(unittest.TestCase):
    def test_build_workflows_are_manually_triggered(self):
        for name in ('ios-onye.yml', 'ios-onye-device.yml'):
            with self.subTest(workflow=name):
                content = (ROOT / '.github/workflows' / name).read_text(encoding='utf-8')
                match = re.search(r'^on:\s*\n(?P<events>(?:[ \t]+.*\n|\s*\n)+)', content, re.M)
                self.assertIsNotNone(match)
                self.assertRegex(match.group('events'), r'(?m)^  workflow_dispatch:\s*$')
                self.assertNotRegex(match.group('events'), r'(?m)^  (push|pull_request|schedule|workflow_run):')


if __name__ == '__main__':
    unittest.main()
