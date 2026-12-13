# SPEC — Onye iOS

## Mục tiêu
Phát triển Onye native iOS (SwiftUI, AVFoundation) từ dự án Android Mochy Music gốc `realidkroo/Mochy-Music`, không dùng Mochy Remake. Port chức năng tối đa khi khả thi trên iOS, giữ giấy phép GPL-3.0. Đây là ứng dụng thử nghiệm không chính thức, không phải web app. Người dùng tự quyết định thiết kế UI/player; không tự thay thế bằng một bản web.

## Phạm vi và giả định
- Giữ ghi công Mochy Music và các dự án được ghi công trong README gốc; giữ Onye miễn phí, không đặt tính năng sau tường phí theo mong muốn của tác giả Mochy.
- iOS 16+, XcodeGen, Xcode/Swift, build và XCTest qua GitHub Actions hoặc macOS; chỉ công bố mã khi được đồng ý; người dùng xử lý ký IPA.
- Mỗi lượt chủ động thực hiện mốc lớn gồm nhiều mốc nhỏ liên quan (mã, kiểm tra, sửa lỗi, tài liệu và trạng thái), làm lâu nếu cần; tự quyết chi tiết nhỏ, tránh dừng sớm. Ưu tiên an toàn dữ liệu và lát cắt hoàn chỉnh, không tuyên bố tính năng chưa kiểm thử là hoàn thành.
- Không tự xóa dữ liệu người dùng, force push, cập nhật Drive hay công bố nguồn; chỉ thay đổi mã/tệp dự án phục vụ phát triển. Drive không đồng bộ tự động.
- Các tính năng, giới hạn và rủi ro hiện có được ghi trong README và STATUS.md. Các thay đổi chỉ được xem là xác minh trên iOS khi thực sự có kết quả build/test và thử thiết bị.

## Theo dõi theo chặng
- `../CHECKLIST.md` là danh sách chính cho các chặng chuyển đổi. Chỉ đánh dấu khi việc mô tả có bằng chứng; mã thử nghiệm chưa build không được coi là chức năng đã xác minh.
- Tỷ lệ đầu việc trong checklist không phải tỷ lệ hoàn thành ứng dụng; tự quyết chi tiết kỹ thuật, báo ngắn sau mỗi chặng và tiếp tục bằng “Làm tiếp”.

- Người dùng cho phép tự quyết; chọn build thử sớm qua GitHub Actions với UI tạm, rồi kiểm tra lại khi UI cuối hoàn thành. Workflow chỉ chạy thủ công, không tự kích hoạt khi push/PR.
