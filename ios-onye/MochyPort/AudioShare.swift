import SwiftUI
import UIKit

struct AudioShareDraft: Identifiable {
    let id = UUID()
    let url: URL
}

/// Hệ thống cung cấp bản sao hoặc quyền đọc cho ứng dụng được người dùng chọn.
struct AudioShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}
