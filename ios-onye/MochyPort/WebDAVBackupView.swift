import SwiftUI

struct WebDAVUploadDraft {
    let request: URLRequest
    let filename: String
    let host: String
    let bytes: Int
}

struct WebDAVDeleteDraft {
    let filename: String
    let request: URLRequest
    let host: String
}

struct WebDAVFolderDraft {
    let request: URLRequest
    let folder: URL
}

struct WebDAVBackupView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @Binding var downloadedBackup: LibraryBackup?
    @State private var address = ""
    @State private var username = ""
    @State private var password = ""
    @State private var filename = ""
    @State private var lastUploaded: String?
    @State private var uploadedDigest: String?
    @State private var profiles: [WebDAVProfile] = []
    @State private var profilesValid = true
    @State private var profileName = ""
    @State private var saveProfile = false
    @State private var deleteProfile: WebDAVProfile?
    @State private var draft: WebDAVUploadDraft?
    @State private var deleteDraft: WebDAVDeleteDraft?
    @State private var folderDraft: WebDAVFolderDraft?
    @State private var downloaded: LibraryBackup?
    @State private var listedFiles: [WebDAVRemoteBackup]?
    @State private var busy = false
    @State private var task: Task<Void, Never>?
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Máy chủ WebDAV · thử nghiệm") {
                    TextField("URL HTTPS thư mục đã tồn tại", text: $address).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    TextField("Tên đăng nhập", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Mật khẩu hoặc mật khẩu ứng dụng", text: $password)
                    Text("Dùng URL đầy đủ của thư mục WebDAV đã tồn tại, không phải trang đăng nhập; không thêm tên tệp, tài khoản hay token vào URL. Chỉ dùng máy chủ tin cậy và chứng chỉ HTTPS hợp lệ. Mặc định chỉ giữ đăng nhập trong màn hình. Bạn có thể chủ động lưu mật khẩu trong Keychain bằng hồ sơ bên dưới; không đưa vào backup.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Tạo thư mục con Onye Backups") { prepareFolder() }
                    Text("Tạo thư mục con trong thư mục đang nhập, chỉ sau xác nhận. Không tự tạo các thư mục cha.")
                        .font(.caption).foregroundStyle(.secondary)
                }.disabled(busy)
                Section("Hồ sơ kết nối tùy chọn") {
                    Button("Lưu kết nối và mật khẩu") { profileName = ""; saveProfile = true }.disabled(!profilesValid || profiles.count >= WebDAVProfilePolicy.maximum)
                    Text("Tối đa 20 hồ sơ. URL và tên tài khoản lưu trong UserDefaults; mật khẩu lưu Keychain chỉ trên thiết bị này khi đang mở khóa. Không có trong backup JSON. Chỉ lưu khi bạn chọn; chưa thử Keychain trên thiết bị.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if !profilesValid { Text("Không đọc được hồ sơ đã lưu; không tự xóa dữ liệu.").foregroundStyle(.secondary) }
                    else if profiles.isEmpty { Text("Chưa có hồ sơ.").foregroundStyle(.secondary) }
                    ForEach(profiles) { profile in
                        HStack {
                            Button { loadProfile(profile) } label: {
                                VStack(alignment: .leading) {
                                    Text(profile.name)
                                    Text(profile.address).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }.buttonStyle(.borderless)
                            Spacer()
                            Button(role: .destructive) { deleteProfile = profile } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless).accessibilityLabel("Xóa hồ sơ \(profile.name)")
                        }
                    }
                }.disabled(busy)
                Section("Tải bản sao lên") {
                    Button("Chuẩn bị bản sao mới") { prepareUpload() }.disabled(busy)
                    if let name = lastUploaded {
                        Text("Tên tệp máy chủ báo đã nhận:")
                        Text(name).textSelection(.enabled).font(.caption)
                        Button("Dùng tên này để tải về") { filename = name }
                        if uploadedDigest != nil {
                            Button("Đọc lại và kiểm tra nội dung") { verifyUpload(name) }
                        }
                    }
                    Text("Mỗi lần tạo tên ngẫu nhiên mới và gửi If-None-Match: *. Nếu máy chủ bỏ qua điều kiện thì không thể bảo đảm chống ghi đè; kiểm tra máy chủ. Không tự đồng bộ hoặc tự xóa tệp.")
                        .font(.footnote).foregroundStyle(.secondary)
                }.disabled(busy)
                Section("Danh sách bản sao trên máy chủ") {
                    Button("Tải danh sách WebDAV") { startListing() }.disabled(busy)
                    if let files = listedFiles {
                        Text("\(files.count) tên tệp phù hợp; dữ liệu có thể đã thay đổi trên máy chủ. Chỉ hiện tài nguyên được server xác nhận không phải thư mục. Dung lượng/ngày là do máy chủ báo.")
                            .font(.footnote).foregroundStyle(.secondary)
                        if files.isEmpty { Text("Không có tên phù hợp trong kết quả.").foregroundStyle(.secondary) }
                        ForEach(files) { file in
                            HStack {
                                Button { filename = file.name; downloaded = nil } label: {
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text(file.name).font(.caption)
                                            if let bytes = file.bytes { Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)).font(.caption2).foregroundStyle(.secondary) }
                                            if let date = file.modified { Text(date.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(.secondary) }
                                        }
                                        Spacer(); Image(systemName: "arrow.down.circle")
                                    }
                                }.buttonStyle(.borderless)
                                Button(role: .destructive) { prepareDelete(file.name) } label: { Image(systemName: "trash") }
                                    .buttonStyle(.borderless).accessibilityLabel("Xóa bản sao \(file.name) trên máy chủ")
                            }
                        }
                    }
                    Text("Chỉ đọc thư mục đang nhập (PROPFIND Depth 1), tối đa 2 MB, 5.000 phản hồi và 1.000 tên phù hợp; vượt giới hạn sẽ báo lỗi, không hiện kết quả thiếu. Không sử dụng URL do máy chủ trả về để gửi mật khẩu.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("Xóa từ xa: đọc ETag mạnh trước, xác nhận riêng rồi gửi If-Match; một số máy chủ có thể bỏ qua điều kiện hoặc kiểm tra không nguyên tử. Chỉ xóa khi tin cậy máy chủ; không thể hoàn tác.")
                        .font(.footnote).foregroundStyle(.secondary)
                }.disabled(busy)
                Section("Tải bản sao về") {
                    TextField("Tên tệp Onye trên WebDAV", text: $filename).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Tải và kiểm tra bản sao") { startDownload() }.disabled(busy)
                    if let backup = downloaded {
                        let preview = BackupRestorePreview.make(from: backup, availableIDs: Set(library.tracks.map(\.id)))
                        Text("Bản sao hợp lệ: \(preview.playlists) playlist · \(preview.favorites) yêu thích · \(preview.missingLocalFiles) tệp tham chiếu chưa có.")
                        Button("Tiếp tục khôi phục") {
                            downloadedBackup = backup
                            downloaded = nil
                            dismiss()
                        }.disabled(busy)
                        Button("Bỏ bản đã tải") { downloaded = nil }.disabled(busy)
                    }
                    Text("Chỉ nhận tên onye-backup-UUID.json do tính năng này tạo. Sau khi tải, cần xác nhận riêng trước khi thay dữ liệu; sẽ có bản hoàn tác tạm trong màn sao lưu nếu tạo được.")
                        .font(.footnote).foregroundStyle(.secondary)
                }.disabled(busy)
                Section {
                    Text("JSON không mã hóa: máy chủ có thể đọc tên bài, playlist, lời và lịch sử. Không chứa tệp nhạc, ảnh bìa riêng hay mật khẩu. Tối đa 10 MB, không tải nền, không theo redirect. Lỗi hoặc hủy sau khi gửi PUT không chứng minh máy chủ chưa ghi; kiểm tra tệp trước khi thử lại.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if busy { ProgressView("Đang kết nối…"); Button("Hủy thao tác") { task?.cancel() } }
                }
            }
            .navigationTitle("WebDAV")
            .toolbar { Button("Đóng") { dismiss() }.disabled(busy) }
            .interactiveDismissDisabled(busy)
            .onChange(of: address) { _ in clearRemoteSnapshot() }
            .onChange(of: username) { _ in clearRemoteSnapshot() }
            .onChange(of: password) { _ in clearRemoteSnapshot() }
            .onChange(of: filename) { _ in downloaded = nil }
            .onAppear { refreshProfiles() }
            .onDisappear { password = "" }
            .confirmationDialog("Tải bản sao lên máy chủ?", isPresented: Binding(get: { draft != nil }, set: { if !$0 { draft = nil } }), titleVisibility: .visible) {
                if let frozen = draft {
                    Button("Tải bản sao mới") { draft = nil; startUpload(frozen) }
                }
                Button("Hủy", role: .cancel) { draft = nil }
            } message: {
                if let frozen = draft { Text("Gửi JSON không mã hóa (\(frozen.bytes) byte) tới \(frozen.host) với tên \(frozen.filename). Không gồm nhạc hoặc ảnh bìa riêng.") }
            }
            .alert("Lưu hồ sơ WebDAV", isPresented: $saveProfile) {
                TextField("Tên hồ sơ", text: $profileName)
                Button("Lưu mật khẩu trong Keychain") { createProfile() }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Lưu URL, tên tài khoản và mật khẩu hiện tại trên thiết bị này. Không tự kiểm tra đăng nhập trước khi lưu.") }
            .confirmationDialog("Xóa hồ sơ đã lưu?", isPresented: Binding(get: { deleteProfile != nil }, set: { if !$0 { deleteProfile = nil } }), titleVisibility: .visible) {
                if let profile = deleteProfile {
                    Button("Xóa hồ sơ và mật khẩu", role: .destructive) {
                        do { try WebDAVProfileStore.delete(profile); refreshProfiles(); message = "Đã xóa hồ sơ và mật khẩu khỏi Keychain." }
                        catch { message = "Không thể xóa hồ sơ; hãy thử lại khi thiết bị đã mở khóa." }
                        deleteProfile = nil
                    }
                }
                Button("Hủy", role: .cancel) { deleteProfile = nil }
            } message: { Text("Không xóa bản sao trên máy chủ; thông tin đã nạp trong màn hình vẫn còn đến khi đóng hoặc sửa.") }
            .confirmationDialog("Tạo thư mục trên máy chủ?", isPresented: Binding(get: { folderDraft != nil }, set: { if !$0 { folderDraft = nil } }), titleVisibility: .visible) {
                if let frozen = folderDraft {
                    Button("Tạo thư mục") { folderDraft = nil; createFolder(frozen) }
                }
                Button("Hủy", role: .cancel) { folderDraft = nil }
            } message: { Text("Tạo thư mục con ‘Onye Backups’ trong thư mục hiện tại. Nếu máy chủ báo tạo thành công, Onye sẽ chuyển sang thư mục mới.") }
            .confirmationDialog("Xóa bản sao trên máy chủ?", isPresented: Binding(get: { deleteDraft != nil }, set: { if !$0 { deleteDraft = nil } }), titleVisibility: .visible) {
                if let frozen = deleteDraft {
                    Button("Xóa vĩnh viễn", role: .destructive) { deleteDraft = nil; deleteRemote(frozen) }
                }
                Button("Hủy", role: .cancel) { deleteDraft = nil }
            } message: {
                if let frozen = deleteDraft {
                    Text("Xóa \(frozen.filename) trên \(frozen.host). Không thể hoàn tác. Onye gửi If-Match theo ETag vừa đọc, nhưng máy chủ có thể bỏ qua hoặc không kiểm tra nguyên tử; tệp mới hơn vẫn có thể bị xóa.")
                }
            }
            .alert("WebDAV", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }

    private func refreshProfiles() {
        do { profiles = try WebDAVProfileStore.load(); profilesValid = true }
        catch { profiles = []; profilesValid = false }
    }

    private func createProfile() {
        guard let connection = WebDAVBackupPolicy.connection(address: address, username: username, password: password) else {
            message = "URL hoặc thông tin đăng nhập không hợp lệ; chưa lưu."; return
        }
        do { _ = try WebDAVProfileStore.create(name: profileName, connection: connection); refreshProfiles(); message = "Đã lưu hồ sơ và mật khẩu trên thiết bị." }
        catch { message = "Không thể lưu: tên không hợp lệ, đủ 20 hồ sơ hoặc Keychain không khả dụng." }
    }

    private func loadProfile(_ profile: WebDAVProfile) {
        do {
            let secret = try WebDAVProfileStore.password(for: profile)
            address = profile.address; username = profile.username; password = secret
            clearRemoteSnapshot()
        } catch { message = "Không thể nạp hồ sơ hoặc mật khẩu; hãy kiểm tra Keychain và trạng thái mở khóa." }
    }

    private func clearRemoteSnapshot() {
        listedFiles = nil
        downloaded = nil
        lastUploaded = nil
        uploadedDigest = nil
        deleteDraft = nil
        folderDraft = nil
    }

    private func prepareFolder() {
        guard let connection = WebDAVBackupPolicy.connection(address: address, username: username, password: password),
              let request = WebDAVMutationPolicy.request(connection: connection, method: "MKCOL"),
              let folder = WebDAVMutationPolicy.folderURL(connection) else {
            message = "URL hoặc thông tin đăng nhập không hợp lệ."; return
        }
        folderDraft = WebDAVFolderDraft(request: request, folder: folder)
    }

    private func createFolder(_ frozen: WebDAVFolderDraft) {
        busy = true
        task = Task {
            defer { busy = false; task = nil }
            do {
                let response = try await WebDAVControlTransfer().start(frozen.request)
                if response.status == 201 {
                    address = frozen.folder.absoluteString
                    message = "Máy chủ báo đã tạo thư mục; đã chuyển URL sang thư mục mới."
                } else if response.status == 405 {
                    message = "Máy chủ báo 405: thư mục có thể đã tồn tại hoặc lệnh không được phép; chưa đổi URL. Hãy tự kiểm tra."
                } else {
                    message = "Máy chủ trả HTTP \(response.status); không xác nhận đã tạo thư mục, chưa đổi URL."
                }
            } catch { message = "Không xác nhận được kết quả; máy chủ có thể đã tạo thư mục. Hãy kiểm tra trước khi thử lại." }
        }
    }

    private func prepareDelete(_ name: String) {
        guard let connection = WebDAVBackupPolicy.connection(address: address, username: username, password: password),
              let request = WebDAVMutationPolicy.request(connection: connection, method: "HEAD", filename: name),
              let host = connection.directory.host else { message = "Kết nối hoặc tên tệp không hợp lệ."; return }
        busy = true
        task = Task {
            defer { busy = false; task = nil }
            do {
                let response = try await WebDAVControlTransfer().start(request)
                guard response.status == 200, let etag = response.etag,
                      let deletion = WebDAVMutationPolicy.request(connection: connection, method: "DELETE", filename: name, etag: etag) else {
                    message = "Không lấy được ETag mạnh (HTTP \(response.status)); Onye không gửi lệnh xóa."; return
                }
                deleteDraft = WebDAVDeleteDraft(filename: name, request: deletion, host: host)
            } catch { message = "Không kiểm tra được tệp; chưa gửi lệnh xóa." }
        }
    }

    private func deleteRemote(_ frozen: WebDAVDeleteDraft) {
        busy = true
        task = Task {
            defer { busy = false; task = nil; listedFiles = nil }
            do {
                let response = try await WebDAVControlTransfer().start(frozen.request)
                if (200...299).contains(response.status) {
                    downloaded = nil
                    if lastUploaded == frozen.filename { lastUploaded = nil; uploadedDigest = nil }
                    message = "Máy chủ báo đã nhận lệnh xóa (HTTP \(response.status)); hãy tải lại danh sách để kiểm tra. Với HTTP 202, việc xóa có thể chưa hoàn thành."
                } else if response.status == 412 {
                    message = "Máy chủ báo điều kiện không khớp (412); hãy tải lại danh sách và kiểm tra."
                } else { message = "Máy chủ trả HTTP \(response.status); hãy tải lại danh sách để kiểm tra." }
            } catch { message = "Không xác nhận được kết quả; máy chủ có thể đã xóa tệp. Hãy tải lại danh sách trước khi thử tiếp." }
        }
    }

    private func startListing() {
        guard let connection = WebDAVBackupPolicy.connection(address: address, username: username, password: password),
              let request = WebDAVBackupPolicy.listingRequest(connection: connection) else {
            message = "URL hoặc thông tin đăng nhập không hợp lệ."; return
        }
        listedFiles = nil
        busy = true
        task = Task {
            defer { busy = false; task = nil }
            do {
                listedFiles = try await WebDAVBackupClient.list(request, directory: connection.directory)
            } catch {
                message = "Không đọc được danh sách WebDAV: kiểm tra URL thư mục, quyền PROPFIND, định dạng XML và giới hạn dung lượng/số mục."
            }
        }
    }

    private func prepareUpload() {
        guard let connection = WebDAVBackupPolicy.connection(address: address, username: username, password: password) else {
            message = "URL hoặc thông tin đăng nhập không hợp lệ. Chỉ hỗ trợ HTTPS, không có thông tin đăng nhập trong URL."; return
        }
        do {
            let data = try library.makeBackup()
            let name = WebDAVBackupPolicy.filename(UUID())
            guard let request = WebDAVBackupPolicy.request(connection: connection, filename: name, method: "PUT", data: data),
                  let host = connection.directory.host else { message = "Không thể chuẩn bị yêu cầu."; return }
            draft = WebDAVUploadDraft(request: request, filename: name, host: host, bytes: data.count)
        } catch { message = "Không thể tạo bản sao lưu trong giới hạn 10 MB." }
    }

    private func startUpload(_ frozen: WebDAVUploadDraft) {
        busy = true
        task = Task {
            defer { busy = false; task = nil }
            do {
                try await WebDAVBackupClient.upload(frozen.request)
                lastUploaded = frozen.filename
                uploadedDigest = frozen.request.httpBody.map { WebDAVBackupVerification.sha256($0) }
                message = "Máy chủ báo đã nhận. Có thể đọc lại để so sánh nội dung; hiện chưa xác minh."
            } catch WebDAVPutTransfer.Failure.rejected(let code) where code == 412 || code == 409 {
                message = "Máy chủ từ chối điều kiện ghi hoặc báo xung đột (\(code)); chưa xác minh nội dung trên máy chủ."
            } catch {
                message = "Không xác nhận được việc tải lên. Máy chủ có thể đã ghi tệp \(frozen.filename); hãy kiểm tra trước khi thử lại."
            }
        }
    }

    private func verifyUpload(_ name: String) {
        guard let digest = uploadedDigest,
              let connection = WebDAVBackupPolicy.connection(address: address, username: username, password: password),
              let request = WebDAVBackupPolicy.request(connection: connection, filename: name, method: "GET") else {
            message = "Thông tin kết nối hoặc dữ liệu kiểm tra không còn hợp lệ."; return
        }
        busy = true
        task = Task {
            defer { busy = false; task = nil }
            do {
                let data = try await WebDAVBackupClient.downloadData(request)
                let same = await Task.detached(priority: .utility) { WebDAVBackupVerification.matches(data, expected: digest) }.value
                if Task.isCancelled { message = "Đã hủy kiểm tra."; return }
                message = same ? "Nội dung tải lại khớp SHA-256 với bản vừa gửi tại thời điểm kiểm tra. Tệp vẫn có thể thay đổi sau đó." : "Nội dung tải lại không khớp bản vừa gửi. Không nên dựa vào bản sao này."
            } catch { message = "Không thể đọc lại tệp để kiểm tra. Máy chủ có thể đã ghi; hãy kiểm tra thủ công." }
        }
    }

    private func startDownload() {
        guard let connection = WebDAVBackupPolicy.connection(address: address, username: username, password: password),
              let request = WebDAVBackupPolicy.request(connection: connection, filename: filename.trimmingCharacters(in: .whitespacesAndNewlines), method: "GET") else {
            message = "URL, thông tin đăng nhập hoặc tên tệp không hợp lệ."; return
        }
        downloaded = nil
        busy = true
        task = Task {
            defer { busy = false; task = nil }
            do {
                downloaded = try await WebDAVBackupClient.download(request)
                message = "Đã tải và kiểm tra cấu trúc bản sao. Chưa thay đổi dữ liệu trên máy."
            } catch { message = "Không thể tải hoặc bản sao không hợp lệ. Kiểm tra máy chủ, quyền, tên tệp và giới hạn 10 MB." }
        }
    }
}
