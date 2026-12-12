# CHECKLIST — Chuyển Mochy Music gốc sang Onye iOS

**Nguồn:** `realidkroo/Mochy-Music`, commit gốc `c534cb8566d544e48a311062b4d08c0df84c5171`. Ứng dụng là Swift/iOS native, không dùng Mochy Remake. Người dùng tự quyết định thiết kế UI/player; các màn hiện tại là giao diện kỹ thuật tạm để thực hiện và kiểm tra chức năng.

## Cách đọc và tính tiến độ

- `[x]` nghĩa là **đã hoàn tất đúng việc ghi ở dòng đó**, với bằng chứng trong trạng thái/tài liệu tương ứng; không có nghĩa toàn bộ ứng dụng đã chạy.
- `[ ]` gồm việc chưa làm, mới có mã thử nghiệm nhưng chưa kiểm chứng, hoặc bị chặn. Nhiều mã iOS đã có sẵn; chưa đánh dấu hoàn tất các tính năng đó chỉ vì build/XCTest đã đạt; vẫn cần thử hành vi iOS.
- **Phần trăm danh sách** = số ô `[x]` chia tổng ô trong các chặng, làm tròn một chữ số thập phân. Đây chỉ là tỷ lệ đầu việc trong kế hoạch, **không phải phần trăm chức năng hay thời gian hoàn thành ứng dụng**; các việc không có độ khó bằng nhau và có thể được bổ sung sau khi đối chiếu sâu.
- Xong một chặng khi mọi ô trong chặng đó đã có bằng chứng; không đánh dấu build hoặc kiểm thử khi không có kết quả. Có thể làm chặng khác song song khi một mục cần Xcode/thiết bị đang bị chặn. Người dùng đã cho phép tự quyết: có thể chạy workflow thủ công sớm với UI tạm để phát hiện lỗi; cần kiểm tra lại sau khi UI cuối hoàn thành.
- Các tính năng phụ thuộc hệ điều hành, dịch vụ, quyền truy cập hoặc điều khoản bên thứ ba được đánh giá và làm phương án iOS hợp pháp/khả thi; không cam kết sao chép máy móc API Android hoặc vượt cơ chế bảo vệ. Nếu không khả thi, ghi rõ thay thế/giới hạn và bằng chứng.

## Chặng 1 — Lập nền và kiểm kê
- [x] Xác nhận nguồn Android gốc, nhánh iOS, giấy phép và phạm vi native iOS; ghi trong `ios-onye/SPEC.md`, `ios-onye/FORK_NOTES.md`.
- [x] Kiểm kê các nhóm mã Android và các nguồn/module hiện diện; lập các chặng bao phủ bên dưới và bảng đối chiếu `ios-onye/PORT_MATRIX.md`.
- [x] Kiểm tra dự án iOS có cấu hình XcodeGen, plist, source, XCTest và workflow simulator/IPA chưa ký.
- [x] Củng cố công cụ kiểm tra đầu vào để báo lỗi plist sai kiểu, cấu hình mở audio, phát nền và xoay màn hình mà không tự sửa dữ liệu.
- [x] Viết và chạy kiểm thử tự động cho công cụ kiểm tra đầu vào; tích hợp các kiểm thử này vào workflow simulator.
- [x] Chạy kiểm tra cú pháp Swift, preflight, kiểm tra whitespace và cập nhật tài liệu/patch; ghi rõ các phần chưa thể xác minh.

## Chặng 2 — Build và nền tảng iOS
- [x] Kiểm tra tĩnh cấu trúc YAML XcodeGen, target ứng dụng/XCTest, scheme và hai workflow chạy thủ công; thêm kiểm thử công cụ. Không thay thế build.
- [x] Tạo project bằng XcodeGen trên macOS và xử lý lỗi cấu hình, phụ thuộc, ký hiệu Swift/API iOS.
- [x] Build ứng dụng cho iPhone simulator với iOS 16+ và lưu log kết quả.
- [x] Chạy toàn bộ XCTest trên simulator, sửa các lỗi và lưu kết quả.
- [ ] Build thiết bị unsigned bằng workflow và kiểm tra cấu trúc IPA; không nhầm IPA unsigned với bản cài được.
- [ ] Rà cấu hình tên, icon, bundle identifier, quyền, xoay ngang/dọc, accessibility và phân phối theo yêu cầu iOS.

