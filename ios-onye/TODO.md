# TODO — Onye iOS

Kế hoạch theo chặng và cách tính tiến độ chính: `../CHECKLIST.md`. Danh sách dưới đây là nhật ký việc kỹ thuật; các mục mã đã viết không đồng nghĩa đã kiểm thử iOS.

- [x] Lập hồ sơ mục tiêu và trạng thái để nối tiếp bằng lệnh ngắn.
  - Tiêu chí: SPEC.md, TODO.md, STATUS.md trong ios-onye, ghi rõ giới hạn và cách kiểm tra.
- [x] Tăng an toàn xác nhận xóa tệp và dữ liệu liên quan.
  - Tiêu chí: từ chối lựa chọn xóa kèm dữ liệu nếu thống kê ảnh hưởng thay đổi hoặc không thống kê được; bổ sung XCTest logic và tài liệu. Đã kiểm tra cú pháp/preflight, chưa chạy XCTest.
- [x] Xác minh build simulator và bước XCTest bằng GitHub Actions (run `48977187128`); cần tiếp tục chạy lại sau các thay đổi. Chưa xác minh hành vi trên thiết bị thật.
- [x] Củng cố gỡ mục playlist thiếu và relink khi thư viện chưa reload.
  - Tiêu chí: kiểm tra tên trong thư mục lúc xác nhận, snapshot tệp thay thế, từ chối khi đang nhập/tải; bổ sung XCTest và tài liệu. Chưa chạy XCTest/iOS.
- [x] Củng cố luồng mở bookmark, phiên và bảo vệ tiến độ trong khi tua.
  - Tiêu chí: so lại tệp hiện tại và dấu trước xác nhận, đối chiếu danh sách khi xóa toàn bộ dấu, không lưu vị trí đang chờ seek; có XCTest logic/tài liệu. Chưa build/XCTest hoặc thử AVPlayer.
- [x] Củng cố nhập và tải đồng thời, tệp tạm và thay thế tệp nguồn.
  - Tiêu chí: khóa nhập/tải chồng lấn trong app; tệp tạm tạo độc quyền và không dọn khi chưa tạo được; đối chiếu định danh nguồn nếu có, thêm XCTest và tài liệu. Chưa chạy XCTest/iOS.
- [x] Bổ sung timeout và kiểm tra token cho seek bookmark/A–B.
  - Tiêu chí: dùng timeout giới hạn, bỏ callback cũ, tạm dừng khi lỗi, tránh chuyển bài trong khi seek và thêm XCTest quy tắc. Mã chưa build/chạy XCTest hoặc thử AVPlayer iOS.
- [x] Củng cố logic gián đoạn, mất đầu ra, audio-session và media reset.
  - Tiêu chí: theo dõi ý định tiếp tục, không tự phát sau reset hoặc khi kích hoạt thất bại, thêm XCTest quy tắc và tài liệu. Chưa build/chạy XCTest hoặc thử trên thiết bị.
- [x] Thêm kiểm tra tĩnh nhãn bắt buộc ở ba hàm lưu/nhập playlist quan trọng.
  - Tree-sitter quét lời gọi trực tiếp, test cả nhãn lồng và trường hợp thiếu; chỉ là kiểm tra mục tiêu, không typecheck hay thay Xcode.
- [x] Đồng bộ nhập CSV với thay đổi xác thực nhập M3U và nhận diện ID mơ hồ.
  - Sửa các lời gọi nhập M3U sau khi đổi tham số; dùng cùng phương án cho CSV, từ chối kết quả đổi, bổ sung XCTest. Chưa build/XCTest/iOS.
- [x] Rà nhập M3U theo tên và metadata khi ID thư viện mơ hồ.
  - Phân biệt ID mơ hồ với thiếu tệp, luôn bỏ ID mơ hồ kể cả khi giữ tham chiếu thiếu, kiểm tra lại phương án đã xem và mã hóa trước khi thay playlist. Thêm XCTest chính sách, chưa build/XCTest/iOS.
- [x] Rà lưu hàng đợi thành playlist và so sánh playlist khi có ID mơ hồ.
  - Lưu hàng đợi kiểm tra ID/URL và phương án đang xem; so sánh từ chối ID mơ hồ trong kết quả thay vì coi là thiếu. Thêm XCTest chính sách; chưa build/XCTest/iOS.
