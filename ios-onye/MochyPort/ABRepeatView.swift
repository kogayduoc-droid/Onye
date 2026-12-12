import SwiftUI

struct ABRepeatView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?

    private func time(_ value: Double?) -> String {
        guard let value = value, value.isFinite, value >= 0 else { return "Chưa đặt" }
        let seconds = Int(min(value, Double(Int32.max)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Lặp đoạn của bài hiện tại") {
                    LabeledContent("Vị trí hiện tại", value: time(library.position))
                    LabeledContent("Điểm A", value: time(library.abStart))
                    LabeledContent("Điểm B", value: time(library.abRange?.end))
                    Button("Đặt A tại vị trí hiện tại") {
                        if !library.markABStart() { error = "Đang chờ tua, chưa biết thời lượng hoặc vị trí quá gần cuối bài." }
                    }.disabled(library.current == nil)
                    Button("Đặt B tại vị trí hiện tại") {
                        if !library.markABEnd() { error = "Đợi tua xong; B phải sau A ít nhất 1 giây và nằm trong bài có thời lượng xác định." }
                    }.disabled(library.abStart == nil || library.current == nil)
                    Button("Tắt và xóa A–B", role: .destructive) { library.clearABRepeat() }
                        .disabled(library.abStart == nil)
                }
                Section {
                    Text("Tua bài bằng thanh tiến độ, mở màn này để đặt A; đóng màn, tua hoặc phát đến B rồi mở lại để đặt B. Lặp được kiểm tra định kỳ nên có thể lệch, nhất là ở tốc độ cao hoặc khi chạy nền. Tua sau B sẽ quay về A. Tua trước A vẫn phát đến B. Đổi bài sẽ xóa A–B; không lưu qua lần mở ứng dụng.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("Hẹn giờ theo phút vẫn dừng phát. Hẹn giờ sau bài có thể không kích hoạt khi đang lặp đoạn; giảm âm theo cuối bài tạm ngưng trong lúc lặp. Hãy tắt A–B để bài chạy đến cuối.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Lặp A–B")
            .toolbar { Button("Đóng") { dismiss() } }
            .alert("Lặp A–B", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("Đóng", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
        }
    }
}
