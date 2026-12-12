import SwiftUI

struct SleepTimerView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = "30"
    @State private var trackCount = "3"
    @State private var clockTime = Date()
    @State private var pendingDeadline: Date?
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Trạng thái") {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        if let deadline = library.sleepEnd {
                            VStack(alignment: .leading) {
                                LabeledContent("Thời gian còn lại", value: SleepTimerPolicy.remainingLabel(until: deadline, now: context.date))
                                Text("Dự kiến dừng: \(deadline.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        } else if let remaining = library.sleepTracksRemaining {
                            Text("Còn \(remaining) lần kết thúc bài trước khi dừng.")
                        } else { Text("Chưa bật hẹn giờ.").foregroundStyle(.secondary) }
                    }
                    if library.sleepEnd != nil || library.sleepTracksRemaining != nil {
                        Button("Hủy hẹn giờ", role: .destructive) { library.cancelSleepTimer() }
                    }
                }
                Section("Dừng theo giờ đồng hồ") {
                    DatePicker("Giờ dừng", selection: $clockTime, displayedComponents: .hourAndMinute)
                    Button("Xem thời điểm dừng") {
                        let calendar = Calendar.current
                        let parts = calendar.dateComponents([.hour, .minute], from: clockTime)
                        guard let hour = parts.hour, let minute = parts.minute,
                              let deadline = SleepTimerPolicy.nextClockDeadline(hour: hour, minute: minute, now: Date(), calendar: calendar) else {
                            message = "Không tính được thời điểm dừng trong 27 giờ tới; hãy thử giờ khác."; return
                        }
                        pendingDeadline = deadline
                    }
                    Text("Chọn lần tới của giờ này theo múi giờ hiện tại, có thể là ngày mai. Nếu đổi giờ mùa hè, thời điểm thực tế có thể khác; hãy kiểm tra trước khi xác nhận. Thay đổi múi giờ sau khi đặt không đổi thời điểm đã đặt.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Hẹn giờ tùy chỉnh") {
                    TextField("Số phút (1–720)", text: $minutes).keyboardType(.numberPad)
                    Button("Bắt đầu hẹn giờ") {
                        guard let value = SleepTimerPolicy.minutes(from: minutes) else {
                            message = "Nhập số phút nguyên từ 1 đến 720."; return
                        }
                        library.sleepAfter(minutes: value)
                        dismiss()
                    }
                    Button("Dừng sau bài đang phát") { library.sleepAtEndOfTrack(); dismiss() }
                        .disabled(library.current == nil)
                    TextField("Số lần kết thúc bài (1–100)", text: $trackCount).keyboardType(.numberPad)
                    Button("Dừng sau số bài đã chọn") {
                        guard let value = SleepTimerPolicy.tracks(from: trackCount) else {
                            message = "Nhập số nguyên từ 1 đến 100."; return
                        }
                        library.sleepAfterTracks(value)
                        dismiss()
                    }.disabled(library.current == nil)
                    Text("Đếm khi player báo bài kết thúc, kể cả lặp một bài; chuyển bài thủ công không tính. Tua đến cuối có thể được tính. Lặp A–B thường không đến cuối; nếu nhận sự kiện kết thúc vẫn tính. Nếu hết hàng đợi sớm, số còn lại giữ nguyên cho đến khi hủy hoặc tiếp tục phát bài khác.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Toggle("Giảm âm lượng 10 giây cuối", isOn: $library.sleepFadeEnabled)
                }
                Section {
                    Text("Hẹn giờ không được khôi phục khi ứng dụng khởi động lại. iOS có thể trì hoãn việc dừng khi ứng dụng ở nền; thời gian còn lại là ước tính, không bảo đảm chính xác.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Hẹn giờ tắt")
            .toolbar { Button("Đóng") { dismiss() } }
            .confirmationDialog("Đặt thời điểm dừng?", isPresented: Binding(get: { pendingDeadline != nil }, set: { if !$0 { pendingDeadline = nil } }), titleVisibility: .visible) {
                if let deadline = pendingDeadline {
                    Button("Đặt hẹn giờ") {
                        if library.sleepUntil(deadline) { pendingDeadline = nil; dismiss() }
                        else { pendingDeadline = nil; message = "Thời điểm đã qua hoặc không còn hợp lệ; hãy xem lại trước khi đặt." }
                    }
                }
                Button("Hủy", role: .cancel) { pendingDeadline = nil }
            } message: {
                if let deadline = pendingDeadline { Text("Dự kiến dừng lúc \(deadline.formatted(date: .abbreviated, time: .shortened)). Hẹn giờ hiện tại sẽ được thay thế.") }
            }
            .alert("Hẹn giờ", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}
