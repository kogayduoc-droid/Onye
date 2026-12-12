# Đưa Onye lên GitHub để kiểm tra build sớm

Gói `Onye-GitHub-build.zip` đi kèm chứa mã iOS đang phát triển, checklist, giấy phép và **hai workflow**. Gói này không chứa mã Android đầy đủ, không chứa nhạc hay IPA. Nên dùng nó trên một **fork mới** của [Mochy Music gốc](https://github.com/realidkroo/Mochy-Music), không dùng Mochy Remake. Không giải nén ghi đè lên repository đang có các thay đổi bạn muốn giữ.

## A. Tạo bản sao và đưa gói lên GitHub

1. Đăng nhập GitHub, mở [Mochy Music gốc](https://github.com/realidkroo/Mochy-Music) và chọn **Fork → Create fork**. Nếu đã có fork với thay đổi riêng, đừng ghi đè; cần sao lưu hoặc xử lý xung đột trước.
2. Trong fork mới, chọn **Add file → Upload files**, chọn `Onye-GitHub-build.zip`, rồi chọn **Commit changes**. Việc tải ZIP lên chỉ đưa tệp ZIP vào repo; GitHub chưa tự giải nén hay nhận workflow.
3. Chọn **Code → Codespaces → Create codespace on main** (hoặc nhánh mặc định). Codespaces có thể yêu cầu kích hoạt hoặc phát sinh giới hạn/chi phí theo tài khoản GitHub.
4. Trong cửa sổ terminal của Codespaces tại thư mục repository, chạy từng dòng:

```bash
test ! -e ios-onye || { echo 'Đã có thư mục ios-onye; dừng để tránh ghi đè'; exit 1; }
unzip -n Onye-GitHub-build.zip
git add CHECKLIST.md ios-onye .github/workflows/ios-onye.yml .github/workflows/ios-onye-device.yml
git commit -m "Add Onye iOS port and build workflows"
git push -u origin HEAD
```

Lệnh đầu yêu cầu thư mục iOS chưa tồn tại. `unzip -n` giữ các tệp đã có thay vì ghi đè. Việc bỏ qua `LICENSE` đã có sẵn từ fork là bình thường; nếu tệp nào khác bị bỏ qua hoặc lệnh lỗi, dừng và gửi ảnh/log, đừng tiếp tục đoán. Tệp ZIP đã tải lên có thể để lại; không cần xóa.

## B. Chạy kiểm tra simulator

1. Trên GitHub của fork, mở tab **Actions**. Nếu được hỏi, bật Actions cho repository.
2. Chọn **Onye iOS build and tests** ở cột bên trái → **Run workflow**, chọn nhánh vừa đưa mã lên → **Run workflow**.
3. Đợi kết quả. Mở lần chạy, tải artifact **onye-ios-simulator-diagnostics** nếu có và gửi lại đây; nếu không có artifact, gửi ảnh hoặc nội dung dòng báo lỗi và tên bước. Có thể mất thời gian chuẩn bị macOS và cài XcodeGen.
4. Build/test có thể lỗi vì mã iOS chưa từng được Xcode xác minh. Mình cần log để sửa, và có thể cần chạy lại nhiều lần; không thể bảo đảm hoàn thành chỉ trong một lần chạy.

## C. Kiểm tra IPA chưa ký

Sau khi simulator được xử lý, chọn workflow **Onye iOS unsigned device package → Run workflow** và đợi. Nếu thành công, tải artifact **Onye-unsigned-device-package**; nếu lỗi, tải **Onye-device-build-log** hoặc gửi thông báo lỗi. IPA chưa ký **không cài trực tiếp** lên iPhone, cần ký lại với phương thức/tài khoản phù hợp. Nó không phải bản App Store/TestFlight.

Đây chỉ là kiểm tra sớm với UI tạm. Cần chạy lại và kiểm tra icon, UI cuối, xoay, hỗ trợ truy cập và thiết bị thật khi thiết kế hoàn thành. Không đưa mật khẩu Apple ID, chứng chỉ hoặc khóa bí mật vào repo hay log.
