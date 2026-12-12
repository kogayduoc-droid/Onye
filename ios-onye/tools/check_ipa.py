"""Check the output of Onye's device build without extracting or signing it."""
from pathlib import Path
import plistlib
import sys
from zipfile import BadZipFile, ZipFile

APP = 'Payload/Onye.app/'


def check(path: Path) -> None:
    with ZipFile(path) as archive:
        for name in ('Info.plist', 'Onye', 'PrivacyInfo.xcprivacy'):
            if archive.namelist().count(APP + name) != 1:
                raise ValueError(f'Thiếu hoặc trùng {name}')
            if not archive.getinfo(APP + name).file_size:
                raise ValueError(f'Tệp rỗng: {name}')
        info = plistlib.loads(archive.read(APP + 'Info.plist'))
        if not isinstance(info, dict) or info.get('CFBundleExecutable') != 'Onye' or info.get('CFBundlePackageType') != 'APPL':
            raise ValueError('Không đúng gói ứng dụng Onye')
        if info.get('CFBundleSupportedPlatforms') != ['iPhoneOS']:
            raise ValueError('Không phải bản dành cho thiết bị iOS')
        identifier = info.get('CFBundleIdentifier')
        if not isinstance(identifier, str) or not identifier.strip() or '$' in identifier:
            raise ValueError('Bundle ID chưa được thiết lập')
        source = Path(__file__).resolve().parents[1] / 'MochyPort/PrivacyInfo.xcprivacy'
        if plistlib.loads(archive.read(APP + source.name)) != plistlib.loads(source.read_bytes()):
            raise ValueError('Khai báo API trong IPA khác mã nguồn')


if __name__ == '__main__':
    try:
        check(Path(sys.argv[1]))
    except (BadZipFile, OSError, ValueError, plistlib.InvalidFileException) as exc:
        sys.exit(f'IPA không hợp lệ: {exc}')
    print('Cấu trúc IPA cơ bản OK; chưa xác minh chữ ký hoặc khả năng cài đặt.')