- [x] Chặn tạo playlist cố định nếu kết quả hoặc số lượng bỏ qua đổi sau khi bấm xác nhận.
  - Chụp tên và phương án, đối chiếu lại trước khi ghi; thêm XCTest so sánh phương án. Chưa build/XCTest/iOS; không khóa filesystem và không chống thay đổi rồi trở lại.
- [x] Siết đối chiếu ảnh chụp nhóm khi thêm hàng đợi và tạo playlist cố định.
  - Giữ giới hạn 1.000 đầu vào khi thêm hàng đợi; loại ID mơ hồ hoặc URL đổi, chụp và kiểm tra URL khi tạo playlist; bổ sung XCTest. Chưa build/XCTest/iOS, không phát hiện tệp khác nội dung tại cùng URL.
- [ ] Rà soát các luồng thao tác tệp, phát lại và khôi phục sau xóa/nhập lại.
  - Tiêu chí: kiểm thử tích hợp hoặc thiết bị về trạng thái phát, queue, playlist, metadata và phiên; sửa lỗi được chứng minh; ghi giới hạn.
- [x] Thêm màn duyệt nhạc mới theo ngày tạo tệp, đối chiếu Recently Added Android.
  - Tiêu chí: nhóm ngày/tuần/tháng, tìm/lọc, phát và thêm hàng đợi, xử lý ngày thiếu/tương lai, XCTest quy tắc và tài liệu khác biệt. Mã chưa build/XCTest/iOS.
- [x] Thêm danh sách tạm các bài cục bộ đã mở từ kết quả tìm.
  - Tiêu chí: tối đa 30 ID trong RAM, không lưu câu tìm/URL, mở lại/gỡ/xóa có đối chiếu, XCTest và bảng đối chiếu Android. Chưa build/XCTest/iOS.
- [x] Gợi ý bài có thể trùng trong playlist cục bộ, theo chức năng Android gốc.
  - Tiêu chí: nhóm theo metadata, người dùng tự chọn, giữ tối thiểu một mỗi nhóm, xác nhận và đối chiếu snapshot, hoàn tác tạm; thêm XCTest/tài liệu. Chưa build/XCTest/iOS.
- [x] Thêm bài từ playlist cục bộ sang playlist cục bộ khác theo lô.
  - Tiêu chí: chọn đích/lô, xem trước và xác nhận, giữ/bỏ mục thiếu, đối chiếu nguồn/đích, hoàn tác tạm; thêm XCTest/tài liệu. Chưa build/XCTest/iOS.
- [x] Mở rộng thêm bài sang playlist khác với chọn thủ công và tìm trong từng lô.
  - Tiêu chí: lựa chọn không phụ thuộc bộ lọc, giữ thứ tự nguồn, xem trước/đối chiếu và kiểm thử logic lựa chọn. Chưa build/XCTest/iOS.
- [x] Củng cố gỡ nhiều mục playlist với xem trước và đối chiếu snapshot.
  - Tiêu chí: hiển thị cả lựa chọn bị ẩn, từ chối playlist thay đổi và dữ liệu không hợp lệ, giữ hoàn tác; thêm XCTest logic. Chưa build/XCTest/iOS.
- [x] Củng cố xác nhận xóa playlist và nhất quán nhận diện bài cục bộ.
  - Tiêu chí: đối chiếu các playlist được chọn trước khi xóa cùng lúc, không đụng nhạc/ảnh bìa, báo không hoàn tác, thêm XCTest; thống nhất lọc bài cục bộ trong thao tác liên quan. Chưa build/XCTest/iOS.
- [x] Củng cố màn thêm nhiều bài cục bộ vào playlist.
  - Tiêu chí: chọn/lọc local, xem trước và xác nhận, đối chiếu playlist cùng lựa chọn và thứ tự thư viện, không gỡ bài có sẵn khi chạm, thêm XCTest; chưa build/XCTest/iOS.
- [x] Port khóa kéo chỉnh thứ tự playlist theo Android và hỗ trợ hoàn tác kéo.
  - Tiêu chí: khóa mặc định lưu trên thiết bị, không kéo khi tìm, bảo vệ ở cả giao diện/lớp thao tác, hoàn tác tạm và XCTest quy tắc. Chưa build/XCTest/iOS.
