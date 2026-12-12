import importlib.util
from pathlib import Path
import plistlib
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('onye_preflight', Path(__file__).resolve().parents[1] / 'preflight.py')
preflight = importlib.util.module_from_spec(spec)
spec.loader.exec_module(preflight)


class PreflightTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        (self.root / 'MochyPort').mkdir()
        (self.root / 'Tests').mkdir()
        (self.root / 'project.yml').write_text('name: Onye\n')
        (self.root / 'MochyPort/MochyPortApp.swift').write_text('// fixture\n')
        (self.root / 'Tests/ExampleTests.swift').write_text('// fixture\n')
        self.info = {
            'CFBundleDisplayName': 'Onye', 'CFBundleExecutable': 'Onye',
            'CFBundleIdentifier': 'org.example.onye', 'CFBundleVersion': '1',
            'CFBundleShortVersionString': '0.1', 'UIBackgroundModes': ['audio'],
            'LSSupportsOpeningDocumentsInPlace': False,
            'CFBundleDocumentTypes': [{'LSItemContentTypes': ['public.audio']}],
            'UISupportedInterfaceOrientations': ['UIInterfaceOrientationPortrait',
                'UIInterfaceOrientationLandscapeLeft', 'UIInterfaceOrientationLandscapeRight'],
        }
        self.info['UISupportedInterfaceOrientations~ipad'] = self.info['UISupportedInterfaceOrientations'] + [
            'UIInterfaceOrientationPortraitUpsideDown']
        self.info['NSLocalNetworkUsageDescription'] = 'Máy chủ nhạc nội bộ'
        self.manifest = self.root / 'MochyPort/PrivacyInfo.xcprivacy'
        source = Path(__file__).resolve().parents[2] / 'MochyPort/PrivacyInfo.xcprivacy'
        self.manifest.write_bytes(source.read_bytes())
        self.save(self.info)

    def test_missing_api_reasons(self):
        self.manifest.write_bytes(plistlib.dumps({'NSPrivacyAccessedAPITypes': []}))
        errors = preflight.check(self.root)
        for category in ('FileTimestamp', 'UserDefaults', 'SystemBootTime'):
            self.assertTrue(any(category in e for e in errors))

    def test_missing_privacy_manifest(self):
        self.manifest.unlink()
        self.assertTrue(any('PrivacyInfo' in e for e in preflight.check(self.root)))

    def test_missing_ipad_rotation_and_network_description(self):
        self.info['UISupportedInterfaceOrientations~ipad'] = self.info['UISupportedInterfaceOrientations']
        self.info['NSLocalNetworkUsageDescription'] = '  '
        self.save(self.info)
        errors = preflight.check(self.root)
        self.assertTrue(any('iPad' in e for e in errors))
        self.assertTrue(any('mạng nội bộ' in e for e in errors))

    def save(self, info):
        (self.root / 'Info.plist').write_bytes(plistlib.dumps(info))

    def test_valid(self):
        self.assertEqual(preflight.check(self.root), [])

    def test_missing_files_and_tests_are_reported(self):
        (self.root / 'project.yml').unlink()
        (self.root / 'Tests/ExampleTests.swift').unlink()
        errors = preflight.check(self.root)
        self.assertTrue(any('project.yml' in e for e in errors))
        self.assertTrue(any('XCTest' in e for e in errors))

    def test_malformed_plist_is_reported_not_crash(self):
        (self.root / 'Info.plist').write_text('not plist')
        self.assertTrue(any('Info.plist' in e for e in preflight.check(self.root)))

    def test_wrong_root_type(self):
        self.save(['not a dictionary'])
        self.assertTrue(any('dictionary gốc' in e for e in preflight.check(self.root)))

    def test_wrong_types_and_missing_landscape_do_not_crash(self):
        self.info['CFBundleExecutable'] = 42
        self.info['UIBackgroundModes'] = 'audio'
        self.info['CFBundleDocumentTypes'] = [{'LSItemContentTypes': 'public.audio'}]
        self.info['UISupportedInterfaceOrientations'] = ['UIInterfaceOrientationPortrait', 7]
        self.save(self.info)
        errors = preflight.check(self.root)
        self.assertTrue(any('CFBundleExecutable' in e for e in errors))
        self.assertTrue(any('audio nền' in e for e in errors))
        self.assertTrue(any('âm thanh' in e for e in errors))
        self.assertTrue(any('xoay ngang' in e for e in errors))

    def test_requires_copy_not_in_place(self):
        self.info['LSSupportsOpeningDocumentsInPlace'] = True
        self.save(self.info)
        self.assertTrue(any('không mở tại chỗ' in e for e in preflight.check(self.root)))


if __name__ == '__main__':
    unittest.main()
