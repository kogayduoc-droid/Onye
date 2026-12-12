import SwiftUI

struct QueueBatchRemovalView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selected: Set<String> = []
    @State private var pending: QueueBatchRemovalPlan?
    @State private var pendingRevision: QueueRevision?
    @State private var message: String?
    @State private var undo: QueueBatchRemovalUndo?
    @State private var undoRevision: QueueRevision?
    @State private var confirmUndo = false
    @State private var pendingMove: QueueBatchMovePlan?
    @State private var pendingMoveRevision: QueueRevision?
    @State private var undoMove: QueueBatchMovePlan?
    @State private var undoMoveRevision: QueueRevision?
    @State private var confirmUndoMove = false

    var body: some View {
        let needle = LibrarySearch.normalized(query)
        let visible = library.queue.filter {
            LibrarySearch.matchesTrack(needle: needle, title: library.displayTitle($0), artist: library.displayArtist($0),
                album: library.displayAlbum($0), genre: library.effectiveGenre($0), filename: $0.stableID == nil ? $0.id : nil)
        }
        NavigationStack {
            List {
                Section {
                    Text("Chọn tối đa 1.000 mục; lựa chọn được giữ khi tìm kiếm. Di chuyển hoặc gỡ khỏi hàng đợi, không xóa tệp hay playlist. Bài đang phát được bảo vệ. Có thể hoàn tác lần gỡ gần nhất khi đủ điều kiện và màn hình còn mở.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Chọn kết quả đang hiện") {
                        var changed = selected
                        for track in visible where track.id != library.current?.id && changed.count < QueueBatchRemoval.maximumSelection { changed.insert(track.id) }
                        selected = changed
                        if visible.contains(where: { $0.id != library.current?.id && !changed.contains($0.id) }) {
                            message = "Chỉ chọn tối đa 1.000 mục; một số mục chưa được chọn."
                        }
                    }
                    Button("Bỏ chọn tất cả") { selected.removeAll() }.disabled(selected.isEmpty)
                    if undoMove != nil {
                        Button("Hoàn tác lần di chuyển gần nhất") { confirmUndoMove = true }
                        Text("Chỉ hoàn tác khi shuffle tắt và bài hiện tại, thứ tự hàng đợi không đổi. Không khôi phục lịch sử hoặc thứ tự shuffle trước đó.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if undo != nil {
                        Button("Hoàn tác lần gỡ gần nhất") { confirmUndo = true }
                        Text("Chỉ hoàn tác khi shuffle đang tắt, bài hiện tại và thứ tự hàng đợi sau khi gỡ không đổi, và tệp cục bộ còn trên máy. Bài máy chủ được giữ trong bộ nhớ; liên kết có thể hết hạn.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if visible.isEmpty { Text("Không có mục phù hợp.").foregroundStyle(.secondary) }
                ForEach(visible) { track in
                    Button {
                        if selected.contains(track.id) { selected.remove(track.id) }
                        else if selected.count < QueueBatchRemoval.maximumSelection { selected.insert(track.id) }
                        else { message = "Chỉ chọn tối đa 1.000 mục." }
                    } label: {
                        HStack {
                            Image(systemName: selected.contains(track.id) ? "checkmark.circle.fill" : "circle")
                            VStack(alignment: .leading) {
                                Text(library.displayTitle(track)).foregroundStyle(.primary)
                                Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if track.id == library.current?.id { Text("Đang phát").font(.caption).foregroundStyle(.secondary) }
                        }
                    }.disabled(track.id == library.current?.id)
                }
            }
            .searchable(text: $query, prompt: "Tìm trong hàng đợi")
            .navigationTitle("Quản lý nhiều bài")
            .toolbar { Button("Đóng") { dismiss() } }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Text("Đã chọn \(selected.count)")
                    Spacer()
                    Menu("Thao tác") {
                        Button("Đưa lên phát tiếp") { prepareMove(next: true) }
                        Button("Chuyển xuống cuối") { prepareMove(next: false) }
                        Button("Gỡ khỏi hàng đợi", role: .destructive) {
                        guard let current = library.current?.id,
                              let plan = QueueBatchRemoval.plan(queue: library.queue.map(\.id), current: current, selected: selected) else {
                            message = "Không thể tạo danh sách gỡ; hàng đợi có thể đã thay đổi."; return
                        }
                            pending = plan; pendingRevision = library.queueRevision
                        }
                    }.disabled(selected.isEmpty)
                }.padding().background(.ultraThinMaterial)
            }
            .confirmationDialog("Gỡ các mục đã chọn?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
                if let plan = pending, let revision = pendingRevision {
                    Button("Gỡ \(plan.removal.count) mục", role: .destructive) {
                        if let snapshot = library.applyQueueBatchRemoval(plan, expectedRevision: revision) {
                            undo = snapshot; undoRevision = library.queueRevision
                            selected.subtract(plan.removal)
                            message = "Đã gỡ \(plan.removal.count) mục; bỏ qua \(plan.skipped) mục đang phát hoặc không còn trong hàng đợi."
                        } else { message = "Hàng đợi hoặc bài đang phát đã thay đổi; chưa gỡ. Hãy xem trước lại." }
                        pending = nil
                    }.disabled(plan.removal.isEmpty)
                }
                Button("Hủy", role: .cancel) { pending = nil }
            } message: {
                Text("Sẽ gỡ \(pending?.removal.count ?? 0) mục; bỏ qua \(pending?.skipped ?? 0) mục đang phát hoặc không còn trong hàng đợi. Không xóa tệp hay playlist. Hoàn tác tạm cần đáp ứng điều kiện hiển thị trên màn hình.")
            }
            .confirmationDialog("Di chuyển các mục đã chọn?", isPresented: Binding(get: { pendingMove != nil }, set: { if !$0 { pendingMove = nil } }), titleVisibility: .visible) {
                if let plan = pendingMove, let revision = pendingMoveRevision {
                    Button(plan.next ? "Đưa \(plan.chosen.count) mục lên phát tiếp" : "Chuyển \(plan.chosen.count) mục xuống cuối") {
                        if library.applyQueueBatchMove(plan, expectedRevision: revision) {
                            undoMove = plan; undoMoveRevision = library.queueRevision
                            message = "Đã di chuyển \(plan.chosen.count) mục; bỏ qua \(plan.skipped) mục đang phát hoặc không còn."
                        } else { message = "Hàng đợi, bài hiện tại hoặc shuffle đã thay đổi; chưa di chuyển." }
                        pendingMove = nil
                    }.disabled(plan.chosen.isEmpty)
                }
                Button("Hủy", role: .cancel) { pendingMove = nil }
            } message: {
                Text("Giữ thứ tự các mục đã chọn theo hàng đợi đầy đủ; bỏ qua \(pendingMove?.skipped ?? 0) mục đang phát hoặc không còn. Khi shuffle bật, các mục sẽ được ưu tiên phát tiếp hoặc đưa cuối chu kỳ hiện tại.")
            }
            .confirmationDialog("Hoàn tác di chuyển?", isPresented: $confirmUndoMove, titleVisibility: .visible) {
                if let plan = undoMove, let revision = undoMoveRevision {
                    Button("Khôi phục thứ tự trước đó") {
                        if library.undoQueueBatchMove(plan, expectedRevision: revision) { undoMove = nil; undoMoveRevision = nil; message = "Đã khôi phục thứ tự hàng đợi." }
                        else { message = "Không hoàn tác vì hàng đợi, bài hiện tại hoặc shuffle đã thay đổi." }
                    }
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Không khôi phục lịch sử hoặc thứ tự shuffle; chỉ dùng khi shuffle đang tắt.") }
            .confirmationDialog("Hoàn tác lần gỡ?", isPresented: $confirmUndo, titleVisibility: .visible) {
                if let snapshot = undo, let revision = undoRevision {
                    Button("Khôi phục các mục đã gỡ") {
                        if library.undoQueueBatchRemoval(snapshot, expectedRevision: revision) {
                            undo = nil; undoRevision = nil
                            message = "Đã khôi phục thứ tự hàng đợi trước lần gỡ. Liên kết máy chủ có thể cần được tải lại nếu đã hết hạn."
                        } else { message = "Không hoàn tác: hàng đợi hoặc bài hiện tại đã thay đổi, shuffle đang bật hoặc tệp cục bộ không còn. Không có dữ liệu nào bị thay thế." }
                    }
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Chỉ khôi phục hàng đợi trong bộ nhớ; không tải lại tệp hoặc làm mới liên kết máy chủ.") }
            .alert("Hàng đợi", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
    private func prepareMove(next: Bool) {
        guard let current = library.current?.id,
              let plan = QueueBatchMove.plan(queue: library.queue.map(\.id), current: current, selected: selected, next: next, shuffle: library.shuffle) else {
            message = "Không thể tạo kế hoạch di chuyển; hãy kiểm tra hàng đợi."; return
        }
        pendingMove = plan; pendingMoveRevision = library.queueRevision
    }

}
