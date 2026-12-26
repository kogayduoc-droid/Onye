# Thiết kế UI Mochy iOS — Liquid Glass & Multi-Style Now Playing

> Copy toàn bộ nội dung file này dán vào phiên chat đang port code để AI dựng đúng giao diện bằng SwiftUI.

## 1. Tinh thần thiết kế
- **Giữ trọn chất Mochy Music:** Nền tối sâu (`#07070C`) có ánh sáng ambient đổi màu động theo bìa bài hát; giữ các tính năng nhận diện của Mochy như **Hero Carousel** (Nghe lại nhiều nhất, **Mochy Gacha** quay bài ngẫu nhiên, Crossmix), badge chất lượng (`FLAC`, `OPUS`, `AAC`), và **Chọn kiểu trình phát**.
- **Chuẩn iOS hiện đại (Liquid Glass):** Font SF Pro, hoạt ảnh lò xo mượt (`.spring(response: 0.38, dampingFraction: 0.78)`), hỗ trợ cả **Dark Mode** và **Light Mode**.

## 2. Thanh điều hướng Liquid Glass & Mini Player nổi
- **Mini Player kính nổi (phía trên thanh tab, cách 10pt):**
  - Hình viên thuốc (`Capsule`), cao `60pt`, kính mờ phản sáng viền trên; gồm bìa nhạc `44pt`, tên bài + nghệ sĩ, nút Play/Pause, Next, và thanh tiến độ siêu mảnh ở mép dưới.
  - Chạm để mở màn hình Đang phát; vuốt ngang để chuyển bài.
- **Thanh điều hướng Liquid Glass (hỗ trợ 2 kiểu trong Cài đặt):**
  - **Kiểu mặc định (iOS 26):** 1 viên kính dài chứa 3 tab (`Trang chủ`, `Thư viện`, `Hồ sơ`) với thấu kính trượt mượt (`matchedGeometryEffect`) + **1 nút kính tròn tách rời bên phải** cho `Tìm kiếm`.
  - **Kiểu tùy chọn:** 4 tab gộp trong 1 thanh kính dài.
- **Kỹ thuật SwiftUI:** Dùng `.glassEffect(.regular.interactive(), in: .capsule)` (iOS 26+) và fallback `.ultraThinMaterial` + viền gradient phản sáng cho iOS 17–18.

## 3. Màn hình Đang phát (`NowPlayingSheet`) — 4 Phong cách chuyển đổi ngay lập tức
Mép trên cùng gồm nút thu gọn (`chevron.down`) và thanh viên thuốc chia đều 4 nút vừa khít chiều ngang iPhone (**không bị cắt chữ**): `Đĩa cong` • `Lời Glow` • `Tràn viền` • `Equalizer`.

1. **Đĩa cong (`ArcVinylPlayer`):**
   - Đĩa tròn xoay cỡ lớn (`460pt`) ló từ mép trên màn hình xuống, viền đen bóng.
   - **Thanh tua cung tròn (Curved Arc Seek Bar)** uốn cong ôm theo đường viền dưới của đĩa (`Path` / `QuadCurve` với chấm sáng trượt dọc cung tròn và 2 mốc thời gian nghiêng nhẹ 2 bên).
   - **Bố cục 3 cột phía dưới:**
     - *Cột trái dọc:* 4 icon xếp dọc — Bật/tắt lời bài hát Glow (khi bật, đĩa thu mờ lại để nhường chỗ cho lời Glow ở giữa), Hàng chờ, Ngẫu nhiên, Lặp lại.
     - *Cột giữa:* Tên nghệ sĩ + Tên bài in hoa đậm, viên kính nhỏ gồm `Tim (♡)` & `Tai nghe (Audio Lab)`, và cụm nút điều khiển kính bo tròn có nút Play/Pause hình squircle nổi bật.
     - *Cột phải dọc:* **Thanh âm lượng dọc (`+` / `−`)** phát sáng.
2. **Lời bài hát phát sáng (`GlowLyricsPlayer`):**
   - Nền chuyển sắc đậm theo màu bìa bài hát; header nhỏ gọn ở trên cùng (bìa vuông `46pt` + tên bài + nghệ sĩ + badge `FLAC`).
   - Lời đồng bộ chữ lớn in đậm: **câu đang hát phát sáng trắng rực (glow bloom)**, các câu lân cận mờ nhẹ (`blur` + `opacity`), chạm vào câu bất kỳ để tua tới đoạn đó.
   - Phía dưới: thanh tua, cụm điều khiển thoáng, thanh âm lượng ngang, và 3 icon đáy (Lời, Tai nghe, Hàng chờ).
3. **Tràn viền (`CinematicPlayer`):**
   - **Băng chuyền ảnh bìa kích thước vuông chuẩn (`268×268pt`):** Bìa bài hiện tại nằm giữa; **2 bìa bài trước và bài sau giữ đúng kích thước vuông lớn (`264×264pt`) và ẩn tự nhiên ra ngoài 2 mép trái/phải màn hình** (chỉ ló một phần cạnh bìa kèm làm mờ mép, **tuyệt đối không thu hẹp hay bóp dẹt thành thanh dọc**). Hỗ trợ vuốt ngang hoặc chạm mép bìa 2 bên để chuyển bài.
   - **Tích hợp Lời bài hát đồng bộ ngay trong Tràn viền:** Có khung hiển thị nhanh 2 dòng lời (câu đang hát phát sáng + câu sắp tới) ngay dưới ảnh bìa; chạm vào khung lời hoặc bấm nút `Lời bài hát` ở đáy sẽ mở rộng toàn bộ lời đồng bộ phát sáng ngay tại chỗ.
   - Đáy màn hình gồm 2 viên thuốc: `Lời bài hát` và `Danh sách phát ^` (bấm mở ngăn kéo hàng chờ trượt từ dưới lên).
4. **Equalizer & Audio Lab (`AudioLabPlayer`):**
   - Bảng Equalizer 5 cần dọc (`60Hz`, `150Hz`, `400Hz`, `1kHz`, `2.4kHz`) với thang `+4dB` đến `-4dB`, thanh màu chuyển sắc xanh ngọc → vàng → cam và nút tròn phát sáng kéo trực tiếp.
   - 3 nút hiệu ứng (`3D Room`, `8D Audio`, `Crossmix`) + danh sách preset (`Cài đặt của tôi`, `Mặc định`, `Club Music`, `Acoustic & Vocal`, `Đêm khuya`).

## 4. Lệnh copy–paste cho phiên chat code của bạn
> *"Hãy áp dụng bộ thiết kế UI trong tài liệu trên vào app Mochy iOS bằng SwiftUI. Phần màn hình chính giữ 4 tab với thanh điều hướng Liquid Glass chuẩn iOS 26 (có fallback `.ultraThinMaterial` cho iOS 17–18) và Mini Player nổi. Phần màn hình Đang phát (`NowPlayingSheet`) hỗ trợ 4 phong cách chia đều vừa khít trên thanh trên cùng (không dùng Pop): (1) Đĩa cong Arc có thanh tua cong + cột icon trái + thanh âm lượng dọc phải + nút bật lời Glow, (2) Lời Glow toàn màn hình, (3) Tràn viền với 2 bìa bài trước/sau giữ nguyên cỡ vuông ẩn ra hai mép màn hình (không bóp nhỏ) + khung lời đồng bộ có thể mở rộng + ngăn kéo Danh sách phát, và (4) Equalizer 5 cần dọc Audio Lab."*
