import SwiftUI

struct BatchOverrideEditor: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let ids: [String]
    let onResult: (String) -> Void
    @State private var field = BatchOverrideField.artist
    @State private var clear = false
    @State private var text = ""
    @State private var confirming = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin tùy chỉnh") {
                    Picker("Trường", selection: $field) {
                        ForEach(BatchOverrideField.allCases) { value in Text(value.rawValue).tag(value) }
                    }
                    Toggle("Xóa tùy chỉnh của trường này", isOn: $clear)
                    if !clear {
                        TextField(field == .discNumber ? "Số đĩa 1–9999" : "Giá trị mới", text: $text)
                            .keyboardType(field == .discNumber ? .numberPad : (field.isGain || field.isPeak ? .numbersAndPunctuation : .default))
                    }
                    if field.isGain || field.isPeak {
                        Text("ReplayGain là tùy chỉnh thủ công, không tự đo âm lượng. Gain từ −60 đến +60 dB; peak lớn hơn 0 đến 100; dấu chấm thập phân. Chỉ giảm âm khi chế độ ReplayGain được bật.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Text("Áp dụng cho tối đa 1.000 bài được chọn. Trường này sẽ thay thế tùy chỉnh cũ; trường khác được giữ. Xóa tùy chỉnh sẽ dùng lại thông tin gốc của tệp. Không sửa tag hoặc tệp nhạc.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    Button("Kiểm tra và áp dụng") {
                        if !clear && !field.accepts(text) {
                            if field == .discNumber { error = "Số đĩa phải là số nguyên từ 1 đến 9999." }
                            else if field.isGain { error = "Gain phải từ −60 đến +60 dB; dùng dấu chấm thập phân." }
                            else if field.isPeak { error = "Peak phải lớn hơn 0 và không quá 100; dùng dấu chấm thập phân." }
                            else { error = "Nhập giá trị không rỗng, tối đa 300 ký tự và 2.000 byte, không chứa ký tự điều khiển." }
                            return
                        }
                        confirming = true
                    }.disabled(ids.isEmpty)
                }
            }
            .navigationTitle("Sửa nhiều bài")
            .toolbar { Button("Hủy") { dismiss() } }
            .confirmationDialog("Thay đổi thông tin tùy chỉnh?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Áp dụng cho \(ids.count) bài") {
                    let operation: BatchOverrideOperation = clear ? .clear : .set(text)
                    guard let result = library.setBatchOverrides(ids: ids, field: field, operation: operation) else {
                        error = "Không thể lưu thông tin; dữ liệu chưa thay đổi."; return
                    }
                    onResult("Đã đổi \(result.changed), không đổi \(result.unchanged), không còn trên máy \(result.unavailable), vượt giới hạn \(result.overLimit).")
                    dismiss()
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text(clear ? "Xóa tùy chỉnh \(field.rawValue.lowercased()) của các bài đã chọn." : "Thay tùy chỉnh \(field.rawValue.lowercased()) của các bài đã chọn bằng ‘\(text)’. Có thể hoàn tác lần sửa hàng loạt gần nhất trong phiên nếu dữ liệu chưa đổi tiếp.") }
            .alert("Thông tin bài", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("Đóng", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
        }
    }
}
