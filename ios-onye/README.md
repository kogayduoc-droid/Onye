# Onye iOS

Bản port iOS native đang phát triển từ [Mochy Music gốc](https://github.com/realidkroo/Mochy-Music), dùng SwiftUI và AVFoundation, hỗ trợ iOS 16 trở lên. Đây không phải ứng dụng chính thức hay bản port hoàn chỉnh. Giấy phép: [GPL-3.0](LICENSE).

## Hiện có

- Thư viện nhạc cục bộ, tìm kiếm, playlist, hàng đợi và phát nhạc.
- Lời bài hát, sao lưu/khôi phục và kết nối Subsonic/Navidrome thử nghiệm.
- Giao diện hiện tại là bản kỹ thuật tạm; một số chức năng, nguồn nhạc và hiệu ứng Android chưa được port.

Build Simulator và bước XCTest đã thành công trên GitHub Actions; **chưa thay thế kiểm thử trên iPhone**. Đặc biệt cần thử phát nền, Files/iCloud, Bluetooth/AirPlay và máy chủ thật. Sao lưu dữ liệu trước khi thử các thao tác xóa hoặc khôi phục.

## Build và kiểm thử

Trên macOS, cài Xcode và XcodeGen (`brew install xcodegen`), sau đó:

```sh
cd ios-onye
xcodegen generate
open Onye.xcodeproj
```

Chọn scheme **Onye** và Simulator để build/test. Để chạy trên thiết bị, đổi bundle identifier `org.example.onye` và cấu hình Signing & Capabilities với Team phù hợp.

Trên GitHub, vào **Actions** và chạy thủ công:

- **Onye iOS build and tests**: build Simulator và chạy XCTest; log nằm trong artifact `onye-ios-simulator-diagnostics`.
- **Onye iOS unsigned device package**: build `iphoneos`, kiểm tra cấu trúc IPA và lưu `Onye-unsigned-device-package` cùng checksum. Artifact được giữ 7 ngày.

Chọn đúng nhánh khi chạy; workflow phải có trên nhánh mặc định để kích hoạt thủ công. **IPA unsigned chưa thể cài trực tiếp**: cần ký bằng chứng chỉ, provisioning profile và bundle identifier phù hợp. Build thành công không bảo đảm ứng dụng hoạt động trên thiết bị thật.

## Lưu ý và tài liệu

- Dữ liệu playlist và nhiều thông tin bài hát dựa trên tên tệp; thay tệp bằng nội dung khác cùng tên có thể liên kết lại dữ liệu cũ. Việc đối chiếu tệp không phải giao dịch nguyên tử.
- Sao lưu JSON không mã hóa và không chứa tệp nhạc hoặc thông tin đăng nhập. Tính năng mạng chỉ nên dùng với máy chủ tin cậy; lời bài hát tra trực tuyến có thể gửi tên bài/nghệ sĩ đến dịch vụ được chọn.
- [Phạm vi](SPEC.md) · [Việc còn lại](TODO.md) · [Trạng thái](STATUS.md) · [Đối chiếu Android](PORT_MATRIX.md) · [Checklist](../CHECKLIST.md)
