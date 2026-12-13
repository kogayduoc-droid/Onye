import SwiftUI
import UniformTypeIdentifiers

struct PlaylistCSVImportView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var choosing = false
    @State private var reading = false
    @State private var table: CSVPlaylistTable?
    @State private var playlistName = "Playlist CSV"
    @State private var header = true
    @State private var mode = CSVPlaylistMatchMode.metadata
    @State private var titleColumn = 1
    @State private var artistColumn = 0
    @State private var filenameColumn = 0
    @State private var keepMissing = false
    @State private var undoProtection = false
    @State private var message: String?
    @State private var saved = false

    var body: some View {
        let index = library.localIndex
        let input = mode == .metadata ? table.flatMap { CSVPlaylistImport.metadata($0, title: titleColumn, artist: artistColumn, hasHeader: header, undoSpreadsheetProtection: undoProtection) } : nil
        let metadataPlan = input.flatMap { library.m3uMetadataPlan($0) }
        let filenamePlan = mode == .filename ? table.flatMap { CSVPlaylistImport.filenames($0, column: filenameColumn, hasHeader: header, available: index.available, keepMissing: keepMissing, undoSpreadsheetProtection: undoProtection, ambiguous: index.ambiguous) } : nil
        NavigationStack {
            Form {
                Section("Tệp CSV") {
                    Text("Chọn cột tên bài/nghệ sĩ hoặc tên tệp chính xác. Chỉ dùng thư viện cục bộ; không mở đường dẫn ngoài, nhập URL hoặc tải nhạc.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button(reading ? "Đang đọc CSV…" : "Chọn CSV UTF-8") { choosing = true }.disabled(reading || saved)
                    Text("Giới hạn 2 MB, 10.000 bài, 50 cột. Hỗ trợ trường đặt trong dấu nháy kép và dấu phẩy trong trường.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let table = table {
                    Section("Chọn cột") {
                        TextField("Tên playlist", text: $playlistName).disabled(saved)
                        Toggle("Dòng đầu là tiêu đề", isOn: $header).disabled(saved)
                        Text("Cột được gợi ý theo tiêu đề nếu nhận diện được; hãy kiểm tra và chọn lại khi cần.").font(.caption).foregroundStyle(.secondary)
                        Picker("Đối chiếu", selection: $mode) {
                            ForEach(CSVPlaylistMatchMode.allCases) { item in Text(item.rawValue).tag(item) }
                        }.disabled(saved)
                        if mode == .metadata {
                            Picker("Tên bài", selection: $titleColumn) {
                                ForEach(0..<table.columns, id: \.self) { index in Text(columnName(index, table: table)).tag(index) }
                            }.disabled(saved)
                            Picker("Nghệ sĩ", selection: $artistColumn) {
                                ForEach(0..<table.columns, id: \.self) { index in Text(columnName(index, table: table)).tag(index) }
                            }.disabled(saved)
                            if titleColumn == artistColumn { Text("Hãy chọn hai cột khác nhau.").foregroundStyle(.secondary) }
                            Text("Khớp Unicode/chữ hoa nhưng không bỏ dấu; chỉ giữ kết quả duy nhất. Tên giống nhau không chứng minh cùng bản thu.")
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            Picker("Tên tệp", selection: $filenameColumn) {
                                ForEach(0..<table.columns, id: \.self) { index in Text(columnName(index, table: table)).tag(index) }
                            }.disabled(saved)
                            Toggle("Giữ tham chiếu bài chưa có", isOn: $keepMissing).disabled(saved)
                            Text("Tên phải khớp chính xác; không bóc tên từ đường dẫn. ID mơ hồ luôn bị bỏ; tệp thiếu không phát được cho đến khi nhập lại cùng tên.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Toggle("Gỡ dấu bảo vệ bảng tính của Onye", isOn: $undoProtection).disabled(saved)
                        Text("Chỉ bật với CSV biết do Onye xuất: dấu nháy đầu trước nội dung có thể là công thức sẽ bị bỏ. Có thể đổi dữ liệu thật ở CSV nguồn khác.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Section("Xem trước dữ liệu") {
                        ForEach(Array(table.rows.prefix(4).enumerated()), id: \.offset) { _, row in
                            Text(row.prefix(5).map { String($0.prefix(80)) }.joined(separator: " | "))
                                .font(.caption).textSelection(.enabled)
                        }
                        Text("Chỉ hiện bốn dòng đầu, tối đa năm cột; nhập xét toàn bộ tệp.").font(.caption).foregroundStyle(.secondary)
                    }
                    Section("Kết quả đối chiếu") {
                        if mode == .metadata, let plan = metadataPlan {
                            Text("Khớp duy nhất: \(plan.ids.count) · Không khớp: \(plan.missing) · Mơ hồ: \(plan.ambiguous) · Lặp: \(plan.duplicates) · Dòng thiếu: \(plan.invalid).")
                            ForEach(Array(plan.ids.prefix(20)), id: \.self) { Text($0).font(.caption) }
                            if plan.ids.count > 20 { Text("Chỉ hiện 20 tên tệp đầu.").font(.caption).foregroundStyle(.secondary) }
                            Button("Tạo playlist từ kết quả") {
                                guard let input = input, let fresh = library.m3uMetadataPlan(input), fresh == plan else {
                                    message = "Thư viện hoặc metadata đã thay đổi; hãy xem lại kết quả."; return
                                }
                                let parsed = M3UCodec.ParseResult(names: fresh.ids, invalidCount: fresh.invalid, duplicateCount: fresh.duplicates, mappedPathCount: 0, ambiguousCount: fresh.ambiguous)
                                let expected = M3UCodec.plan(parsed, available: index.available, keepMissing: false, ambiguous: index.ambiguous)
                                if library.importM3U(name: playlistName, parsed: parsed, keepMissing: false, expected: expected) != nil {
                                    saved = true; message = "Đã tạo playlist với \(fresh.ids.count) bài; không sao chép hay tải tệp nhạc."
                                } else { message = "Không tạo được playlist; kiểm tra kết quả và giới hạn playlist." }
                            }.disabled(saved || plan.ids.isEmpty)
                        } else if mode == .filename, let plan = filenamePlan {
                            Text("Có trên máy: \(plan.availableCount) · Thiếu: \(plan.missingCount) · ID mơ hồ bị bỏ: \(plan.ambiguousCount) · Trùng: \(plan.duplicateCount) · Không hợp lệ: \(plan.invalidCount).")
                            ForEach(Array(plan.included.prefix(20)), id: \.self) { Text($0).font(.caption) }
                            if plan.included.count > 20 { Text("Chỉ hiện 20 tên tệp đầu.").font(.caption).foregroundStyle(.secondary) }
                            Button("Tạo playlist từ tên tệp") {
                                guard let fresh = CSVPlaylistImport.filenames(table, column: filenameColumn, hasHeader: header, available: library.localIndex.available, keepMissing: keepMissing, undoSpreadsheetProtection: undoProtection, ambiguous: library.localIndex.ambiguous), fresh == plan else {
                                    message = "Thư viện đã thay đổi; hãy xem lại kết quả."; return
                                }
                                let parsed = M3UCodec.ParseResult(names: fresh.names, invalidCount: fresh.invalidCount, duplicateCount: fresh.duplicateCount, mappedPathCount: 0, ambiguousCount: 0)
                                if library.importM3U(name: playlistName, parsed: parsed, keepMissing: keepMissing, expected: plan.match) != nil {
                                    saved = true; message = "Đã tạo playlist với \(fresh.included.count) mục; không sao chép hay tải tệp nhạc."
                                } else { message = "Không tạo được playlist; kiểm tra kết quả và giới hạn playlist." }
                            }.disabled(saved || plan.included.isEmpty)
                        } else {
                            Text("Chọn cột hợp lệ; thư viện phải có tối đa 50.000 bài.").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Nhập playlist CSV")
            .toolbar { Button("Đóng") { dismiss() } }
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.commaSeparatedText, .plainText], allowsMultipleSelection: false) { result in
                do {
                    guard let url = try result.get().first else { return }
                    reading = true
                    Task {
                        defer { reading = false }
                        do {
                            let loaded = try await Task.detached(priority: .userInitiated) { try CSVPlaylistImport.read(url) }.value
                            guard loaded.columns >= 1 else { message = "CSV không có cột."; return }
                            let suggestions = CSVPlaylistImport.suggestedColumns(loaded)
                            table = loaded
                            artistColumn = suggestions.artist ?? 0
                            titleColumn = suggestions.title ?? (loaded.columns > 1 ? 1 : 0)
                            filenameColumn = suggestions.filename ?? 0
                            header = true
                            mode = suggestions.filename != nil || loaded.columns == 1 ? .filename : .metadata
                            keepMissing = false; undoProtection = false
                            playlistName = url.deletingPathExtension().lastPathComponent
                        } catch { message = "Không đọc được CSV UTF-8 hoặc tệp vượt giới hạn 2 MB / 10.001 dòng / 50 cột." }
                    }
                } catch { message = "Không thể chọn CSV." }
            }
            .alert("Nhập CSV", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil; if saved { dismiss() } }
            } message: { Text(message ?? "") }
        }
    }

    private func columnName(_ index: Int, table: CSVPlaylistTable) -> String {
        let label = header && !table.rows.isEmpty && table.rows[0].indices.contains(index) ? String(table.rows[0][index].prefix(60)) : ""
        return "Cột \(index + 1)" + (label.isEmpty ? "" : ": " + label)
    }
}
