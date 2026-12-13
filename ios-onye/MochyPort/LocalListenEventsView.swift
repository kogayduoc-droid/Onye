import SwiftUI

/// Màn tạm cho tính năng tùy chọn, không thay thế thiết kế cuối.
struct LocalListenEventsView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var showTop = false
    @State private var enableConfirm = false
    @State private var clearExpected: [LocalListenEvent]?
    @State private var disableExpected: [LocalListenEvent]?
    @State private var query = ""
    @State private var range = ListenEventRange.all
    @State private var pendingExport: [LocalListenEvent]?
    @State private var exporting = false
    @State private var document = ListeningReportDocument(data: Data())
    @State private var selecting = false
    @State private var selected = Set<UUID>()
    @State private var removalPlan: LocalListenEventRemovalPlan?
    @State private var message: String?

    var body: some View {
        let groupedTracks = Dictionary(grouping: library.tracks.filter { $0.stableID == nil }, by: \.id)
        let needle = LibrarySearch.normalized(query)
        let filtered: [LocalListenEvent] = {
            guard case .enabled(let all) = library.localListenEventsState else { return [] }
            return all.filter { event in
                let matches = groupedTracks[event.filename]
                let track = matches?.count == 1 ? matches?.first : nil
                return PlaylistPolicy.matchesSearch(needle: needle, title: track.map { library.displayTitle($0) } ?? event.filename,
                    artist: track.map { library.displayArtist($0) } ?? "", album: track.map { library.displayAlbum($0) } ?? "", filename: event.filename)
            }
        }()
        let groups = LocalListenEventBrowse.groups(filtered, range: range, now: Date(), calendar: .current)
        let events = (groups ?? []).flatMap(\.events)
        NavigationStack {
            List {
                Section {
                    Text("Mặc định tắt. Khi bật, chỉ ghi các lượt nhạc cục bộ đủ điều kiện sau thời điểm bật, tối đa 1.000 lượt mới nhất; lượt cũ nhất theo thứ tự ghi sẽ bị bỏ. Không khôi phục lịch sử trước đó hoặc ghi bài máy chủ. Lượt mới có thể lưu ước tính thời gian nghe; lượt cũ không có thông tin này.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("Tên tệp, thời điểm và thời gian nghe ước tính được lưu trên thiết bị, không mã hóa riêng, không có trong backup JSON của Onye nhưng có thể nằm trong bản sao hệ thống. Tắt/xóa lịch sử này không xóa thống kê lượt nghe hoặc nhạc. Xóa nhạc, thống kê hoặc khôi phục JSON cũng không xóa lịch sử này; hãy xóa riêng nếu cần.")
                        .font(.footnote).foregroundStyle(.secondary)
                    switch library.localListenEventsState {
                    case .disabled:
                        Button("Bật lưu lịch sử lượt nghe") { enableConfirm = true }
                    case .enabled(let saved):
                        Text("Đang lưu \(saved.count)/\(LocalListenEvents.maximumEvents) lượt; đang hiện \(events.count) lượt.").font(.caption).foregroundStyle(.secondary)
                        Picker("Khoảng ngày", selection: $range) {
                            ForEach(ListenEventRange.allCases) { option in Text(option.rawValue).tag(option) }
                        }
                        Text("Nhóm theo ngày và múi giờ thiết bị. Bộ lọc ngày ngắn gồm hôm nay, không gồm ngày tương lai; mốc thời gian phụ thuộc đồng hồ thiết bị.")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Nghe nhiều theo thời gian") { showTop = true }.disabled(saved.isEmpty)
                        Button("Xuất CSV các lượt đang hiện") { pendingExport = events }.disabled(events.isEmpty || groups == nil)
                        Button(selecting ? "Xong chọn lượt" : "Chọn nhiều lượt") {
                            selecting.toggle(); selected.removeAll()
                        }.disabled(saved.isEmpty && !selecting)
                        if selecting {
                            Button("Chọn kết quả đang hiện") { selected.formUnion(events.map(\.id)) }.disabled(events.isEmpty)
                            Button("Bỏ chọn tất cả") { selected.removeAll() }.disabled(selected.isEmpty)
                            let visibleIDs = Set(events.map(\.id))
                            Text("Đã chọn \(selected.count) lượt, trong đó \(selected.subtracting(visibleIDs).count) lượt không hiện do lọc hoặc không còn. Chọn theo từng lượt, không theo bài.")
                                .font(.caption).foregroundStyle(.secondary)
                            Button("Xem trước xóa lượt đã chọn", role: .destructive) { requestRemoval(selected) }.disabled(selected.isEmpty)
                        }
                        Button("Xóa lịch sử lượt nghe", role: .destructive) { clearExpected = saved }.disabled(saved.isEmpty)
                        Button("Tắt và xóa lịch sử lưu", role: .destructive) { disableExpected = saved }
                    case .invalid:
                        Text("Dữ liệu lịch sử không đọc được hoặc không hợp lệ; không tự ghi đè hay xóa. Hãy giữ dữ liệu và kiểm tra trước khi khôi phục.").font(.footnote).foregroundStyle(.orange)
                        Button("Kiểm tra lại dữ liệu") { library.refreshListenEventState() }
                    }
                }
                if groups == nil {
                    Text("Không thể nhóm lịch sử với ngày hoặc dữ liệu hiện tại.").foregroundStyle(.secondary)
                } else if case .enabled(let all) = library.localListenEventsState, events.isEmpty {
                    Text(all.isEmpty ? "Chưa có lượt được ghi sau khi bật." : "Không tìm thấy lượt phù hợp.").foregroundStyle(.secondary)
                }
                ForEach(groups ?? []) { group in
                    Section(group.day.formatted(date: .long, time: .omitted)) {
                    ForEach(group.events) { event in
                    let matches = groupedTracks[event.filename]
                    let track = matches?.count == 1 ? matches?.first : nil
                    HStack {
                        if selecting {
                            Button {
                                if selected.contains(event.id) { selected.remove(event.id) } else { selected.insert(event.id) }
                            } label: { Image(systemName: selected.contains(event.id) ? "checkmark.circle.fill" : "circle") }
                                .buttonStyle(.borderless).accessibilityLabel(selected.contains(event.id) ? "Bỏ chọn lượt" : "Chọn lượt")
                        }
                        VStack(alignment: .leading) {
                            Text(track.map { library.displayTitle($0) } ?? event.filename)
                            Text(Date(timeIntervalSince1970: event.timestamp).formatted(date: .abbreviated, time: .shortened))
                                .font(.caption).foregroundStyle(.secondary)
                            if track == nil { Text("Tệp thiếu hoặc ID trùng; không thể phát.").font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        if !selecting {
                            if let track = track {
                                Button { library.play(track, in: [track]); dismiss() } label: { Image(systemName: "play.fill") }
                                    .buttonStyle(.borderless).accessibilityLabel("Phát \(library.displayTitle(track))")
                            }
                            Button(role: .destructive) { requestRemoval([event.id]) } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless).accessibilityLabel("Xóa lượt nghe")
                        }
                    }
                    }
                    }
                }
            }
            .sheet(isPresented: $showTop) { LocalTopListenEventsView().environmentObject(library) }
            .searchable(text: $query, prompt: "Tìm lượt nghe")
            .navigationTitle("Lịch sử lượt nghe")
            .toolbar { Button("Đóng") { dismiss() } }
            .confirmationDialog("Xóa các lượt đã chọn?", isPresented: Binding(get: { removalPlan != nil }, set: { if !$0 { removalPlan = nil } }), titleVisibility: .visible) {
                if let plan = removalPlan {
                    Button("Xóa \(plan.selected.count) lượt", role: .destructive) {
                        if library.removeListenEvents(plan) { selected.removeAll(); selecting = false }
                        else { message = "Lịch sử đã thay đổi; chưa xóa. Hãy chọn và xem trước lại." }
                        removalPlan = nil
                    }
                }
                Button("Hủy", role: .cancel) { removalPlan = nil }
            } message: {
                if let plan = removalPlan {
                    Text("Xóa \(plan.selected.count) lượt trong \(plan.before.count) lượt. Bao gồm mọi lượt đã chọn đang bị bộ lọc hoặc tìm kiếm ẩn. Không xóa nhạc hoặc thống kê; không hoàn tác. Nếu có lượt mới hoặc lịch sử đổi trong khi xác nhận, cần xem trước lại.")
                }
            }
            .confirmationDialog("Xuất lịch sử lượt nghe?", isPresented: Binding(get: { pendingExport != nil }, set: { if !$0 { pendingExport = nil } }), titleVisibility: .visible) {
                if let snapshot = pendingExport {
                    Button("Tạo CSV \(snapshot.count) lượt") {
                        if let data = LocalListenEventCSV.encode(snapshot) { document = ListeningReportDocument(data: data); exporting = true }
                        else { message = "Không thể xuất: dữ liệu không hợp lệ hoặc vượt giới hạn." }
                        pendingExport = nil
                    }
                }
                Button("Hủy", role: .cancel) { pendingExport = nil }
            } message: {
                if let snapshot = pendingExport {
                    Text("Xuất ảnh chụp \(snapshot.count) lượt đang hiện khi bấm nút, gồm tên tệp và thời điểm UTC. Không mã hóa, có thể tiết lộ thói quen nghe. Không bao gồm âm thanh và không phải backup khôi phục. Danh sách có thể đổi sau khi chụp.")
                }
            }
            .fileExporter(isPresented: $exporting, document: document, contentType: .commaSeparatedText, defaultFilename: "onye-listen-events.csv") { result in
                if case .failure = result { message = "Không thể xuất lịch sử." }
                document = ListeningReportDocument(data: Data())
            }
            .confirmationDialog("Bật lưu lịch sử?", isPresented: $enableConfirm, titleVisibility: .visible) {
                Button("Bật lưu") { if !library.enableListenEvents() { message = "Dữ liệu đã thay đổi; chưa bật lưu." } }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Lưu tên tệp, thời điểm và thời gian nghe ước tính của các lượt cục bộ đủ điều kiện từ bây giờ. Không mã hóa riêng; lưu tối đa 1.000 lượt.") }
            .confirmationDialog("Xóa lịch sử lượt nghe?", isPresented: Binding(get: { clearExpected != nil }, set: { if !$0 { clearExpected = nil } }), titleVisibility: .visible) {
                if let expected = clearExpected {
                    Button("Xóa \(expected.count) lượt", role: .destructive) {
                        if library.clearListenEvents(expected: expected) { selected.removeAll(); selecting = false }
                        else { message = "Lịch sử đã thay đổi; chưa xóa. Hãy xem lại." }
                        clearExpected = nil
                    }
                }
                Button("Hủy", role: .cancel) { clearExpected = nil }
            } message: { Text("Không thể hoàn tác. Vẫn tiếp tục ghi lượt mới; không xóa nhạc hoặc thống kê.") }
            .confirmationDialog("Tắt lưu lịch sử?", isPresented: Binding(get: { disableExpected != nil }, set: { if !$0 { disableExpected = nil } }), titleVisibility: .visible) {
                if let expected = disableExpected {
                    Button("Tắt và xóa \(expected.count) lượt", role: .destructive) {
                        if library.disableListenEvents(expected: expected) { selected.removeAll(); selecting = false }
                        else { message = "Lịch sử đã thay đổi; chưa tắt hoặc xóa. Hãy xem lại." }
                        disableExpected = nil
                    }
                }
                Button("Hủy", role: .cancel) { disableExpected = nil }
            } message: { Text("Xóa lịch sử đã lưu và ngừng ghi lượt mới; không xóa nhạc hoặc thống kê. Không thể hoàn tác.") }
            .alert("Lịch sử lượt nghe", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng") { message = nil }
            } message: { Text(message ?? "") }
        }
    }

    private func requestRemoval(_ ids: Set<UUID>) {
        guard case .enabled(let events) = library.localListenEventsState,
              let plan = LocalListenEventRemoval.plan(events: events, ids: ids) else {
            message = "Lựa chọn không còn hợp lệ; hãy chọn lại."
            return
        }
        removalPlan = plan
    }
}
