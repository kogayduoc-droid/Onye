import SwiftUI

struct MissingStatisticsView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<String> = []
    @State private var query = ""
    @State private var confirm = false
    @State private var message: String?

    var body: some View {
        let ids = library.missingStatisticsIDs
        let needle = LibrarySearch.normalized(query)
        let visible = ids.filter { LibrarySearch.matches(needle: needle, fields: [$0]) }
        NavigationStack {
            List {
                Section {
                    Text("Số liệu vẫn được giữ khi thiếu tệp. Nhập lại tệp đúng tên để liên kết, hoặc chọn tối đa 1.000 mục để xóa số liệu. Không xóa playlist hay lịch sử phát.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Chọn kết quả đang hiện") {
                        var result = selected
                        for id in visible where result.count < LocalStatisticsPolicy.maximumBatch { result.insert(id) }
                        selected = result
                        if visible.contains(where: { !result.contains($0) }) { message = "Chỉ chọn tối đa 1.000 mục." }
                    }.disabled(visible.isEmpty)
                    Button("Bỏ chọn tất cả") { selected.removeAll() }.disabled(selected.isEmpty)
                }
                if visible.isEmpty { Text(ids.isEmpty ? "Không có mục thiếu tệp." : "Không tìm thấy mục phù hợp.").foregroundStyle(.secondary) }
                ForEach(visible, id: \.self) { id in
                    Button {
                        if selected.contains(id) { selected.remove(id) }
                        else if selected.count < LocalStatisticsPolicy.maximumBatch { selected.insert(id) }
                        else { message = "Chỉ chọn tối đa 1.000 mục." }
                    } label: {
                        HStack {
                            Image(systemName: selected.contains(id) ? "checkmark.circle.fill" : "circle")
                            VStack(alignment: .leading) {
                                Text(id).foregroundStyle(.primary)
                                if let count = library.localPlayCounts[id] { Text("\(count) lượt").font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Tìm tên tệp")
            .navigationTitle("Thống kê thiếu tệp")
            .toolbar { Button("Đóng") { dismiss() } }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Text("Đã chọn \(selected.count)")
                    Spacer()
                    Button("Xóa số liệu", role: .destructive) { confirm = true }.disabled(selected.isEmpty)
                }.padding().background(.ultraThinMaterial)
            }
            .confirmationDialog("Xóa số liệu đã chọn?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Xóa số liệu", role: .destructive) {
                    // Không xóa nếu tệp đã xuất hiện trong lúc xác nhận.
                    let stillMissing = Set(library.missingStatisticsIDs)
                    let eligible = selected.intersection(stillMissing).sorted()
                    let nowAvailable = selected.count - eligible.count
                    guard let result = library.clearLocalStatistics(ids: eligible) else { message = "Không thể lưu số liệu."; return }
                    selected.removeAll()
                    message = "Đã xóa \(result.removed) mục; bỏ qua \(nowAvailable) mục không còn thiếu tệp. Không thể hoàn tác."
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Chỉ xóa số lượt và thời điểm ghi gần nhất, không xóa nhạc hay playlist. Không thể hoàn tác.") }
            .alert("Thống kê", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}
