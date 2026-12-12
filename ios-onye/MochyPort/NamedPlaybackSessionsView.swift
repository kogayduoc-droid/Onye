import SwiftUI

struct NamedSessionRestoreDraft {
    let session: NamedPlaybackSession
    let queue: [String]
    let missingCount: Int
    let file: AudioDeletionSnapshot
}

struct NamedPlaybackSessionsView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var pendingCapture: NamedSessionCapture?
    @State private var pendingRestore: NamedSessionRestoreDraft?
    @State private var pendingDelete: NamedPlaybackSession?
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Lưu phiên hiện tại") {
                    Text("Lưu bài cục bộ đang phát, vị trí tại lúc chọn lưu, thứ tự hàng đợi cục bộ, ngẫu nhiên và chế độ lặp. Bài server/podcast bị bỏ; không lưu URL, token hoặc thứ tự ngẫu nhiên thực tế.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Chụp phiên hiện tại") {
                        guard let capture = library.namedSessionCapture() else {
                            message = "Cần bài cục bộ còn trong thư viện, tối đa 5.000 bài cục bộ hợp lệ và không đang chờ tua. Hãy đợi tua xong rồi thử lại."; return
                        }
                        name = ""
                        pendingCapture = capture
                    }.disabled(library.namedSessions.count >= NamedPlaybackSessions.maximum)
                    Text("Tối đa 20 phiên, 5.000 bài/phiên và 4 MB tổng. Lưu với tên mới, không tự ghi đè phiên cũ; không sửa tệp nhạc.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Phiên đặt tên") {
                    if library.namedSessions.isEmpty { Text("Chưa có phiên đặt tên.").foregroundStyle(.secondary) }
                    ForEach(library.namedSessions) { session in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(session.name).font(.headline)
                            Text(Date(timeIntervalSince1970: session.savedAt).formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                            Text("Bài: \(session.snapshot.currentID) · \(session.snapshot.queueIDs.count) mục · \(Int(session.snapshot.position)) giây")
                                .font(.caption).foregroundStyle(.secondary)
                            if let preview = library.namedSessionPreview(session) {
                                Text("Hiện có \(preview.queueIDs.count) bài · \(preview.missingCount) mục thiếu hoặc trùng định danh").font(.caption).foregroundStyle(.secondary)
                                Button("Xem trước khôi phục") {
                                    if let file = library.localFileSnapshot(id: session.snapshot.currentID) {
                                        pendingRestore = NamedSessionRestoreDraft(session: session, queue: preview.queueIDs, missingCount: preview.missingCount, file: file)
                                    } else { message = "Không thể kiểm tra tệp hiện tại hoặc đang nhập/tải." }
                                }
                            } else {
                                Text("Không thể mở: bài hiện tại của phiên bị thiếu hoặc trùng định danh.").font(.caption).foregroundStyle(.secondary)
                            }
                            Button("Xóa phiên này", role: .destructive) { pendingDelete = session }
                        }
                    }
                }
            }
            .navigationTitle("Phiên đặt tên")
            .toolbar { Button("Đóng") { dismiss() } }
            .alert("Lưu phiên", isPresented: Binding(get: { pendingCapture != nil }, set: { if !$0 { pendingCapture = nil } })) {
                TextField("Tên phiên", text: $name)
                Button("Lưu") {
                    if let capture = pendingCapture, library.saveNamedSession(capture, name: name) { message = "Đã lưu bản chụp phiên." }
                    else { message = "Không lưu được: tên, giới hạn hoặc hàng đợi/thiết lập đã đổi. Hãy chụp lại." }
                    pendingCapture = nil
                }
                Button("Hủy", role: .cancel) { pendingCapture = nil }
            } message: {
                if let capture = pendingCapture {
                    Text("Chụp \(capture.snapshot.queueIDs.count) bài, tại \(Int(capture.snapshot.position)) giây; bỏ \(capture.skippedRemote) mục máy chủ/podcast, \(capture.skippedUnavailable) mục không có và \(capture.skippedDuplicates) mục trùng. Tên tối đa 120 ký tự.")
                }
            }
            .confirmationDialog("Khôi phục phiên đặt tên?", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }), titleVisibility: .visible) {
                if let draft = pendingRestore {
                    Button("Dừng và mở phiên", role: .destructive) {
                        if library.restoreNamedSession(draft.session, expectedQueue: draft.queue, expectedFile: draft.file) {
                            message = "Đã yêu cầu mở phiên tạm dừng. Vị trí tua có thể xấp xỉ hoặc thất bại."
                        } else { message = "Phiên hoặc các tệp khả dụng đã thay đổi; chưa khôi phục." }
                        pendingRestore = nil
                    }
                }
                Button("Hủy", role: .cancel) { pendingRestore = nil }
            } message: {
                if let draft = pendingRestore { Text("Thay hàng đợi hiện tại bằng \(draft.queue.count) bài còn có; bỏ \(draft.missingCount) mục thiếu hoặc trùng định danh. Mở tạm dừng, tái tạo lịch sử trộn từ đầu; không sửa playlist hoặc tệp. Kiểm tra lại tệp hiện tại sau khi mở xác nhận, không chứng minh đây là bản thu lúc lưu phiên.") }
            }
            .confirmationDialog("Xóa phiên đặt tên?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
                if let record = pendingDelete {
                    Button("Xóa phiên", role: .destructive) {
                        message = library.deleteNamedSession(record) ? "Đã xóa phiên; không xóa nhạc." : "Phiên đã đổi hoặc không thể lưu."
                        pendingDelete = nil
                    }
                }
                Button("Hủy", role: .cancel) { pendingDelete = nil }
            } message: { Text("Chỉ xóa bản chụp; không dừng phát hoặc xóa tệp. Không thể hoàn tác ngoài bản sao lưu.") }
            .alert("Phiên đặt tên", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}