## Chặng 3 — Tệp nhạc và thư viện cục bộ
- [x] Viết đối chiếu thiết bị/inode khi xác nhận dọn tệp nhập tạm và bổ sung ca thay tệp/symlink trong XCTest; chưa coi việc này là kiểm thử iOS.
- [x] Viết lớp bảo vệ bổ sung khi mở nguồn nhập: không theo symlink cuối, không chờ FIFO, kiểm tra tệp thường và định danh descriptor; thêm ca XCTest. Đây là hoàn tất phần mã, XCTest/iOS vẫn chờ các mục kiểm thử bên dưới.
- [ ] Nhập tệp/thư mục từ Files, iCloud; xử lý quyền, hủy, trùng tên và tệp không còn.
- [ ] Quét thư viện, lọc, sắp xếp, nhóm theo bài/album/nghệ sĩ/thể loại và làm mới dữ liệu.
- [ ] Đọc metadata, ảnh bìa, thời lượng, số đĩa/bài, các định dạng iOS hỗ trợ và xử lý trường thiếu.
- [ ] Sửa metadata của Onye, đọc lại/xuất thông tin và phân biệt sửa dữ liệu app với sửa tệp gốc.
- [ ] Xóa tệp hoặc chỉ gỡ liên kết, kiểm tra tác động tới queue, playlist, metadata và dữ liệu liên quan.
- [ ] Kiểm thử tệp lớn, tên Unicode, tệp trùng/hỏng, symlink, iCloud chưa tải và giới hạn tài nguyên.

## Chặng 4 — Phát nhạc và điều khiển hệ thống
- [ ] Phát/tạm dừng, bài trước/sau, tua, tốc độ, lặp, shuffle và trạng thái lỗi.
- [ ] Phát nền, màn hình khóa, Control Center, remote commands và cập nhật Now Playing.
- [ ] Xử lý gián đoạn cuộc gọi, tai nghe/Bluetooth, AirPlay, thay route, audio-session/media reset.
- [ ] Khôi phục phiên phát và vị trí an toàn sau đóng app; xử lý seek/timeout và file bị thay thế.
- [ ] Kiểm thử thực tế codec, nguồn local/stream, mạng yếu, tai nghe và phát nền trên iPhone.

## Chặng 5 — Hàng đợi và chuyển bài
- [ ] Xem, tìm, thêm, xóa, kéo và sắp xếp hàng đợi; bảo vệ bài đang phát.
- [ ] Chọn nhiều, phát tiếp, đưa xuống cuối, xem trước và hoàn tác có kiểm tra xung đột.
- [ ] Đồng bộ chính xác shuffle, lặp, lịch sử trước/sau và thay đổi hàng đợi trong lúc phát.
- [ ] Lưu/khôi phục hàng đợi và phiên đặt tên, xử lý mục thiếu và ID nguồn khác nhau.
- [ ] Đối chiếu crossfade, chuyển bài/MixIt Android; xây dựng phương án iOS khả thi và kiểm thử tiếng.

## Chặng 6 — Playlist
- [ ] Tạo, đổi tên, sao chép, xóa, đổi ảnh bìa và sắp xếp playlist cục bộ.
- [ ] Thêm/gỡ/di chuyển từng bài hoặc nhiều bài, khóa kéo thứ tự, xem trước và hoàn tác hợp lệ.
- [ ] Kiểm tra mục thiếu, thay liên kết, tìm bài có thể trùng, so sánh/gộp playlist.
- [ ] Nhập/xuất M3U/M3U8/CSV, xử lý đường dẫn, metadata, giới hạn và quyền riêng tư.
- [ ] Đối chiếu và kiểm thử playlist máy chủ: tạo/sửa/xóa, thêm/gỡ, mục trùng và xung đột đồng thời.

