import AppKit
import ChupCore

/// Thư mục lưu ảnh: mặc định `~/Pictures/Screenshots`, hoặc thư mục người dùng chọn (lưu bằng bookmark sandbox).
@MainActor
final class FolderAccess {
    private let prefs: Preferences
    /// Bật khi thư mục đã chọn không còn dùng được và app phải quay về thư mục mặc định.
    private(set) var didFallBack = false

    init(prefs: Preferences) {
        self.prefs = prefs
    }

    /// Trong sandbox, `Pictures` của container trỏ tới `~/Pictures` thật nhờ entitlement `assets.pictures`.
    var defaultFolder: URL {
        FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Screenshots", isDirectory: true)
    }

    var isUsingCustomFolder: Bool { prefs.saveFolderBookmark != nil }

    func currentFolder() -> URL {
        if let bookmark = prefs.saveFolderBookmark {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: bookmark, options: .withSecurityScope,
                                  relativeTo: nil, bookmarkDataIsStale: &stale),
               directoryExists(url) {
                if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope) {
                    prefs.saveFolderBookmark = fresh
                }
                return url
            }
            prefs.saveFolderBookmark = nil
            didFallBack = true
        }
        let folder = defaultFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Mở hộp chọn thư mục. Trả `true` nếu người dùng đã chọn.
    @discardableResult
    func chooseFolder() -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Chọn"
        panel.message = "Chọn thư mục lưu ảnh chụp"
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url,
              let bookmark = try? url.bookmarkData(options: .withSecurityScope) else { return false }
        prefs.saveFolderBookmark = bookmark
        didFallBack = false
        return true
    }

    func resetToDefault() {
        prefs.saveFolderBookmark = nil
        didFallBack = false
    }

    /// Mở quyền truy cập thư mục (nếu là thư mục bookmark) trong suốt thời gian chạy `body`.
    func withAccess<T>(_ body: (URL) async throws -> T) async rethrows -> T {
        let folder = currentFolder()
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        return try await body(folder)
    }

    private func directoryExists(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }
}
