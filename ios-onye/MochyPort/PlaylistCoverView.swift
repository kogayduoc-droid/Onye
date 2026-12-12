import SwiftUI
import UniformTypeIdentifiers

struct PlaylistCoverThumbnail: View {
    @EnvironmentObject private var library: LocalLibrary
    let playlist: LocalPlaylist
    let size: CGFloat
    @State private var image: UIImage?

    private var hue: Double {
        Double(playlist.id.uuidString.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) % 360 }) / 360
    }
    var body: some View {
        let style = PlaylistCoverStyle.effective(playlist.coverStyle)
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.13).fill(
                LinearGradient(colors: [Color(hue: hue, saturation: 0.5, brightness: 0.85),
                                        Color(hue: hue, saturation: 0.7, brightness: 0.30)],
                               startPoint: .topLeading, endPoint: .bottomTrailing))
            if style == .bloom {
                Circle().stroke(.white.opacity(0.32), lineWidth: size * 0.13).padding(size * 0.19)
                Circle().fill(.white.opacity(0.16)).frame(width: size * 0.25, height: size * 0.25)
            } else if style == .backdrop {
                RoundedRectangle(cornerRadius: size * 0.12).fill(.white.opacity(0.22)).frame(width: size * 0.48, height: size * 0.48).rotationEffect(.degrees(35))
            }
            if style == .photo, let image = image {
                Image(uiImage: image).resizable().scaledToFill().frame(width: size, height: size).clipped()
            } else {
                Image(systemName: "music.note.list").font(.system(size: size * 0.28, weight: .semibold)).foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.13))
        .accessibilityLabel("Ảnh bìa playlist")
        .task(id: "\(playlist.id.uuidString)-\(playlist.coverStyle ?? "")-\(library.playlistCoverRevision)") {
            image = nil
            guard style == .photo, let data = await library.playlistCoverData(playlist.id), !Task.isCancelled else { return }
            image = UIImage(data: data)
        }
    }
}