## Chặng 7 — Tìm kiếm, lịch sử và khám phá
- [x] Viết lịch sử sự kiện cục bộ tùy chọn mặc định tắt, giới hạn lưu và xác nhận xóa/tắt, kèm XCTest; khác ngưỡng/nguồn Android và chưa kiểm thử iOS.
- [x] Viết danh sách thử nghiệm lượt nghe cục bộ ghi nhận gần nhất theo ngày, tìm kiếm/phát và quy tắc nhóm có XCTest; không phải toàn bộ lịch sử sự kiện và chưa kiểm thử iOS.
- [ ] Tìm cục bộ theo tên bài, album, nghệ sĩ, thể loại và tên tệp, hỗ trợ tiếng Việt.
- [ ] Tìm nguồn máy chủ, phân trang, hủy/đổi truy vấn và xử lý kết quả lỗi hoặc bị thay đổi.
- [ ] Hoàn thiện kết quả đã mở gần đây cho bài, album, nghệ sĩ, playlist; xác định lưu tùy chọn và xóa riêng tư.
- [ ] Lịch sử nghe, bài nghe nhiều, mới thêm và bộ lọc thống kê; đối chiếu định nghĩa với Android.
- [ ] Danh sách thông minh, gợi ý/ngẫu nhiên, nội dung tương tự/nổi bật theo nguồn hỗ trợ.

## Chặng 8 — Lời bài hát và metadata liên quan
- [ ] Nhập, đọc và ưu tiên lời nhúng/sidecar/nguồn phù hợp; xử lý tệp và định dạng không hợp lệ.
- [ ] Lời đồng bộ LRC, dòng/từ, độ trễ, tua tới dòng và hiển thị khi phát.
- [ ] Biên tập, lưu, xóa, nhập/xuất lời; cảnh báo thông tin bị mất khi đổi định dạng.
- [ ] Đối chiếu các nhà cung cấp lời Android, quyền truy cập và lựa chọn iOS hợp pháp.
- [ ] Kiểm thử thời gian, Unicode, nội dung lớn, trạng thái không có lời và chạy nền.

## Chặng 9 — Máy chủ và nguồn nhạc
- [ ] Kiểm thử kết nối HTTPS, xác thực và nhiều cấu hình Subsonic/Navidrome, lưu bí mật trong Keychain.
- [ ] Duyệt thư mục, nghệ sĩ, album, bài, thể loại, yêu thích và phân trang theo API được hỗ trợ.
- [ ] Phát stream, tải offline, hủy/tải lại, giới hạn dung lượng và kiểm tra mạng.
- [ ] Bookmark, hàng đợi, đánh giá, podcast, gợi ý và lịch sử máy chủ theo khả năng server.
- [ ] Đối chiếu Apple Music, Spotify, JioSaavn và các nguồn/module khác của Android; xác minh API, quyền và phương án iOS trước khi thực hiện.
- [ ] Kiểm thử nhiều phiên bản server, lỗi xác thực, redirect, trùng ID, thay đổi đồng thời và không lộ thông tin đăng nhập.

## Chặng 10 — Sao lưu, nhập và phục hồi
- [ ] Sao lưu/khôi phục dữ liệu ứng dụng, xác minh định dạng, phiên bản, dung lượng và dữ liệu lỗi.
- [ ] Bảo vệ dữ liệu hiện tại, xác nhận tác động và hoàn tác phù hợp; phân biệt dữ liệu app với nhạc/Keychain.
- [ ] Đồng bộ WebDAV tùy chọn, điều kiện ghi/xóa, xung đột, xác thực và giới hạn server.
- [ ] Đối chiếu nhập/chuyển thư viện từ ứng dụng và tài khoản khác trong Android, kiểm tra quyền/API.
- [ ] Kiểm thử khôi phục thiếu tệp, backup hỏng, gián đoạn, quyền Files/iCloud và dữ liệu lớn.

