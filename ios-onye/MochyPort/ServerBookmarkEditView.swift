import SwiftUI

struct ServerBookmarkEditView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: SubsonicSearchModel
    let original: ServerBookmarkDeleteDraft
    @State private var seconds: String
    @State private var comment: String
    @State private var pending: ServerBookmarkEditRequest?
    @State private var message: String?
    @State private var closeAfterMessage = false

    init(model: SubsonicSearchModel, original: ServerBookmarkDeleteDraft) {
        self.model = model
        self.original = original
        _seconds = State(initialValue: ServerBookmarkEditPolicy.displaySeconds(original.milliseconds))
        _comment = State(initialValue: original.comment ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Vị trí và ghi chú") {
                    Text(String(original.title.prefix(200)))
                    TextField("Vị trí (giây)", text: $seconds).keyboardType(.decimalPad).disabled(model.isLoading)
                    TextField("Ghi chú (có thể để trống)", text: $comment).disabled(model.isLoading)
                    Text("Nhập 0–604.800 giây, tối đa 3 chữ số thập phân; dùng dấu chấm hoặc phẩy. Ghi chú tối đa 300 ký tự và 1.000 byte, không xuống dòng. Ghi chú rỗng được gửi rỗng; máy chủ quyết định cách xử lý.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Xem trước thay đổi") {
                        guard let milliseconds = ServerBookmarkEditPolicy.milliseconds(from: seconds), ServerBookmarkEditPolicy.validComment(comment) else {
                            message = "Vị trí hoặc ghi chú không hợp lệ; chưa gửi."; return
                        }
                        pending = ServerBookmarkEditRequest(original: original, milliseconds: milliseconds, comment: comment)
                    }.disabled(model.isLoading)
                }
                Section {
                    Text("Onye sẽ đọc lại dấu và so sánh vị trí, thời điểm sửa và ghi chú trước khi ghi. Máy chủ hoặc thiết bị khác vẫn có thể thay đổi giữa lúc kiểm tra và lúc ghi; không có hoàn tác. Ghi chú được gửi trong URL HTTPS và có thể xuất hiện trong log máy chủ hoặc proxy; không nhập thông tin nhạy cảm.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Sửa dấu máy chủ")
            .toolbar { Button("Đóng") { dismiss() }.disabled(model.isLoading) }
            .interactiveDismissDisabled(model.isLoading)
            .confirmationDialog("Thay dấu trên máy chủ?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
                if let request = pending {
                    Button("Cập nhật dấu", role: .destructive) {
                        pending = nil
                        Task {
                            let outcome = await model.updateServerBookmark(request)
                            switch outcome {
                            case .updated: message = "Máy chủ báo đã cập nhật. Hãy tải lại danh sách để kiểm tra."; closeAfterMessage = true
                            case .stale: message = "Dấu đã đổi, bị trùng hoặc không còn trong danh sách; chưa gửi thay đổi. Hãy tải lại."; closeAfterMessage = true
                            case .checkFailed: message = "Không kiểm tra được dấu; chưa gửi thay đổi."
                            case .requestTooLong: message = "Yêu cầu quá dài; chưa gửi thay đổi."
                            case .uncertain: message = "Không xác nhận được kết quả; máy chủ có thể đã ghi. Hãy tải lại trước khi thử lại."; closeAfterMessage = true
                            }
                        }
                    }
                }
                Button("Hủy", role: .cancel) { pending = nil }
            } message: {
                if let request = pending {
                    Text("Ghi vị trí \(ServerBookmarkEditPolicy.displaySeconds(request.milliseconds)) giây và \(request.comment.isEmpty ? "ghi chú rỗng" : "ghi chú mới"). Ghi đè dấu trên máy chủ, không thay dấu cục bộ.")
                }
            }
            .alert("Dấu máy chủ", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng") { message = nil; if closeAfterMessage { dismiss() } }
            } message: { Text(message ?? "") }
        }
    }
}
