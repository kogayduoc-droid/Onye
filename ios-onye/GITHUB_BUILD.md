# Build Onye trên GitHub Actions

Onye đang phát triển và chưa được build hoặc chạy trên iOS. Các workflow sau là cấu hình chuẩn bị, không phải kết quả build đã thành công.

Kết quả rà soát và các điều kiện còn thiếu của Chặng 2: `CHANG_2_AUDIT.md`.

## Đưa mã lên repository

**Bản tích hợp Onye:** mã đã nằm trong cây làm việc, không áp patch hay giải nén thêm. `workflow_dispatch` cần tệp workflow trên nhánh mặc định (`main`) mới kích hoạt được. Chỉ đẩy nhánh riêng hoặc mở PR chưa đủ. Sau khi chủ repo duyệt và tích hợp workflow, kiểm tra Actions được bật rồi chọn đúng nhánh chứa mã cần thử. Nếu không muốn công bố mã, dùng Xcode cục bộ.

Workflow thiết bị chạy `unzip -t` rồi `python3 tools/check_ipa.py <đường-dẫn-ipa>` (từ `ios-onye`) trước khi xuất checksum. Công cụ kiểm tra bố cục, plist, nền tảng, tên executable, bundle ID và manifest so với mã nguồn; không xác thực Mach-O, ký hay khả năng cài đặt.

Cần giữ `CHECKLIST.md` ở gốc, cả thư mục `ios-onye/` và hai tệp workflow trong `.github/workflows/` ở gốc repository. Nền gốc là Mochy Music commit `c534cb8566d544e48a311062b4d08c0df84c5171`; patch toàn bộ thay đổi là `onye-ios-port.patch`, có thể áp dụng lên đúng commit đó bằng `git apply --check onye-ios-port.patch` rồi `git apply onye-ios-port.patch` trước khi commit. Kiểm tra vị trí patch cho phù hợp. Không áp dụng patch lên cây đã có cùng thay đổi.

## Kiểm tra simulator trước

Hai workflow chỉ chạy thủ công, không tự build khi push hay tạo pull request. Theo quyết định mới, có thể thử sớm với UI tạm để phát hiện lỗi, rồi chạy lại khi UI cuối hoàn tất. Vào Actions chọn **Onye iOS build and tests → Run workflow** và chọn nhánh. Nó kiểm tra đầu vào, cấu trúc YAML và các kiểm thử công cụ, sau đó tạo project bằng XcodeGen, build và chạy XCTest trên simulator. Nếu thất bại, tải artifact `onye-ios-simulator-diagnostics` để xem `Onye-xcodebuild.log` và `.xcresult` nếu được tạo. Không phải IPA cho iPhone. Sửa lỗi build/test trước khi coi các chức năng là hoạt động.

## Build gói thiết bị chưa ký

Sau khi đưa workflow lên nhánh mặc định và bật Actions, chọn **Onye iOS unsigned device package → Run workflow**, chọn nhánh, rồi chạy. Workflow build `iphoneos` Release với `CODE_SIGNING_ALLOWED=NO`, đặt `.app` vào `Payload/Onye.app`, tạo `Onye-unsigned.ipa` và checksum SHA-256 trong artifact `Onye-unsigned-device-package`. Log nằm trong `Onye-device-build-log`; artifact được giữ 7 ngày.

**IPA này chưa ký: không thể cài trực tiếp như một ứng dụng iPhone đã ký.** Cần ký lại bằng công cụ cài đặt/sideload phù hợp và tài khoản/chứng chỉ Apple, provisioning profile và bundle identifier tương ứng; tính khả dụng phụ thuộc công cụ, tài khoản và thiết bị. Workflow không nhận hay lưu chứng chỉ, mật khẩu, Apple ID hoặc secrets, không tạo bản TestFlight/App Store. Build thành công cũng không chứng minh app hoạt động trên iPhone.

Để xuất IPA đã ký qua Xcode trên Mac: cài XcodeGen, chạy `xcodegen generate`, mở `Onye.xcodeproj`, đổi `org.example.onye` sang bundle identifier phù hợp, cấu hình Signing & Capabilities/Team, chọn thiết bị iOS generic, Product → Archive rồi dùng Organizer phân phối theo tài khoản và provisioning hợp lệ. Các bước và quyền phụ thuộc loại tài khoản Apple. Kiểm thử chức năng trên thiết bị thật, đặc biệt phát nền, Tệp/iCloud và Subsonic.
