// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import SwiftUI

struct NowPlayingQueueDrawer: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss

    @State private var queueQuery = ""
    @State private var showQueueSave = false
    @State private var showQueueSort = false
    @State private var showQueueBatchRemoval = false
    @State private var confirmClearQueue = false

    var body: some View {
        let needle = LibrarySearch.normalized(queueQuery)
        let displayed = library.queue.filter {
            LibrarySearch.matchesTrack(
                needle: needle,
                title: library.displayTitle($0),
                artist: library.displayArtist($0),
                album: library.displayAlbum($0),
                genre: library.effectiveGenre($0),
                filename: $0.stableID == nil ? $0.id : nil
            )
        }
        NavigationStack {
            List {
                if !needle.isEmpty {
                    Text("Đang lọc \(displayed.count)/\(library.queue.count) mục. Xóa từ khóa để kéo đổi thứ tự.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if library.shuffle {
                    Text("Đang bật phát ngẫu nhiên; thứ tự phát thực tế có thể khác danh sách hiển thị.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if displayed.isEmpty {
                    Text("Không có bài hát trong hàng đợi.")
                        .foregroundStyle(.secondary)
                }
                ForEach(displayed) { track in
                    Button {
                        library.playQueued(track)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            CoverThumbnail(image: library.artwork(for: track.id), size: 40)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .onAppear { library.ensureLocalArtwork(for: track) }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(library.displayTitle(track))
                                    .font(.subheadline.weight(library.current?.id == track.id ? .bold : .regular))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(library.displayArtist(track))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if library.current?.id == track.id {
                                Image(systemName: "waveform")
                                    .foregroundStyle(OnyeDesign.mochyAccent)
                            }
                        }
                    }
                    .moveDisabled(!needle.isEmpty)
                    .deleteDisabled(library.current?.id == track.id)
                }
                .onMove { offsets, destination in
                    guard needle.isEmpty else { return }
                    library.moveQueue(from: offsets, to: destination)
                }
                .onDelete { offsets in
                    let ids = Set(offsets.filter { displayed.indices.contains($0) }.map { displayed[$0].id })
                    library.removeQueueItems(ids: ids)
                }
            }
            .listStyle(.plain)
            .searchable(text: $queueQuery, prompt: "Tìm trong hàng đợi")
            .onDisappear { queueQuery = "" }
            .navigationTitle("Danh sách phát (\(library.queue.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button { confirmClearQueue = true } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Xóa hàng đợi, giữ bài đang phát")
                        .disabled(library.current == nil || library.queue.count <= 1)
                    Button { showQueueBatchRemoval = true } label: { Image(systemName: "checklist") }
                        .accessibilityLabel("Quản lý nhiều bài trong hàng đợi")
                        .disabled(library.current == nil || library.queue.count < 2)
                    Button { showQueueSort = true } label: { Image(systemName: "arrow.up.arrow.down") }
                        .accessibilityLabel("Sắp xếp hàng đợi")
                        .disabled(library.current == nil || library.queue.count < 2)
                    Button { showQueueSave = true } label: { Image(systemName: "text.badge.plus") }
                        .accessibilityLabel("Lưu thành playlist")
                        .disabled(library.queue.isEmpty)
                    EditButton()
                }
            }
            .sheet(isPresented: $showQueueSave) { QueueSavePlaylistView().environmentObject(library) }
            .sheet(isPresented: $showQueueSort) { QueueSortView().environmentObject(library) }
            .sheet(isPresented: $showQueueBatchRemoval) { QueueBatchRemovalView().environmentObject(library) }
            .confirmationDialog("Xóa hàng đợi?", isPresented: $confirmClearQueue, titleVisibility: .visible) {
                Button("Xóa các bài khác", role: .destructive) { library.clearQueueKeepingCurrent() }
                Button("Hủy", role: .cancel) { }
            } message: {
                Text("Giữ bài đang phát, xóa các mục khác khỏi hàng đợi. Tệp nhạc và playlist không bị xóa.")
            }
        }
    }
}
