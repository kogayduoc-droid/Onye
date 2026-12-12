# Chặng 2 — Kiểm tra nền tảng và điều kiện hoàn tất

## Đã kiểm tra trong môi trường hiện tại

- `project.yml` khai báo dự án Onye, target app và XCTest, scheme `Onye`, Swift 5, iOS 16.0; công cụ kiểm tra tĩnh xác minh các liên kết cấu hình cơ bản. Đây không chứng minh XcodeGen chấp nhận cấu hình hay mã biên dịch.
- `Info.plist` có tên hiển thị Onye, cấu hình mở tệp audio, audio background, dọc và hai chiều ngang cho iPhone. Đây không phải kiểm thử xoay màn hình hoặc phát nền.
- Hai workflow chạy thủ công, có job macOS và cấu hình artifact; YAML và cú pháp Bash các bước `run` được kiểm tra tĩnh (biểu thức Actions thay bằng chữ vô hại, không chạy script). Không kiểm tra quyền runner, phiên bản Xcode, đường dẫn sản phẩm hay thực thi thật.
- Không thấy asset catalog/icon ứng dụng trong `ios-onye/`; icon và giao diện là phần còn phải hoàn thiện. Bundle ID `org.example.onye` là giá trị ví dụ, phải đổi phù hợp tài khoản khi ký/phát hành.
- Chưa xác minh quyền, accessibility, trải nghiệm iPhone/iPad, chính sách phân phối hoặc ký ứng dụng trên Xcode/thiết bị. Không tự khai quyền nhạy cảm khi chưa có chức năng tương ứng.

## Bằng chứng còn thiếu

1. Môi trường hiện tại là Linux, không có `xcodebuild`, `xcrun`, `xcodegen`, `swift` hay iOS SDK. Không thể tạo project hoặc build/XCTest iOS tại đây.
2. Cần mã trên GitHub và một lần chạy **Onye iOS build and tests** trên macOS để lấy log và `.xcresult`. Sửa mã rồi chạy lại nếu có lỗi; cấu hình workflow không đảm bảo build sẽ thành công.
3. Cần một lần chạy **Onye iOS unsigned device package** để kiểm tra IPA và checksum. IPA chưa ký không cài trực tiếp.
4. Rà icon, ID, quyền, xoay và accessibility theo giao diện cuối, trên simulator/thiết bị và công cụ Apple. Một số mục phụ thuộc thiết kế UI người dùng chưa hoàn thành.

Người dùng cho phép tự quyết: chọn chạy thử workflow thủ công sớm với UI tạm, sau đó kiểm tra lại khi UI cuối hoàn thành. Không có run hay artifact nào được tạo trong môi trường này. Hướng dẫn từng bước và tên artifact xem `GITHUB_BUILD.md`.

## Bổ sung sau bàn giao 12/12/2026

- `MochyPort/PrivacyInfo.xcprivacy`: UserDefaults riêng của app (CA92.1), thời gian trôi qua để tính lượt nghe và giới hạn tần suất cập nhật tải (35F9.1), mốc thời gian tệp trong vùng app (C617.1) và nguồn do người dùng chọn (3B52.1). Chưa phải kết luận tuân thủ: cần kiểm tra báo cáo Xcode và luồng dữ liệu ra dịch vụ nhạc, scrobble, podcast, WebDAV trước phát hành.
- `NSLocalNetworkUsageDescription` giải thích kết nối tới máy chủ người dùng chọn; không mở ngoại lệ ATS. Kiểm tra cho phép/từ chối trên iPhone. iPad khai báo cả bốn hướng; cần thử đa nhiệm và giao diện thật.
- Preflight kiểm tra các khai báo mới. Sáu ca IPA dùng ZIP giả với plist nhị phân, không phải bản build. Kiểm tra thiết bị còn phải chạy trên macOS.
