import SwiftUI
import UniformTypeIdentifiers

struct DuplicateAudioView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var scanID: UUID?
    @State private var cancellation: ImportCancellation?
    @State private var progress = ""
    @State private var report: DuplicateAudioReport?
    @State private var generatedAt: Date?
    @State private var query = ""
    @State private var exporting = false
    @State private var exportError = false
    @State private var document = ListeningReportDocument(data: Data())

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("So sánh SHA-256 các tệp cục bộ cùng dung lượng; không tự xóa hoặc sửa tệp. Khác tag/ảnh bìa vẫn tính là khác tệp dù âm thanh giống nhau.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("Mỗi lần xét tối đa 1.000 tệp đầu theo thứ tự thư viện, tối đa 500 MB/tệp và đọc tối đa 2 GB. Kết quả có thể không đầy đủ, có thể cũ nếu tệp thay đổi.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if scanID == nil {
                        Button("Quét tệp trùng nội dung") { scan() }.disabled(library.tracks.isEmpty)
                    } else {
                        ProgressView(progress.isEmpty ? "Đang chuẩn bị…" : progress)
                        Button("Dừng quét") { cancellation?.cancel(); progress = "Đang dừng…" }
                    }
                }
                if let report = report {
                    Section("Kết quả") {
                        Text("Đã xét \(report.checked) tệp; tính hash \(report.hashed); không đọc được hoặc đã thay đổi \(report.unreadable); quá lớn \(report.sizeLimitSkipped); chưa xử lý \(report.unprocessed).")
                        if report.cancelled { Text("Đã dừng; kết quả chưa đầy đủ.").foregroundStyle(.secondary) }
                        if report.groups.isEmpty { Text("Chưa tìm thấy nhóm trùng trong phần đã quét.").foregroundStyle(.secondary) }
                        if let generatedAt = generatedAt {
                            Text("Chụp lúc \(generatedAt.formatted(date: .abbreviated, time: .shortened)); tìm kiếm chỉ lọc nhóm trên màn hình, không lọc CSV.").font(.caption).foregroundStyle(.secondary)
                            Button("Xuất toàn bộ kết quả CSV") {
                                guard let data = DuplicateAudioReportExport.csv(report, generatedAt: generatedAt) else { exportError = true; return }
                                document = ListeningReportDocument(data: data)
                                exporting = true
                            }.disabled(report.groups.isEmpty)
                            Text("CSV không mã hóa, chứa tên tệp và trạng thái quét; chỉ chia sẻ với người tin cậy.").font(.caption).foregroundStyle(.secondary)
                        }
                        Text("Trùng hash là dấu hiệu rất mạnh, không phải bảo đảm tuyệt đối; hãy kiểm tra lại trước khi tự xóa. Không lưu hash hay kết quả sau khi đóng màn hình.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(report.groups.filter { group in
                        let needle = LibrarySearch.normalized(query)
                        return group.filenames.contains { LibrarySearch.matches(needle: needle, fields: [$0]) }
                    }) { group in
                        Section("\(group.filenames.count) tệp · \(ByteCountFormatter.string(fromByteCount: group.size, countStyle: .file)) mỗi tệp") {
                            ForEach(group.filenames, id: \.self) { name in Text(name) }
                        }
                    }
                }
            }
            .navigationTitle("Kiểm tra tệp trùng")
            .searchable(text: $query, prompt: "Tìm tên tệp trong kết quả")
            .fileExporter(isPresented: $exporting, document: document, contentType: .commaSeparatedText, defaultFilename: "onye-tep-trung.csv") { result in
                if case .failure = result { exportError = true }
            }
            .alert("Không thể xuất CSV", isPresented: $exportError) { Button("Đóng", role: .cancel) { } } message: { Text("Không thể tạo hoặc ghi báo cáo trong giới hạn 10 MB.") }
            .toolbar { Button("Đóng") { cancellation?.cancel(); dismiss() } }
            .onDisappear { cancellation?.cancel(); scanID = nil }
        }
    }

    private func scan() {
        guard scanID == nil else { return }
        let files = library.tracks.filter { $0.stableID == nil && $0.url.isFileURL }.map { DuplicateAudioFile(id: $0.id, url: $0.url) }
        let token = UUID()
        let flag = ImportCancellation()
        cancellation = flag
        scanID = token
        report = nil
        generatedAt = nil
        progress = "Đang kiểm tra kích thước…"
        Task {
            let result = await Task.detached(priority: .utility) {
                DuplicateAudioScanner.scan(files, cancellation: flag) { done, total in
                    Task { @MainActor in
                        guard scanID == token, !flag.isCancelled else { return }
                        progress = "Đã kiểm tra \(done)/\(total) tệp cần so sánh"
                    }
                }
            }.value
            guard scanID == token else { return }
            report = result
            generatedAt = Date()
            cancellation = nil
            scanID = nil
            progress = ""
        }
    }
}