## Chặng 11 — Âm thanh nâng cao
- [ ] Đối chiếu EQ, AudioLab, preset, AutoEQ và giới hạn AVAudioEngine/định dạng iOS.
- [ ] Đối chiếu ReplayGain, âm lượng, pitch/rate, giới hạn và tránh xử lý gain hai lần.
- [ ] Đánh giá hiệu ứng DSP/native Android, mixer/stage và các phương án thay thế iOS an toàn.
- [ ] Kiểm thử chất lượng âm thanh, thay đổi thiết bị, tài nguyên và khả năng khôi phục khi lỗi.

## Chặng 12 — Giao diện và cá nhân hóa
- [ ] Xác định hợp đồng dữ liệu/điều khiển cho UI và player do người dùng tự thiết kế, không tự áp đặt bố cục cuối.
- [ ] Rà mini-player, màn player, hàng đợi, lời, điều hướng và màn hình ngang theo thiết kế người dùng.
- [ ] Đối chiếu theme, màu, typography, ảnh bìa, hiệu ứng và cài đặt hiển thị Android với API iOS.
- [ ] Accessibility, Dynamic Type, VoiceOver, tương phản, ngôn ngữ, vùng an toàn và kích cỡ iPhone/iPad.
- [ ] Đánh giá hệ skin/module/player tùy biến Android; chỉ hỗ trợ cách an toàn, phù hợp chính sách iOS.

## Chặng 13 — Tính năng hệ thống và thiết bị
- [ ] Đối chiếu widget, Live Activities/lock screen và khả năng triển khai trên phiên bản iOS hỗ trợ.
- [ ] Đối chiếu Android Auto, Cast, TV/phone/remote link và chọn tương đương CarPlay/AirPlay khi có quyền và khả thi.
- [ ] Đối chiếu nhận diện nhạc, ShazamKit, scrobble/Last.fm và quyền hoặc tài khoản cần thiết.
- [ ] Đánh giá chia sẻ, liên kết sâu, Discord, thông báo, dịch vụ nền và giới hạn nền tảng.
- [ ] Đối chiếu hồ sơ, đồng bộ, onboarding, cài đặt, ngôn ngữ và bảo vệ thông tin cá nhân.

## Chặng 14 — Module, tích hợp và phần đặc thù Android
- [ ] Kiểm kê API/pack/bridge/module Android, định dạng `.mochypck`, quyền và nguồn tin cậy.
- [ ] Đánh giá an toàn, chính sách iOS, sandbox và khả năng tương thích khi chạy mã/nguồn tùy biến; không chạy mã tải về tùy tiện.
- [ ] Đối chiếu cập nhật ứng dụng, dịch vụ Android, floating UI và chức năng không có API tương đương; ghi phương án hoặc giới hạn.
- [ ] Kiểm tra giấy phép, bản quyền, điều khoản dịch vụ và các phụ thuộc trước khi đưa vào ứng dụng.

## Chặng 15 — Kiểm thử tích hợp và phát hành
- [ ] Chạy lại toàn bộ build/XCTest và kiểm thử luồng thư viện → playlist → phát → khôi phục.
- [ ] Kiểm thử thiết bị thật: nền/khóa màn hình, Bluetooth/AirPlay, Files/iCloud, mạng và server.
- [ ] Kiểm tra hiệu năng, bộ nhớ, pin, dữ liệu riêng tư, lỗi khôi phục và khả năng tiếp cận.
- [ ] Hoàn thiện hướng dẫn build, ký/cài, sao lưu và các tính năng chưa hỗ trợ; không coi IPA chưa ký là bản cài trực tiếp.
- [ ] Rà toàn bộ checklist với mã Android gốc, bằng chứng kiểm thử và các giới hạn còn lại trước khi tuyên bố hoàn tất.