- [x] Rà phát tiếp/thêm cuối hàng đợi từ nhóm local so với menu playlist Android.
  - Tiêu chí: xác minh nút đã có, áp giới hạn theo mục nguồn, tránh dùng Track cũ/ID mơ hồ, từ chối hàng đợi ID hỏng, bổ sung XCTest. Chưa build/XCTest/iOS.
- [x] Mở rộng bài đã mở khi tìm với lưu tùy chọn qua phiên.
  - Tiêu chí: mặc định RAM, xác nhận lưu/ngừng lưu, không lưu câu tìm/URL, không tự ghi đè dữ liệu hỏng hoặc xung đột, kiểm tra snapshot trước dọn, XCTest và tài liệu. Chưa build/XCTest/iOS.
- [x] Mở rộng kết quả đã mở khi tìm sang album, nghệ sĩ và playlist cục bộ.
  - Tiêu chí: chỉ ghi kết quả có từ khóa, tối đa 30 nhóm RAM tách bài, mở lại/gỡ/xóa có đối chiếu, bảo toàn khác biệt metadata thiếu và thêm XCTest; chưa build/XCTest/iOS.
- [x] Lưu tùy chọn nhóm album/nghệ sĩ/playlist đã tìm.
  - Tiêu chí: riêng với bài hát, mặc định RAM, định dạng có phiên bản/giới hạn, xác nhận bật/tắt/xóa, không tự ghi đè xung đột, thêm XCTest và tài liệu. Chưa build/XCTest/iOS.
- [x] Củng cố phân trang tìm Subsonic và quản lý kết quả tạm.
  - Tiêu chí: giới hạn số mục thô, xác thực trang/ID, dừng khi lặp, hiện số đã nạp và xóa kết quả sau xác nhận/so snapshot, bổ sung XCTest. Chưa build/XCTest/iOS hoặc thử server.
- [x] Thêm kết quả Subsonic gần đây trong phiên màn hình.
  - Tiêu chí: bài/album/nghệ sĩ tối đa 30, đúng kết nối, mở lại bằng API không autoplay, xóa khi đóng/đổi kết nối hoặc phạm vi, không lưu chủ đích câu tìm/token/URL, XCTest và tài liệu. Chưa build/XCTest/iOS/server.
- [x] Bổ sung playlist máy chủ vào danh sách gần đây trong phiên.
  - Tiêu chí: ghi khi duyệt, mở lại qua getPlaylists/getPlaylist, kiểm tra ID nếu server trả, từ chối mơ hồ/vượt giới hạn và bổ sung XCTest. Chưa build/XCTest/iOS/server.
- [x] Củng cố xem trước/hoàn tác nhóm hàng đợi chống trạng thái đổi rồi quay lại.
  - Tiêu chí: token phiên khi queue/current/shuffle đổi, kiểm tra tại lớp áp dụng và hoàn tác, không khôi phục nhầm khi ID local trùng, thêm XCTest; chưa build/XCTest/iOS.
- [x] Hiển thị ngày tạo tương đối và cập nhật nhóm ngày khi qua ngày/đổi múi giờ trong màn nhạc mới thêm.
  - Phân biệt ngày thiếu/tương lai và ngày tạo với ngày nhập; kiểm tra mỗi phút hoặc khi app hoạt động lại, thêm XCTest ngày/DST/múi giờ. Chưa build/XCTest/iOS.
- [x] Bổ sung tổng thời lượng theo yêu cầu cho nhạc mới thêm.
  - Dựa theo thống kê của màn Android, tính tối đa 1.000 kết quả đang lọc, báo tiến độ/bài không đọc được, cho hủy, phân biệt thiếu dữ liệu với tổng dưới một giây; thêm XCTest logic. Chưa build/chạy XCTest hoặc thử thiết bị.
- [x] Xếp thứ tự các nhóm chữ theo hệ chữ và hàng kana/Hangul tham khảo Android.
  - Cung cấp thứ tự dự phòng cho nhãn chưa biết; thêm XCTest thứ tự và tính bắc cầu. Chưa build/XCTest/iOS.
- [x] Thêm nhóm Hán tự theo phiên âm Foundation ước lượng, tách tên có kana.
  - Có nhóm dự phòng và cache RAM giới hạn, thêm XCTest; phiên âm/thứ tự không đảm bảo trùng ICU Android. Chưa build/XCTest/iOS hoặc đo hiệu năng.
