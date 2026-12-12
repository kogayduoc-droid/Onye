import SwiftUI

struct LocalBookmarkEditDraft: Identifiable {
    let id: String
    let original: Double
}

struct LocalBookmarkEditView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let draft: LocalBookmarkEditDraft
    @State private var seconds: String
    @State private var pending: Double?
    @State private var message: String?
    @State private var finished = false

    init(draft: LocalBookmarkEditDraft) {
        self.draft = draft
        // Chỉ trường nhập làm tròn; giá trị gốc dùng kiểm tra xung đột vẫn nguyên vẹn.
        _seconds = State(initialValue: String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), draft.original))
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("Sửa dấu cục bộ") {
                    Text(draft.id).textSelection(.enabled)
                    TextField("Vị trí bằng giây", text: $seconds).keyboardType(.decimalPad).disabled(finished)
                    Text("Nhập 0–604.800 giây, tối đa 3 chữ số thập phân, dấu chấm hoặc phẩy. Vị trí có thể vượt thời lượng tệp vì Onye không xác minh thời lượng ở màn này; tua có thể thất bại hoặc không chính xác.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Xem trước") {
                        guard let milliseconds = ServerBookmarkEditPolicy.milliseconds(from: seconds) else { message = "Vị trí không hợp lệ."; return }
                        pending = Double(milliseconds) / 1_000
                    }.disabled(finished)
                    Text("Chỉ thay dấu cục bộ, không tua hay sửa tệp; dấu máy chủ không thay đổi. Kiểm tra giá trị hiện tại trước khi ghi; không phát hiện dấu đã đổi rồi trở lại cùng giá trị.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Sửa dấu vị trí")
            .toolbar { Button("Đóng") { dismiss() } }
            .confirmationDialog("Đổi vị trí dấu?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
                if let value = pending {
                    Button("Lưu vị trí") {
                        switch library.editLocalBookmark(id: draft.id, original: draft.original, seconds: value) {
                        case .saved: finished = true; message = "Đã lưu. Có thể hoàn tác lần sửa gần nhất trong danh sách dấu."
                        case .unchanged: message = "Vị trí không thay đổi."
                        case .stale: finished = true; message = "Dấu đã thay đổi hoặc bị xóa; chưa ghi đè."
                        case .invalid: message = "Vị trí không hợp lệ."
                        case .encodingFailed: message = "Không thể lưu dữ liệu."
                        }
                        pending = nil
                    }
                }
                Button("Hủy", role: .cancel) { pending = nil }
            } message: { if let value = pending { Text("Đổi dấu của ‘\(draft.id)’ thành \(value) giây. Thời lượng tệp chưa được kiểm tra.") } }
            .alert("Dấu vị trí", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng") { message = nil; if finished { dismiss() } }
            } message: { Text(message ?? "") }
        }
    }
}
