# Onye iOS

Onye là ứng dụng nghe nhạc iOS native đang phát triển, được port từ [Mochy Music](https://github.com/realidkroo/Mochy-Music). Ứng dụng hỗ trợ thư viện nhạc, playlist và phát nhạc; một số tính năng vẫn đang hoàn thiện.

## Yêu cầu

- iOS 16 trở lên
- macOS, Xcode và XcodeGen để build

## Build

```sh
cd ios-onye
xcodegen generate
open Onye.xcodeproj
```

Chọn scheme **Onye** để chạy trên Simulator. Để cài trên iPhone, cần cấu hình ký ứng dụng phù hợp.

## Giấy phép

[GPL-3.0](LICENSE)
