#!/usr/bin/env python3
"""Kiểm tra đầu vào dự án; không thay thế Xcode build hoặc XCTest."""
from pathlib import Path
import plistlib
import sys


def check(root: Path) -> list[str]:
    errors = []
    for relative in ('project.yml', 'Info.plist', 'MochyPort/MochyPortApp.swift'):
        if not (root / relative).is_file():
            errors.append(f'Thiếu: {relative}')
    if not any((root / 'Tests').glob('*Tests.swift')):
        errors.append('Không có tệp XCTest trong Tests/')
    try:
        manifest = plistlib.loads((root / 'MochyPort/PrivacyInfo.xcprivacy').read_bytes())
        entries = manifest.get('NSPrivacyAccessedAPITypes') if isinstance(manifest, dict) else None
        if not isinstance(entries, list):
            errors.append('PrivacyInfo.xcprivacy thiếu danh sách API')
        else:
            required_reasons = {'FileTimestamp': {'C617.1', '3B52.1'},
                                'UserDefaults': {'CA92.1'}, 'SystemBootTime': {'35F9.1'}}
            for category, reasons in required_reasons.items():
                matches = [entry.get('NSPrivacyAccessedAPITypeReasons') for entry in entries
                           if isinstance(entry, dict) and entry.get('NSPrivacyAccessedAPIType') ==
                           'NSPrivacyAccessedAPICategory' + category]
                if len(matches) != 1 or not isinstance(matches[0], list) or not all(r in matches[0] for r in reasons):
                    errors.append(f'PrivacyInfo.xcprivacy: kiểm tra lý do {category}')
    except (OSError, ValueError, plistlib.InvalidFileException) as exc:
        errors.append(f'Không đọc được PrivacyInfo.xcprivacy: {exc}')
    try:
        with (root / 'Info.plist').open('rb') as file:
            info = plistlib.load(file)
        if not isinstance(info, dict):
            errors.append('Info.plist phải có dictionary gốc')
            return errors
        if info.get('CFBundleDisplayName') != 'Onye':
            errors.append('CFBundleDisplayName phải là Onye')
        modes = info.get('UIBackgroundModes')
        if not isinstance(modes, list) or 'audio' not in modes:
            errors.append('Thiếu cấu hình phát audio nền')
        document_types = info.get('CFBundleDocumentTypes')
        if not isinstance(document_types, list) or not any(
            isinstance(entry, dict) and isinstance(entry.get('LSItemContentTypes'), list)
            and 'public.audio' in entry['LSItemContentTypes'] for entry in document_types
        ):
            errors.append('Thiếu cấu hình mở tệp âm thanh từ ứng dụng khác')
        if info.get('LSSupportsOpeningDocumentsInPlace') is not False:
            errors.append('Cấu hình mở tệp phải khai báo rõ sao chép, không mở tại chỗ')
        for key in ('CFBundleExecutable', 'CFBundleIdentifier', 'CFBundleVersion', 'CFBundleShortVersionString'):
            if not isinstance(info.get(key), str) or not info[key].strip():
                errors.append(f'Thiếu hoặc sai kiểu {key} trong Info.plist')
        orientations = info.get('UISupportedInterfaceOrientations')
        required = {'UIInterfaceOrientationPortrait', 'UIInterfaceOrientationLandscapeLeft', 'UIInterfaceOrientationLandscapeRight'}
        if not isinstance(orientations, list) or not required.issubset(set(x for x in orientations if isinstance(x, str))):
            errors.append('Thiếu hỗ trợ xoay ngang hoặc dọc trên iPhone')
        ipad = info.get('UISupportedInterfaceOrientations~ipad')
        if not isinstance(ipad, list) or not all(x in ipad for x in required | {'UIInterfaceOrientationPortraitUpsideDown'}):
            errors.append('Thiếu hướng màn hình iPad')
        local = info.get('NSLocalNetworkUsageDescription')
        if not isinstance(local, str) or not local.strip():
            errors.append('Thiếu mô tả sử dụng mạng nội bộ')
    except (OSError, ValueError, TypeError, plistlib.InvalidFileException) as exc:
        errors.append(f'Không đọc được Info.plist: {exc}')
    return errors


def main() -> int:
    root = Path(__file__).resolve().parents[1]
    errors = check(root)
    if errors:
        for message in errors:
            print('LỖI:', message, file=sys.stderr)
        return 1
    print('Đầu vào cơ bản OK. Cần Xcode để biên dịch và XCTest để kiểm thử.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
