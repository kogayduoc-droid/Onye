import SwiftUI

struct PlayerVolumeView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var confirmFull = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Âm lượng riêng của Onye") {
                    HStack {
                        Image(systemName: "speaker.fill")
                        Slider(value: Binding(get: { Double(library.playerVolumePercent) }, set: { library.setPlayerVolume(Int($0.rounded())) }), in: 0...100, step: 1)
                            .accessibilityLabel("Âm lượng player")
                            .accessibilityValue("\(library.playerVolumePercent) phần trăm")
                        Image(systemName: "speaker.wave.3.fill")
                    }
                    Text("\(library.playerVolumePercent)%").monospacedDigit()
                    HStack {
                        Button("Tắt tiếng player") { library.setPlayerVolume(0) }
                        Spacer()
                        Button("Đặt 100%") { confirmFull = true }
                    }
                    Text("Chỉ giảm âm lượng của player so với âm lượng hệ thống, không tăng vượt 100% hoặc thay nút âm lượng iPhone. ReplayGain và giảm âm hẹn giờ tiếp tục nhân với mức này; âm thanh thực tế có thể nhỏ hơn. Khi đặt lại 100%, âm thanh có thể tăng đột ngột.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("Mức này được lưu trên thiết bị và có trong bản sao lưu JSON mới. Kiểm tra riêng khi dùng AirPlay hoặc thiết bị ngoài.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Âm lượng player")
            .toolbar { Button("Đóng") { dismiss() } }
            .confirmationDialog("Đặt player về 100%?", isPresented: $confirmFull, titleVisibility: .visible) {
                Button("Đặt 100%") { library.setPlayerVolume(100) }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Âm lượng có thể tăng đột ngột; hãy kiểm tra âm lượng hệ thống và tai nghe trước.") }
        }
    }
}
