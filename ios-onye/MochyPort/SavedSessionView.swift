import SwiftUI

struct SavedSessionView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var confirmRestore = false
    @State private var expectedSession: Data?
    @State private var expectedQueue: [String]?
    @State private var expectedFile: AudioDeletionSnapshot?
    @State private var confirmClear = false
    @State private var expectedClear: NSObject?
    @State private var message: String?
    @State private var refresh = false
    @State private var showNamedSessions = false

    var body: some View {
        let _ = refresh
        let preview = library.savedSessionPreview()
        NavigationStack {
            Form {
                Section("Phiên đặt tên") {
                    Button("Quản lý phiên đặt tên") { showNamedSessions = true }
                    Text("Lưu tối đa 20 bản chụp hàng đợi cục bộ độc lập với phiên tự động.").font(.footnote).foregroundStyle(.secondary)
                }
                Section("Phiên cục bộ đã lưu") {
                    if let preview = preview {
                        Text("Bài hiện tại: \(preview.currentID)")
                        Text("\(preview.queueIDs.count) bài có thể khôi phục · \(preview.missingCount) mục thiếu hoặc trùng định danh · \(preview.duplicateCount) mục trùng · \(preview.droppedForLimit) mục vượt giới hạn.")
                        Text("Vị trí lưu: \(Int(preview.position)) giây · Ngẫu nhiên: \(preview.shuffle ? "bật" : "tắt") · Chế độ lặp: \(preview.repeatMode).")
                        Button("Khôi phục phiên") {
                            expectedSession = library.savedSessionToken()
                            expectedQueue = preview.queueIDs
                            expectedFile = library.localFileSnapshot(id: preview.currentID)
                            if expectedSession != nil && expectedFile != nil { confirmRestore = true }
                            else { message = "Không thể kiểm tra phiên hoặc tệp hiện tại, hoặc đang nhập/tải." }
                        }
                    } else if library.hasSavedSession {
                        Text("Không thể khôi phục: dữ liệu không hợp lệ hoặc bài hiện tại bị thiếu hay trùng định danh. Hãy kiểm tra thư viện.")
                    } else { Text("Không có phiên cục bộ được lưu.") }
                    Text("Phiên cục bộ được ghi tự động khi phát và cập nhật; phát bài máy chủ sẽ xóa phiên cục bộ đã lưu. Không lưu URL, token hoặc hàng đợi máy chủ. Phiên có thể bị rút gọn nếu vượt giới hạn; xem trước dựa trên thư viện đang tải, chỉ kiểm tra lại bài hiện tại khi khôi phục.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Kiểm tra lại") { refresh.toggle() }
                    Button("Xóa phiên đã lưu", role: .destructive) {
                        expectedClear = library.savedSessionRemovalToken()
                        if expectedClear != nil { confirmClear = true }
                        else { message = "Phiên đã thay đổi hoặc không thể kiểm tra. Hãy thử lại." }
                    }.disabled(!library.hasSavedSession)
                }
            }
            .navigationTitle("Phiên phát")
            .sheet(isPresented: $showNamedSessions) { NamedPlaybackSessionsView().environmentObject(library) }
            .toolbar { Button("Đóng") { dismiss() } }
            .confirmationDialog("Khôi phục phiên?", isPresented: $confirmRestore, titleVisibility: .visible) {
                Button("Dừng bài hiện tại và khôi phục", role: .destructive) {
                    if let expected = expectedSession, let queue = expectedQueue, let file = expectedFile, library.restoreSession(expected: expected, expectedQueue: queue, expectedFile: file) { message = "Đã yêu cầu mở phiên ở trạng thái tạm dừng. Vị trí đang được khôi phục và có thể không chính xác; nhấn phát để tiếp tục." }
                    else { message = "Phiên đã thay đổi hoặc bài hiện tại không còn; không khôi phục." }
                    expectedQueue = nil
                    expectedSession = nil
                    expectedFile = nil
                    refresh.toggle()
                }
                Button("Hủy", role: .cancel) { expectedSession = nil; expectedQueue = nil; expectedFile = nil }
            } message: { Text("Thay hàng đợi, dừng bài hiện tại và mở phiên cục bộ ở trạng thái tạm dừng. Không xóa tệp hoặc playlist. Tệp hiện tại được so lại sau khi mở xác nhận, nhưng tên tệp không chứng minh nội dung giống lúc lưu phiên.") }
            .confirmationDialog("Xóa phiên đã lưu?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Xóa phiên", role: .destructive) {
                    if let expected = expectedClear, library.clearSavedSession(expected: expected) { message = "Đã xóa phiên đã xác nhận." }
                    else { message = "Phiên đã thay đổi sau khi xác nhận; chưa xóa. Hãy kiểm tra lại." }
                    expectedClear = nil
                    refresh.toggle()
                }
                Button("Hủy", role: .cancel) { expectedClear = nil }
            } message: { Text("Chỉ xóa dữ liệu phiên lưu; không dừng phát, không xóa nhạc. Phiên có thể được ghi lại khi tiếp tục phát; nếu phiên đã đổi trước khi xác nhận, cần kiểm tra lại.") }
            .alert("Phiên phát", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}
