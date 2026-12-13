import SwiftUI

/// Ghi công hiển thị trong ứng dụng, không thay thế danh sách gốc của Mochy.
struct AboutOnyeView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Onye") {
                    Text("Onye là bản port iOS độc lập đang phát triển từ Mochy Music của realidkroo. Ứng dụng miễn phí, không khóa tính năng trả phí.")
                    Link("Mochy Music của realidkroo", destination: URL(string: "https://github.com/realidkroo/Mochy-Music")!)
                }
                Section("Ghi công") {
                    Text("Mochy Music dựa trên ViviMusic và Metrolist, cùng nhiều dự án và tác giả khác. Danh sách ghi công đầy đủ được giữ trong README gốc.")
                    Link("Xem ghi công của Mochy Music", destination: URL(string: "https://github.com/realidkroo/Mochy-Music#readme")!)
                    Link("Giấy phép GPL-3.0", destination: URL(string: "https://github.com/realidkroo/Mochy-Music/blob/main/LICENSE")!)
                }
            }
            .navigationTitle("Giới thiệu")
            .toolbar { Button("Đóng") { dismiss() } }
        }
    }
}
