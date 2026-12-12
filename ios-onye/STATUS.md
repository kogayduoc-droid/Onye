# STATUS — Onye iOS

## Đang ở đâu
- IPA unsigned cập nhật cho commit `b31fa13` đã build, kiểm tra và upload thành công: [run 48978076231](https://github.com/kogayduoc-droid/Onye/actions/runs/48978076231), artifact hết hạn 19/12/2026. Chưa ký hoặc thử trên thiết bị thật.
- Bổ sung bảo vệ ID cục bộ mơ hồ cho xóa/chia sẻ tệp, ảnh bìa, metadata, yêu thích, lời nhúng, lịch sử và thao tác hàng loạt. Metadata đọc nền chỉ được ghi nếu ID vẫn duy nhất và URL còn khớp; không chứng minh nội dung tệp không đổi. Các thao tác dọn liên kết thiếu vẫn giữ ID trùng. Build simulator và bước XCTest đã đạt trên commit `b31fa13`: [run 48977187128](https://github.com/kogayduoc-droid/Onye/actions/runs/48977187128). Không có số test chi tiết do sandbox không tải được log artifact.
- 12/12/2026: [GitHub Actions run 48975946967](https://github.com/kogayduoc-droid/Onye/actions/runs/48975946967) trên commit `ac6f90b` build Release iphoneos unsigned, đóng gói IPA, kiểm tra ZIP và `check_ipa.py`, tạo checksum và tải artifact thành công. Artifact `Onye-unsigned-device-package` hết hạn 19/12/2026. Chưa tải được artifact trong sandbox, chưa ký hoặc thử cài trên thiết bị.
- 12/12/2026: [GitHub Actions run 48974069837](https://github.com/kogayduoc-droid/Onye/actions/runs/48974069837) thành công: XcodeGen, simulator build và bước XCTest trên commit `da5be54` của nhánh làm việc. Các sửa lỗi đang ở PR #2, chưa gộp vào main. Không có số lượng test chi tiết do log artifact không truy cập được từ sandbox; cần thử thiết bị thật và UI cuối.
- 12/12/2026, sau tích hợp: bổ sung chỉ mục bài cục bộ khi thay danh sách, lọc ID trùng khi phát, tra dấu/tìm kiếm, xử lý playlist, kiểm tra lại hàng đợi khi xác nhận phiên tự động. Không đổi định dạng lưu. Xem cuối README. Đã thêm 6 XCTest trong scheme kiểm thử.
- Lần kiểm tra mới nhất: preflight đạt, 332 tệp Swift qua tree-sitter, 19 test công cụ đạt và 6 bỏ qua vì thiếu Ruby. Môi trường cục bộ không có Xcode; xem kết quả GitHub bên dưới. 15/81 ô checklist.
- Nền SwiftUI/AVFoundation đang phát triển, chưa phải port hoàn chỉnh; đã có IPA unsigned, chưa ký hoặc thử trên thiết bị thật. Người dùng cho phép tự quyết; chọn build thử sớm bằng UI tạm, kiểm tra lại sau khi UI hoàn thành. Hai workflow chạy thủ công, không tự chạy khi push/PR.
- 12/12/2026: đã tích hợp `Onye-GitHub-build.zip` từ `Onye-chuyen-chat.zip` vào cây làm việc `kogayduoc-droid/Onye`, nhánh `arena/7cc87adc-onye` (nền `9c90c46`). Ba SHA-256 khớp bàn giao; `LICENSE` trùng; `git apply --reverse --check` khớp trước khi sửa. Không áp thêm patch.
- Đã bổ sung khai báo API, mô tả mạng nội bộ, xoay iPad và kiểm tra IPA sau đóng gói (xem CHANG_2_AUDIT.md). Preflight đạt, tree-sitter 331 tệp Swift đạt, YAML và Bash `bash -n` đạt, `git diff --cached --check` bằng index tạm đạt. 19/25 test công cụ đạt; 6 ca cần Ruby bị bỏ qua do thiếu Ruby. Kiểm tra IPA unsigned đã chạy trên GitHub Actions; chưa thử cài.
- Xóa chỉ tệp vẫn giữ nhiều tham chiếu theo tên tệp; tệp cùng tên khác nội dung có thể nhận dữ liệu cũ. So sánh thống kê không phát hiện mọi thay đổi và không nguyên tử. Xem README để biết giới hạn.

## Cách kiểm tra
- Tại `ios-onye`: `python3 tools/checklist_progress.py`, `ruby tools/check_build_contract.rb`, `python3 -B -m unittest discover -s tools/tests -p 'test_*.py' -v`, `python3 tools/preflight.py` và `python3 tools/check_swift_syntax.py` (tree-sitter cần được cài); chỉ kiểm tra đầu vào và cú pháp, không typecheck/build.
- Trên macOS có Xcode/XcodeGen: `xcodegen generate`, rồi `xcodebuild test -project Onye.xcodeproj -scheme Onye -destination 'platform=iOS Simulator,id=<UDID>' CODE_SIGNING_ALLOWED=NO`; hoặc chạy workflow `Onye iOS build and tests` trên GitHub. Xem `GITHUB_BUILD.md` để xuất IPA chưa ký và ký phù hợp.
- Workflow simulator đã chạy thành công trên nhánh làm việc; workflow cần có trên nhánh mặc định để dispatch.

## Giả định và quyết định
- Lịch sử nhóm theo ngày địa phương, bộ lọc ngắn bao gồm hôm nay và không gồm ngày tương lai; không gộp các lượt cùng bài như Android. CSV là ảnh chụp có xác nhận, tên tệp + giờ UTC, không mã hóa, không phải backup và không tự cập nhật khi lịch sử đổi. Chưa kiểm tra Files/iOS.
- ID thư viện mơ hồ không được chọn đại trong các màn gần đây/nghe nhiều/báo cáo; CSV đánh dấu không khả dụng chứ không khẳng định mất tệp. Kiểm tra ID không chứng minh nội dung tệp và chưa thay mọi luồng trong app. Queue gỡ/sắp xếp/di chuyển/undo từ chối hàng đợi lỗi.
- Khi quét thư viện không đọc được/không xác định loại ứng viên audio, không thay danh sách trước; lúc khởi động danh sách trước có thể rỗng và danh sách giữ lại có thể đã cũ. Quét không nguyên tử, đang chạy đồng bộ và có thể bị từ chối thận trọng. Nút làm mới bị chặn khi nhập/tải.
- Gỡ một/nhiều sự kiện lịch sử có xác nhận, lựa chọn ẩn vẫn tính; từ chối nếu nội dung snapshot đổi. Không xóa nhạc/thống kê và không có hoàn tác. So sánh không nguyên tử hoặc chống ABA, dữ liệu ghi qua UserDefaults không bảo đảm bền vững.
- Lịch sử từng lượt cục bộ mặc định tắt, chỉ ghi từ khi bật theo ngưỡng thống kê iOS (khác Android), tối đa 1.000, không chứa playTime/server, lưu UserDefaults không mã hóa riêng, không gồm trong JSON/raw plist Onye nhưng sao lưu hệ thống có thể chứa. Xóa tệp/thống kê/khôi phục JSON không xóa lịch sử; cần xóa riêng. Snapshot không nguyên tử; dữ liệu lỗi không ghi đè, không tự xóa.
- Danh sách lượt nghe mới dùng `localLastListens` có sẵn, một mốc/bài cục bộ còn trên máy; không bao gồm sự kiện đầy đủ, bài server, hoặc tệp thiếu. Giới hạn 50.000, bỏ ID mơ hồ; thời gian theo múi giờ và đồng hồ, dữ liệu có trong backup JSON không mã hóa. Màn là UI kỹ thuật tạm.
- Người dùng không chuyên IT, yêu cầu tự quyết chi tiết kỹ thuật, theo `../CHECKLIST.md`, báo tỷ lệ sau mỗi chặng và tiếp tục bằng “Làm tiếp”; không coi tỷ lệ ô là tỷ lệ hoàn thành ứng dụng.
- Người dùng muốn mỗi lượt làm mốc lớn gồm rất nhiều mốc nhỏ, có thể chạy lâu; tiếp tục bằng `T`, chủ động gộp mã, kiểm tra, sửa lỗi và tài liệu, không thay stack, không tạo web thay thế, không tự đưa mã lên GitHub/Drive.
- Khi thống kê tác động xóa không khả dụng, từ chối xóa tệp kèm dữ liệu nhưng vẫn cho chọn chỉ xóa tệp; việc đối chiếu tổng hợp không đảm bảo dữ liệu không đổi.
- So khớp tên tệp theo hướng thận trọng (bỏ qua hoa/thường và chuẩn Unicode): có thể giữ nhầm tham chiếu thiếu nhưng tránh gỡ nhầm khi thư viện cũ.
- Không chạy nhập và tải chồng lấn; gọi tải từng bài trong phiên tải lô vẫn được phép. Tệp tạm tạo độc quyền; nguồn mở với O_NOFOLLOW/O_NONBLOCK và kiểm tra fstat/định danh nếu có. O_NOFOLLOW chỉ bảo vệ thành phần cuối, metadata không chứng minh nội dung không đổi, kiểm tra/di chuyển không nguyên tử và provider có thể có hạn chế.
- Seek bookmark/A–B hết hạn sẽ tạm dừng thay vì tự phát, A–B bị tắt; timeout 15 giây có thể trễ trong nền và chưa được xác thực AVPlayer.
- Chỉ tự phát sau gián đoạn nếu hệ thống cho phép và ý định phát chưa bị hủy; khi audio session kích hoạt lỗi hoặc media reset thì giữ tạm dừng. Cần thử thông báo thực tế trên thiết bị.
- Nhạc mới dùng ngày tạo tệp do filesystem cung cấp, không phải thời điểm thêm Android; không tạo dữ liệu giả khi thiếu, mở lại màn để cập nhật ngày/múi giờ.
- Danh sách bài đã mở khi tìm mặc định giữ RAM, tùy chọn lưu tối đa 30 tên tệp trên thiết bị; không lưu câu tìm/URL hoặc trong backup JSON, không mã hóa riêng. Album/nghệ sĩ/playlist cục bộ có 30 nhóm riêng, tùy chọn lưu độc lập không mã hóa riêng/backup JSON, server có danh sách tạm riêng trong màn Subsonic; sao lưu hệ thống iOS có thể khác.
- Gợi ý trùng playlist chỉ là tên/nghệ sĩ đã chuẩn hóa; không chứng minh cùng bản thu, không tự chọn, không xóa audio; giới hạn 10.000 mục.
- Token hàng đợi đổi mỗi khi gán hàng đợi/bài hiện tại hoặc đổi shuffle; có thể từ chối thận trọng cả gán lại cùng giá trị. Không lưu token giữa phiên, không bảo đảm tệp hoặc URL server còn hợp lệ.
- Kết quả Subsonic gần đây chỉ RAM trong phiên màn hình, dữ liệu ID/tên do server cung cấp có thể chứa thông tin riêng tư. Mở lại gửi yêu cầu server, không tự phát; playlist được ghi khi duyệt thay vì tìm search3; danh sách bị xóa khi đóng màn.
- Phân trang search3 tối đa 10.000 mục thô mỗi loại, từ chối trang lớn hơn yêu cầu/ID không hợp lệ; có thể không tương thích server không tuân thủ và không bảo đảm snapshot khi thư viện server thay đổi.
- Thêm nhóm local vào hàng đợi theo tối đa 1.000 mục nguồn đầu tiên; không tự bù khi mục bị bỏ, ID có sẵn được chuyển chỗ. Đối chiếu theo ID/thư viện đang tải, không chứng minh nội dung tệp; khác biệt hàng đợi Android chưa kiểm chứng đầy đủ.
- Khóa chỉnh thứ tự chỉ ngăn kéo thủ công, là cài đặt chung lưu tại thiết bị, không nằm trong backup JSON; không ngăn sắp xếp có xác nhận, thêm hay gỡ bài. Hoàn tác kéo/sắp xếp gần nhất chỉ RAM.
- Thêm nhiều bài từ thư viện kiểm tra snapshot playlist và thứ tự ID đã chọn, từ chối khi đang nhập/tải; trạng thái tệp dựa trên thư viện đang tải, không kiểm hash hay tệp trên ổ.
- Xóa playlist giữ tệp nhạc và ảnh bìa tùy chọn; không có hoàn tác xóa playlist. Snapshot chỉ so các playlist được chọn, không khóa tiến trình khác; UserDefaults không bảo đảm ghi giao dịch bền vững.
- Gỡ nhiều bài chỉ gỡ tham chiếu, không chạm tệp; tối đa 1.000 mục, từ chối snapshot không hợp lệ hoặc playlist đổi so với bản xem trước; hoàn tác chỉ trong RAM.
- Thêm sang playlist chỉ sao chép tham chiếu, có chọn lô 1.000 hoặc chọn từng bài, tùy chọn mục thiếu mặc định tắt; mục ẩn khi tìm vẫn có thể được chọn. Chưa hỗ trợ server hay tự xử lý mọi lô.

## Chặn và giới hạn
- Môi trường hiện tại thiếu Swift/Xcode/iOS SDK; chưa thể typecheck, build hoặc chạy XCTest/iOS. Tree-sitter không chứng minh tương thích Swift hoặc iOS SDK.
- Build và XCTest simulator thành công không chứng minh toàn bộ tính năng iOS hoạt động. Cần đặc biệt kiểm tra xóa, import, metadata và phát trên thiết bị.
- Thao tác nhập, dọn tệp tạm, xóa tệp/metadata, gỡ tham chiếu và relink không phải giao dịch; có thể xảy ra thay đổi đồng thời hoặc dọn không đầy đủ. Tệp tạm thiếu device/inode không đủ điều kiện để liệt kê/xóa; so sánh vẫn không phát hiện sửa giữ nguyên thuộc tính, tái sử dụng inode hay đổi sau khi kiểm tra. Không xóa dữ liệu thực để kiểm thử.
- Đã smoke-test O_EXCL, O_NOFOLLOW và O_NONBLOCK với tệp/symlink/FIFO bằng Python trên filesystem Linux; không kiểm chứng mã Swift/Darwin hay iOS.

## Bước tiếp theo
- Để chạy thủ công trên GitHub, cần workflow có trên nhánh mặc định trước (xem `GITHUB_BUILD.md`), hoặc dùng Xcode trên Mac. Đã chạy simulator và đóng gói thiết bị unsigned trên nhánh làm việc; cần kiểm thử thiết bị thật sau khi ký phù hợp.
- Chạy thử workflow sau khi mã có trên GitHub; sau UI cuối kiểm tra lại cấu hình/thiết bị. Tiếp tục Chặng 3 và Chặng 7; cần kiểm tra lịch sử sự kiện thực tế trên iOS và đánh giá mức tương đương Android. Tiếp tục các phần code/kiểm tra khả thi thuộc các chặng khác, không đánh dấu build/XCTest khi chưa có bằng chứng. Nếu bị chặn, tiếp tục việc có thể làm tại các chặng sau và giữ mục build chưa đánh dấu.
