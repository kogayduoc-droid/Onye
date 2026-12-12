# Onye iOS trong nhánh Mochy Music

Nhánh này đặt bản iOS đang phát triển trong `ios-onye/`, dựa trên repository gốc `realidkroo/Mochy-Music`. Nguồn Android gốc và giấy phép được giữ lại. Onye chưa phải bản port hoàn chỉnh, chưa được build hoặc kiểm thử trên iOS.

Workflow ở `.github/workflows/ios-onye.yml` tạo Xcode project bằng XcodeGen và chạy test trên iOS Simulator. Nó chưa tạo IPA và chưa được chạy trong môi trường này.

Để lên GitHub: tạo fork của `realidkroo/Mochy-Music`, đẩy nhánh này lên fork và chạy workflow. Để phát hành hoặc cài IPA trên thiết bị, cần cấu hình ký ứng dụng và quyền Apple phù hợp, sau đó dùng Xcode hoặc workflow riêng. Xem `README.md` trong thư mục này để biết giới hạn và các phần còn thiếu.