struct PlaylistCoverEditorView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let playlistID: UUID
    @State private var importing = false
    @State private var reading = false
    @State private var target: LocalPlaylist?
    @State private var expected: PlaylistCoverToken = .missing
    @State private var pendingImage: Data?
    @State private var confirmDelete = false
    @State private var message: String?
    @State private var exporting = false
    @State private var document = CoverExportDocument(data: Data())

    var body: some View {
        NavigationStack {
            Form {
                if let playlist = library.playlists.first(where: { $0.id == playlistID }) {
                    Section("Xem trước") {
                        HStack { Spacer(); PlaylistCoverThumbnail(playlist: playlist, size: 180).environmentObject(library); Spacer() }
                        Text(playlist.name)
                        Text("Nếu ảnh tùy chọn bị thiếu hoặc hỏng, bìa mặc định sẽ hiển thị.").font(.footnote).foregroundStyle(.secondary)
                    }
                    Section("Bìa tạo sẵn") {
                        ForEach(PlaylistCoverStyle.allCases.filter { $0 != .photo }) { style in
                            Button {
                                if !library.setPlaylistCoverStyle(style, id: playlistID) { message = "Không thể lưu kiểu bìa." }
                            } label: {
                                HStack {
                                    Text(style.label)
                                    Spacer()
                                    if PlaylistCoverStyle.effective(playlist.coverStyle) == style { Image(systemName: "checkmark") }
                                }
                            }.disabled(reading)
                        }
                        Text("Kiểu tạo sẵn là bản đơn giản trên iOS, không sao chép chính xác bìa Android và không lấy màu từ bài hát.").font(.footnote).foregroundStyle(.secondary)
                    }
                    Section("Ảnh riêng") {
                        Button(reading ? "Đang đọc ảnh…" : "Chọn ảnh") {
                            target = playlist
                            expected = library.playlistCoverToken(playlistID)
                            if expected == .unreadable { message = "Ảnh đã lưu không đọc được; không tự ghi đè để tránh mất dữ liệu." }
                            else { importing = true }
                        }.disabled(reading)
                        Button("Dùng ảnh đã lưu") {
                            let token = library.playlistCoverToken(playlistID)
                            if case .bytes(let bytes) = token {
                                if !library.setPlaylistCoverPhoto(bytes, id: playlistID, expected: token, expectedPlaylist: playlist) { message = "Không thể dùng ảnh đã lưu." }
                            } else { message = "Không có ảnh hợp lệ đã lưu." }
                        }.disabled(reading)
                        Button("Xuất ảnh đã lưu") {
                            if case .bytes(let bytes) = library.playlistCoverToken(playlistID), UIImage(data: bytes) != nil {
                                document = CoverExportDocument(data: bytes); exporting = true
                            } else { message = "Không có ảnh hợp lệ để xuất." }
                        }.disabled(reading)
                        Button("Xóa ảnh đã lưu", role: .destructive) {
                            target = playlist
                            expected = library.playlistCoverToken(playlistID)
                            if case .bytes = expected { confirmDelete = true }
                            else { message = "Không có ảnh đọc được để xóa." }
                        }.disabled(reading)
                        Text("Ảnh nhập tối đa 8 MB, được thu nhỏ tối đa 600 px và lưu JPEG tối đa 2 MB trong Onye. Đổi sang kiểu tạo sẵn không xóa ảnh. Bản sao lưu JSON chỉ lưu kiểu, không chứa ảnh; hãy xuất ảnh riêng. Xóa playlist giữ lại ảnh để tránh mất ảnh khi khôi phục, có thể để tệp mồ côi.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else { Text("Playlist không còn tồn tại.").foregroundStyle(.secondary) }
            }
            .navigationTitle("Bìa playlist")
            .toolbar { Button("Đóng") { dismiss() }.disabled(reading) }
            .interactiveDismissDisabled(reading)
            .fileImporter(isPresented: $importing, allowedContentTypes: [.image], allowsMultipleSelection: false) { result in
                do {
                    guard let url = try result.get().first else { return }
                    reading = true
                    Task {
                        defer { reading = false }
                        do {
                            let image = try await Task.detached(priority: .userInitiated) { () throws -> Data in
                                let data = try CoverOverrideStore.readImage(url)
                                guard let image = LocalLibrary.thumbnailJPEG(data), image.count <= CoverOverrideStore.maximumOutputBytes else { throw CocoaError(.fileReadCorruptFile) }
                                return image
                            }.value
                            pendingImage = image
                        } catch BoundedFileReader.Failure.tooLarge { message = "Ảnh lớn hơn 8 MB." }
                        catch { message = "Không thể đọc ảnh hoặc định dạng không hỗ trợ." }
                    }
                } catch { message = "Không thể chọn ảnh." }
            }
            .confirmationDialog("Lưu ảnh bìa này?", isPresented: Binding(get: { pendingImage != nil }, set: { if !$0 { pendingImage = nil } }), titleVisibility: .visible) {
                if let photo = pendingImage, let playlist = target {
                    Button("Lưu ảnh") {
                        if !library.setPlaylistCoverPhoto(photo, id: playlistID, expected: expected, expectedPlaylist: playlist) {
                            message = "Playlist hoặc ảnh cũ đã thay đổi, hoặc không thể lưu; hãy chọn lại."
                        }
                        pendingImage = nil; target = nil
                    }
                }
                Button("Hủy", role: .cancel) { pendingImage = nil; target = nil }
            } message: { Text("Ảnh cũ của playlist này sẽ bị thay thế, không thể hoàn tác. Ảnh sẽ được chuyển thành JPEG thu nhỏ.") }
            .confirmationDialog("Xóa ảnh bìa đã lưu?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Xóa ảnh", role: .destructive) {
                    if let playlist = target, library.deletePlaylistCoverPhoto(playlistID, expected: expected, expectedPlaylist: playlist) { message = "Đã xóa ảnh." }
                    else { message = "Playlist hoặc ảnh đã thay đổi, hoặc không thể xóa." }
                    target = nil
                }
                Button("Hủy", role: .cancel) { target = nil }
            } message: { Text("Xóa ảnh riêng, không thể hoàn tác. Nếu đang dùng ảnh riêng, playlist trở về kiểu mặc định.") }
            .fileExporter(isPresented: $exporting, document: document, contentType: .jpeg, defaultFilename: "onye-playlist-cover.jpg") { result in
                if case .failure = result { message = "Không thể xuất ảnh." }
            }
            .alert("Bìa playlist", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}