- [x] Mở rộng nhóm chữ Nhật/Hàn và thao tác từng bài trong danh sách chữ và nhạc mới thêm.
  - Kana theo hàng, Hangul theo phụ âm đầu, thao tác yêu thích và đưa hàng đợi đối chiếu ID/URL, báo thất bại; thêm XCTest phân nhóm. Còn thiếu độ tương đương phiên âm và thứ tự đa hệ chữ Android, chưa build/XCTest/iOS.
- [x] Thêm duyệt bài cục bộ theo chữ đầu tên, tham khảo LibrarySongsScreen Android.
  - Có tìm/lọc, nhảy nhóm, phát nhóm/toàn bộ, tạo playlist cố định và tổng thời lượng theo yêu cầu; loại ID mơ hồ. Chỉ mục đơn giản chưa hỗ trợ đầy đủ cách chia đa ngôn ngữ Android; thêm XCTest quy tắc nhưng chưa build/XCTest/iOS.
- [ ] Đánh giá và port tiếp chức năng Android gốc theo từng nhóm iOS khả thi.
  - Tiêu chí: đối chiếu nguồn gốc, triển khai và kiểm thử từng nhóm; không thay UI/player do người dùng tự thiết kế.
- [ ] Kiểm thử trên thiết bị: audio nền, Files/iCloud, AirPlay, Keychain, Subsonic/WebDAV và cài đặt ký.
  - Tiêu chí: có kết quả cụ thể từ thiết bị/máy chủ, sửa các lỗi được phát hiện; không coi simulator hoặc phân tích cú pháp là đủ.

- [x] Chặng 1: kiểm kê phạm vi, tạo checklist 15 chặng, củng cố và kiểm thử preflight, tích hợp CI. Xcode/iOS chưa chạy.
- [ ] Chặng 2: chuẩn bị và xác minh XcodeGen/build/XCTest simulator, tiếp tục các việc không bị chặn song song; xem `../CHECKLIST.md`.

- [x] Chặng 2 (phần chuẩn bị): kiểm tra cấu trúc YAML project, target/scheme và workflow thủ công, thêm kiểm thử tự động; không phải build iOS.

- [x] Viết bảo vệ descriptor nguồn nhập và thêm 2 XCTest thay nguồn trước khi mở (chưa chạy XCTest/iOS).
- [ ] Thử Files/iCloud và các filesystem/provider thực tế; xác nhận O_NOFOLLOW/O_NONBLOCK/fstat tương thích và xử lý lỗi có ích.

- [x] Viết đối chiếu device/inode cho snapshot tệp nhập tạm trước khi dọn và bổ sung 2 ca XCTest; chưa chạy trên iOS.
- [ ] Kiểm thử dọn tệp tạm với filesystem iOS và thiết bị thật; từ chối khi không lấy đủ định danh, không bảo đảm xóa nguyên tử.

- [x] Viết màn kỹ thuật lượt ghi nghe gần nhất theo ngày và quy tắc nhóm/tìm/phát cục bộ; thêm 5 XCTest. Không phải lịch sử sự kiện Android; chưa build/chạy iOS.
- [x] Đối chiếu sự kiện Android; viết lưu từng lượt cục bộ tùy chọn, mặc định tắt, 1.000 lượt, UI tạm và 6 XCTest chưa chạy.
- [ ] Kiểm thử iOS và đánh giá ngưỡng Android có thể cấu hình, thời lượng từng lượt, lịch sử nguồn máy chủ, sao lưu/khôi phục và xung đột trước khi tuyên bố tương đương.

- [x] Viết xóa một/nhiều sự kiện lịch sử, xác nhận và đối chiếu snapshot; thêm 4 XCTest chưa chạy. Không thay đổi thống kê hoặc nhạc, không hoàn tác.

- [x] Viết nhóm lịch sử theo ngày, lọc theo ngày và xuất CSV ảnh chụp sau xác nhận; thêm 7 XCTest. Chưa build/chạy iOS; không phải backup hay lịch sử Android đầy đủ.
- [ ] Kiểm tra lịch sử theo múi giờ/ngày, VoiceOver, CSV và Files trên thiết bị, cùng các giới hạn quyền riêng tư.

