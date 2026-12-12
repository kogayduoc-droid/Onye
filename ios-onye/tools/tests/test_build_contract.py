from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[3]
SCRIPT = ROOT / 'ios-onye/tools/check_build_contract.rb'


@unittest.skipUnless(shutil.which('ruby'), 'Ruby cần cho kiểm tra cấu trúc YAML')
class BuildContractTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        for relative in ('ios-onye/MochyPort', 'ios-onye/Tests', '.github/workflows'):
            (self.root / relative).mkdir(parents=True)
        for relative in ('ios-onye/project.yml', '.github/workflows/ios-onye.yml', '.github/workflows/ios-onye-device.yml'):
            shutil.copyfile(ROOT / relative, self.root / relative)
        (self.root / 'ios-onye/MochyPort/App.swift').write_text('// fixture')
        (self.root / 'ios-onye/Tests/AppTests.swift').write_text('// fixture')

    def run_check(self):
        return subprocess.run(['ruby', str(SCRIPT), str(self.root)], text=True, capture_output=True)

    def replace(self, path, old, new):
        file = self.root / path
        text = file.read_text()
        self.assertIn(old, text)
        file.write_text(text.replace(old, new, 1))

    def test_valid_project_contract(self):
        result = self.run_check()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('chưa chạy XcodeGen', result.stdout)

    def test_missing_test_target_detected(self):
        self.replace('ios-onye/project.yml', '- target: Onye', '- target: Wrong')
        result = self.run_check()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('XCTest', result.stderr)

    def test_automatic_workflow_is_rejected(self):
        self.replace('.github/workflows/ios-onye.yml', '  workflow_dispatch:', '  push:\n  workflow_dispatch:')
        result = self.run_check()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('chạy thủ công', result.stderr)

    def test_invalid_yaml_is_reported(self):
        (self.root / 'ios-onye/project.yml').write_text('name: [unterminated')
        result = self.run_check()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('LỖI:', result.stderr)

    def test_workflow_bash_syntax_error_detected(self):
        self.replace('.github/workflows/ios-onye.yml', 'run: brew install xcodegen', 'run: "if then"')
        result = self.run_check()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('cú pháp Bash', result.stderr)

    def test_bad_source_type_does_not_crash(self):
        self.replace('ios-onye/project.yml', 'sources:\n      - MochyPort', 'sources: 123')
        result = self.run_check()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('source MochyPort', result.stderr)
        self.assertNotIn('NoMethodError', result.stderr)


if __name__ == '__main__':
    unittest.main()
