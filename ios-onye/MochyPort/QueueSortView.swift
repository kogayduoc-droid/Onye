import SwiftUI

struct QueueSortView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var order = QueueSortOrder.title
    @State private var pending: QueueSortPlan?
    @State private var pendingRevision: QueueRevision?
    @State private var undo: QueueSortPlan?
    @State private var undoRevision: QueueRevision?
    @State private var message: String?
    @State private var confirmUndo = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Sắp xếp bài tiếp theo") {
                    Picker("Theo", selection: $order) {
                        ForEach(QueueSortOrder.allCases) { option in Text(option.label).tag(option) }
                    }
                    Text("Chỉ đổi thứ tự các mục sau bài hiện tại trong hàng đợi đầy đủ, kể cả khi đang lọc. Các mục trước và bài đang phát không đổi; playlist và tệp nguồn không thay đổi. Dữ liệu tên lấy tại lúc xem trước.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if library.shuffle { Text("Tắt phát ngẫu nhiên trước khi sắp xếp: thứ tự hiển thị không quyết định thứ tự ngẫu nhiên.").foregroundStyle(.secondary) }
                    Button("Xem trước") {
                        if let plan = library.makeUpcomingQueueSort(order) { pending = plan; pendingRevision = library.queueRevision }
                        else { message = "Không thể sắp xếp hàng đợi hiện tại. Hãy kiểm tra bài đang phát và tắt chế độ ngẫu nhiên." }
                    }
                        .disabled(library.shuffle || library.current == nil)
                }
                if let plan = undo {
                    Section("Hoàn tác") {
                        Button("Hoàn tác lần sắp xếp") { confirmUndo = true }
                        Text("Chỉ hoàn tác khi thứ tự, bài đang phát và chế độ phát chưa thay đổi; chỉ giữ trong màn hình này. Lần sắp xếp sau thay bản hoàn tác trước.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Text("Số mục đã sắp xếp: \(plan.affected)").font(.caption)
                    }
                }
            }
            .navigationTitle("Sắp xếp hàng đợi")
            .toolbar { Button("Đóng") { dismiss() } }
            .confirmationDialog("Áp dụng sắp xếp?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
                if let plan = pending, let revision = pendingRevision {
                    Button("Sắp xếp \(plan.affected) mục") {
                        if library.applyUpcomingQueueOrder(expected: plan.original, proposed: plan.sorted, currentID: plan.current, expectedRevision: revision) {
                            undo = plan; undoRevision = library.queueRevision
                            message = "Đã sắp xếp các bài sau bài hiện tại."
                        } else { message = "Hàng đợi, bài hiện tại hoặc chế độ ngẫu nhiên đã thay đổi; chưa sắp xếp. Hãy xem trước lại." }
                        pending = nil
                    }.disabled(plan.affected < 2)
                }
                Button("Hủy", role: .cancel) { pending = nil }
            } message: { Text("Sắp xếp \(pending?.affected ?? 0) mục theo \(order.label.lowercased()). Không thay đổi playlist nguồn.") }
            .confirmationDialog("Hoàn tác sắp xếp?", isPresented: $confirmUndo, titleVisibility: .visible) {
                if let plan = undo, let revision = undoRevision {
                    Button("Khôi phục thứ tự trước đó", role: .destructive) {
                        if library.applyUpcomingQueueOrder(expected: plan.sorted, proposed: plan.original, currentID: plan.current, expectedRevision: revision) {
                            undo = nil; undoRevision = nil; message = "Đã hoàn tác thứ tự hàng đợi."
                        } else { message = "Hàng đợi, bài hiện tại hoặc chế độ ngẫu nhiên đã thay đổi; không hoàn tác để tránh ghi đè." }
                    }
                }
                Button("Hủy", role: .cancel) { }
            }
            .alert("Hàng đợi", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}
