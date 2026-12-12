import SwiftUI
import UniformTypeIdentifiers

/// Ngăn khởi tạo thư viện khi phát hiện lưu trữ sai kiểu; không đảm bảo phát hiện mọi hỏng hóc.
struct StorageGateView: View {
    @State private var problems = BackupStorageAudit.problems(defaults: UserDefaults.standard)
    @State private var bypass = false
    @State private var confirmBypass = false
    @State private var confirmClear = false
    @State private var exporting = false
    @State private var document = RawStorageArchiveDocument(data: Data())
    @State private var pendingSnapshot: NSDictionary?
    @State private var pendingKeys: Set<String> = []
    @State private var savedSnapshot: NSDictionary?
    @State private var savedKeys: Set<String> = []
    @State private var message: String?

    var body: some View {
        Group {
            if problems.isEmpty || bypass {
                OnyeLiveRoot()
            } else {
                NavigationStack {
                    List {
                        Section("Phát hiện dữ liệu không hợp lệ") {
                            Text("Onye chưa mở thư viện để giảm nguy cơ ghi đè dữ liệu đang lỗi. Nhóm bị ảnh hưởng: " + problems.joined(separator: ", ") + ".")
                            Text("Không xóa hay sửa tự động. Trước tiên hãy xuất dữ liệu thô không mã hóa và lưu ở nơi an toàn. Không bao gồm tệp âm thanh và không thể khôi phục trực tiếp trong app.")
                                .font(.footnote).foregroundStyle(.secondary)
                            Button("Xuất dữ liệu thô để giữ lại") { prepareRawExport() }
                            Button("Kiểm tra lại") { refresh() }
                        }
                        Section("Xử lý sau khi đã lưu dữ liệu thô") {
                            Text("Dọn chỉ xóa các khóa đang được báo hỏng; dữ liệu trong những khóa đó sẽ biến mất khỏi app. Tệp nhạc và khóa hợp lệ không bị chủ động xóa. Việc phân tích/khôi phục tệp thô cần công cụ khác.")
                                .font(.footnote).foregroundStyle(.secondary)
                            Button("Dọn các khóa lỗi và mở app", role: .destructive) { confirmClear = true }
                                .disabled(savedSnapshot == nil || savedKeys.isEmpty)
                        }
                        Section("Nếu không thể xuất") {
                            Text("Có thể mở app bất chấp cảnh báo, nhưng thao tác hoặc phát nhạc có thể ghi đè dữ liệu lỗi vĩnh viễn. Chỉ dùng khi đã hiểu rủi ro.")
                                .font(.footnote).foregroundStyle(.secondary)
                            Button("Mở app dù có rủi ro", role: .destructive) { confirmBypass = true }
                        }
                    }
                    .navigationTitle("Bảo vệ dữ liệu")
                    .fileExporter(isPresented: $exporting, document: document, contentType: .binaryPropertyList, defaultFilename: "onye-du-lieu-tho.plist") { result in
                        if case .success = result, let snapshot = pendingSnapshot,
                           StorageRecovery.matches(defaults: UserDefaults.standard, expectedSnapshot: snapshot, expectedKeys: pendingKeys) {
                            savedSnapshot = snapshot; savedKeys = pendingKeys
                            message = "Đã xuất tệp thô. Hãy cất giữ tệp; chỉ dọn nếu chấp nhận mất các khóa bị lỗi trong app."
                        } else {
                            savedSnapshot = nil; savedKeys = []
                            message = "Chưa xác nhận được bản xuất hoặc dữ liệu đã thay đổi. Hãy kiểm tra và xuất lại."
                        }
                        pendingSnapshot = nil; pendingKeys = []
                    }
                    .confirmationDialog("Dọn các khóa lỗi?", isPresented: $confirmClear, titleVisibility: .visible) {
                        Button("Xóa khóa lỗi và tiếp tục", role: .destructive) {
                            guard let snapshot = savedSnapshot, StorageRecovery.clearFaults(defaults: UserDefaults.standard, expectedSnapshot: snapshot, expectedKeys: savedKeys) else {
                                savedSnapshot = nil; savedKeys = []; refresh()
                                message = "Dữ liệu đã thay đổi; chưa xóa. Hãy xuất lại tệp thô."
                                return
                            }
                            savedSnapshot = nil; savedKeys = []; refresh()
                        }
                        Button("Hủy", role: .cancel) { }
                    } message: { Text("Các khóa lỗi bị xóa không thể hoàn tác trong app. Chỉ tiếp tục nếu bạn đã giữ bản thô và chấp nhận điều đó.") }
                    .confirmationDialog("Bỏ qua bảo vệ?", isPresented: $confirmBypass, titleVisibility: .visible) {
                        Button("Mở dù có thể mất dữ liệu", role: .destructive) { bypass = true }
                        Button("Hủy", role: .cancel) { }
                    } message: { Text("App có thể tự động hoặc khi thao tác ghi đè dữ liệu hỏng; việc này không thể hoàn tác nếu không có bản sao.") }
                    .alert("Bảo vệ dữ liệu", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                        Button("Đóng", role: .cancel) { message = nil }
                    } message: { Text(message ?? "") }
                    .onOpenURL { _ in message = "Chưa nhận tệp khi app đang bảo vệ dữ liệu; hãy mở lại sau khi xử lý." }
                }
            }
        }
    }

    private func refresh() {
        problems = BackupStorageAudit.problems(defaults: UserDefaults.standard)
    }
    private func prepareRawExport() {
        let defaults = UserDefaults.standard
        let keys = Set(BackupStorageAudit.issues(defaults: defaults).map(\.key))
        let values = RawStorageArchive.snapshot(defaults: defaults)
        guard !keys.isEmpty else { refresh(); return }
        do {
            document = RawStorageArchiveDocument(data: try RawStorageArchive.make(snapshot: values))
            pendingSnapshot = NSDictionary(dictionary: values)
            pendingKeys = keys
            savedSnapshot = nil; savedKeys = []
            exporting = true
        } catch {
            pendingSnapshot = nil; pendingKeys = []
            message = "Không thể tạo tệp thô trong giới hạn 10 MB hoặc dữ liệu quá phức tạp. Chưa sửa hay xóa dữ liệu."
        }
    }
}
