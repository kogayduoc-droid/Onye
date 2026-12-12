import importlib.util
from pathlib import Path
import plistlib
import tempfile
import unittest
from zipfile import ZipFile

TOOLS = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('check_ipa', TOOLS / 'check_ipa.py')
ipa = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ipa)


class IPATests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.path = Path(temp.name) / 'fixture.ipa'
        self.info = dict(CFBundleExecutable='Onye', CFBundlePackageType='APPL',
                         CFBundleSupportedPlatforms=['iPhoneOS'], CFBundleIdentifier='org.example.onye')
        self.files = {'Onye': b'fixture', 'PrivacyInfo.xcprivacy':
                      (TOOLS.parent / 'MochyPort/PrivacyInfo.xcprivacy').read_bytes()}

    def check(self):
        with ZipFile(self.path, 'w') as archive:
            archive.writestr(ipa.APP + 'Info.plist', plistlib.dumps(self.info, fmt=plistlib.FMT_BINARY))
            for name, data in self.files.items():
                archive.writestr(ipa.APP + name, data)
        ipa.check(self.path)

    def test_device_layout(self):
        self.check()

    def test_simulator(self):
        self.info['CFBundleSupportedPlatforms'] = ['iPhoneSimulator']
        with self.assertRaisesRegex(ValueError, 'thiết bị'):
            self.check()

    def test_unresolved_identifier(self):
        self.info['CFBundleIdentifier'] = '$(PRODUCT_BUNDLE_IDENTIFIER)'
        with self.assertRaisesRegex(ValueError, 'Bundle ID'):
            self.check()

    def test_empty_executable(self):
        self.files['Onye'] = b''
        with self.assertRaisesRegex(ValueError, 'rỗng'):
            self.check()

    def test_missing_manifest(self):
        del self.files['PrivacyInfo.xcprivacy']
        with self.assertRaisesRegex(ValueError, 'Thiếu'):
            self.check()

    def test_changed_manifest(self):
        self.files['PrivacyInfo.xcprivacy'] = plistlib.dumps({})
        with self.assertRaisesRegex(ValueError, 'khác'):
            self.check()
