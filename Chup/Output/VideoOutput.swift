import AppKit
import ChupCore

/// Đưa video vừa quay ra ngoài: đặt tên "Quay …", chuyển vào thư mục lưu, copy file, xoá file tạm.
@MainActor
final class VideoOutput {
    private let prefs: Preferences
    let folders: FolderAccess

    init(prefs: Preferences, folders: FolderAccess) {
        self.prefs = prefs
        self.folders = folders
    }

    /// Đổi tên file tạm theo giờ bắt đầu quay; `autoSave` bật thì chuyển vào thư mục lưu.
    /// Không ném lỗi: lỗi chuyển file được trả trong `OutputResult.error`, file tạm vẫn giữ (`fileURL == nil`).
    func deliver(_ temp: URL, startedAt date: Date) async -> (url: URL, result: OutputResult) {
        let base = FileNamer.baseName(for: date, prefix: "Quay")
        let named = FileNamer.uniqueURL(in: temp.deletingLastPathComponent(), base: base, ext: "mp4")
        let url = (try? FileManager.default.moveItem(at: temp, to: named)) != nil ? named : temp
        guard prefs.autoSave else { return (url, OutputResult(fileURL: nil, error: nil)) }
        let result = await save(url)
        return (result.fileURL ?? url, result)
    }

    /// Chuyển file (đang ở thư mục tạm) vào thư mục lưu, giữ tên.
    func save(_ url: URL) async -> OutputResult {
        do {
            let dest = try await folders.withAccess { folder in
                let base = url.deletingPathExtension().lastPathComponent
                let dest = FileNamer.uniqueURL(in: folder, base: base, ext: url.pathExtension)
                try FileManager.default.moveItem(at: url, to: dest)
                return dest.resolvingSymlinksInPath()
            }
            return OutputResult(fileURL: dest, error: nil)
        } catch {
            return OutputResult(fileURL: nil, error: error)
        }
    }

    /// GIF của clip (hoặc một đoạn) vào thư mục lưu, tên theo clip. Trả về file và số khung.
    func saveGIF(of url: URL, range: ClosedRange<Double>?,
                 progress: @escaping @Sendable (Double) -> Void) async throws -> (URL, Int) {
        let base = Self.baseName(of: url) + (range == nil ? "" : " (cắt)")
        return try await folders.withAccess { folder in
            let dest = FileNamer.uniqueURL(in: folder, base: base, ext: "gif")
            let frames = try await VideoExporter.exportGIF(url: url, range: range, to: dest, progress: progress)
            return (dest.resolvingSymlinksInPath(), frames)
        }
    }

    /// Đoạn đã cắt thành file MP4 mới "… (cắt).mp4" trong thư mục lưu; file gốc giữ nguyên.
    func saveTrimmedMP4(of url: URL, range: ClosedRange<Double>,
                        progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let base = Self.baseName(of: url) + " (cắt)"
        return try await folders.withAccess { folder in
            let dest = FileNamer.uniqueURL(in: folder, base: base, ext: "mp4")
            try await VideoExporter.exportMP4(url: url, range: range, to: dest, progress: progress)
            return dest.resolvingSymlinksInPath()
        }
    }

    /// Tên clip bỏ đuôi " (cắt)" để cắt lại không thành "(cắt) (cắt)".
    private static func baseName(of url: URL) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        return name.hasSuffix(" (cắt)") ? String(name.dropLast(" (cắt)".count)) : name
    }

    /// Đưa chính file vào clipboard (dán được vào Finder, Slack, Jira).
    func copyFile(_ url: URL) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([url as NSURL])
    }

    func isTemporary(_ url: URL) -> Bool {
        url.resolvingSymlinksInPath().path.hasPrefix(ScreenRecorder.temporaryFolder.resolvingSymlinksInPath().path)
    }

    /// Xoá mọi clip chưa lưu (gọi khi mở và khi thoát app).
    static func cleanUpTemporary() {
        try? FileManager.default.removeItem(at: ScreenRecorder.temporaryFolder)
    }
}