- [x] Viết fail-closed khi không xác định loại ứng viên audio, giữ danh sách cũ khi lỗi và nút làm mới thủ công chặn lúc nhập/tải; 5 XCTest chưa chạy.
- [ ] Kiểm tra quét thật trên iOS, Files/thiết bị, xử lý thư viện lớn và trạng thái danh sách cũ khi filesystem đổi đồng thời.

- [x] Viết tra cứu ID thận trọng cho gần đây/nghe nhiều/báo cáo, chặn queue lỗi trong các thao tác lô; thêm 5 XCTest chưa chạy.
- [ ] Rà các luồng tạo/phát từ danh sách khác và các mã nguồn còn lại để đối chiếu ID trùng; kiểm thử trên iOS trước khi khẳng định an toàn.

- [x] Rà cấu hình tĩnh Chặng 2, bổ sung kiểm tra cú pháp Bash workflow và unit test; không phải build.
- [ ] Cần macOS/Xcode hoặc kết quả hai workflow GitHub, cùng UI/icon cuối, để hoàn tất Chặng 2; chờ kết quả thực tế, không đánh dấu xong.

- [x] Quyết định thử workflow thủ công sớm với UI tạm theo lựa chọn người dùng; chưa có run, không đánh dấu build thành công.
- [ ] Sau khi nhận log GitHub, sửa lỗi build/test và chạy lại; kiểm tra lần cuối sau khi UI và icon hoàn thành.

- [x] Tích hợp bản bàn giao vào cây làm việc Onye, kiểm tra checksum và đối chiếu patch trước khi sửa.
- [x] Thêm manifest API, mô tả quyền mạng, hướng iPad và kiểm tra cấu trúc IPA bằng dữ liệu giả lập.
- [ ] Xác minh trên Xcode: manifest nằm trong app, báo cáo quyền riêng tư, lời nhắc mạng nội bộ, xoay iPad và IPA thật.

- [x] Viết `LocalTrackIndex`, áp dụng vào phát nhóm, phiên, dấu, tìm kiếm gần đây, playlist và thêm 6 XCTest trong `LocalTrackIndexTests.swift` (chưa chạy).
- [ ] Kiểm thử trên iOS: làm mới giữa xem trước và xác nhận phiên, mở từ danh sách cũ, kéo playlist khi có ID trùng. Rà thêm luồng metadata, gộp playlist và thao tác tệp; không dùng nhạc thật để thử xóa.

- [x] Port phần duyệt playlist theo thứ tự tạm, tùy chọn đảo và chặn kéo khi không ở thứ tự lưu; thêm XCTest. Không làm thay đổi thứ tự playlist đã lưu; khác ngày thêm và tổng thời gian nghe Android.
- [ ] Kiểm tra trên iOS: thao tác kéo, tìm, phát, xóa khi đang sắp xếp tạm; đối chiếu thêm sắp xếp theo tổng thời gian nghe và MixIt Android.

- [x] Ghi nhớ thứ tự xem playlist trên thiết bị; thêm lọc nhóm ngày và phát/thêm hàng đợi theo nhóm nhạc mới; có XCTest, cần thử iPhone và đối chiếu dữ liệu ngày nhập Android.

- [x] Viết tổng thời lượng playlist theo ảnh chụp AVFoundation, tùy chọn tính/hủy, giới hạn 1.000 tệp và phân biệt tệp thiếu/trùng/không đọc được; bổ sung XCTest. Cần thử nhiều định dạng và hủy trên thiết bị.

- [x] Viết bảng nghe nhiều theo thời gian dựa trên sự kiện cục bộ tùy chọn, tìm/phát/thêm hàng đợi và XCTest; có thể xếp theo thời gian ước tính của các lượt mới; chưa tương đương dữ liệu Android. Cần kiểm thử trên thiết bị.

- [x] Viết thời gian nghe ước tính tùy chọn cho sự kiện cục bộ mới, cập nhật theo lô và khi kết thúc/tạm dừng, sắp bảng nghe nhiều theo thời gian; giữ lịch sử cũ không có thời lượng và thêm XCTest. Cần kiểm thử thực tế nền, tua, gián đoạn, tua lặp, tắt/xóa lịch sử và so sánh Android.

- [x] Port chế độ xem playlist theo thời gian nghe ước tính từ sự kiện cục bộ còn lưu, có đảo chiều và phân biệt chưa có thời gian; bổ sung XCTest. Cần thử thiết bị và tiếp tục đối chiếu tổng thời gian Android.
