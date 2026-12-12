import SwiftUI
import UniformTypeIdentifiers

private enum CompareDetailFilter: String, CaseIterable, Identifiable {
    case all = "Tất cả"
    case included = "Được giữ"
    case excluded = "Bị bỏ"
    case missing = "Thiếu tệp"
    case common = "Chung A và B"
    case onlyA = "Chỉ A"
    case onlyB = "Chỉ B"
    var id: String { rawValue }
    func matches(_ row: PlaylistCompareRow) -> Bool {
        switch self {
        case .all: return true
        case .included: return row.included
        case .excluded: return !row.included
        case .missing: return row.missing
        case .common: return row.belongsA && row.belongsB
        case .onlyA: return row.belongsA && !row.belongsB
        case .onlyB: return row.belongsB && !row.belongsA
        }
    }
}

struct PlaylistCompareDetailView: View {
    let plan: PlaylistComparePlan
    @State private var query = ""
    @State private var filter = CompareDetailFilter.all
    @State private var exporting = false
    @State private var exportError = false
    @State private var document = ListeningReportDocument(data: Data())

    var body: some View {
        let rows = PlaylistCompareDetail.rows(plan)
        let needle = LibrarySearch.normalized(query)
        let visible = rows.filter { filter.matches($0) && LibrarySearch.matches(needle: needle, fields: [$0.id]) }
        List {
            Section {
                Picker("Lọc", selection: $filter) {
                    ForEach(CompareDetailFilter.allCases) { item in Text(item.rawValue).tag(item) }
                }
                Text("Hiện \(visible.count) / \(rows.count) mục trước khi bỏ tệp thiếu. Số thứ tự là trước khi lọc hoặc bỏ mục thiếu.").font(.footnote).foregroundStyle(.secondary)
                Text("Đây là bản chụp lúc \(plan.generatedAt.formatted(date: .abbreviated, time: .shortened)); có thể cũ nếu thư viện hoặc playlist thay đổi. Lưu playlist sẽ kiểm tra lại.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Xuất toàn bộ CSV") {
                    guard let data = PlaylistCompareDetail.csv(plan: plan, rows: rows) else { exportError = true; return }
                    document = ListeningReportDocument(data: data)
                    exporting = true
                }
                Text("CSV gồm cả mục bị bỏ, không theo bộ lọc, chứa tên tệp và ID playlist, không mã hóa; chỉ chia sẻ với người tin cậy.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if visible.isEmpty { Text("Không có mục phù hợp.").foregroundStyle(.secondary) }
            ForEach(visible) { row in
                VStack(alignment: .leading) {
                    Text("\(row.originalIndex). \(row.id)")
                    Text("\(row.belongsA && row.belongsB ? "Chung A và B" : (row.belongsA ? "Chỉ A" : "Chỉ B")) · \(row.missing ? "Thiếu tệp" : "Có trong thư viện") · \(row.included ? "Được giữ" : "Bị bỏ")")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Chi tiết so sánh")
        .searchable(text: $query, prompt: "Tìm tên tệp")
        .fileExporter(isPresented: $exporting, document: document, contentType: .commaSeparatedText, defaultFilename: "onye-so-sanh-playlist.csv") { result in
            if case .failure = result { exportError = true }
        }
        .alert("Không thể xuất CSV", isPresented: $exportError) { Button("Đóng", role: .cancel) { } } message: { Text("Không thể tạo hoặc ghi báo cáo trong giới hạn 10 MB.") }
    }
}
