import AppKit
import ChupCore

struct OutputResult {
    let fileURL: URL?
    let error: Error?
}

/// Đưa ảnh chụp ra ngoài: clipboard, file trên đĩa và âm thanh chụp.
@MainActor
final class OutputService {
    private let prefs: Preferences
    let folders: FolderAccess
    private static let soundPath =
        "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif"

    init(prefs: Preferences, folders: FolderAccess) {
        self.prefs = prefs
        self.folders = folders
    }

    static func playSound() {
        NSSound(contentsOfFile: soundPath, byReference: true)?.play()
    }

    /// Không ném lỗi: lỗi ghi file được trả trong `OutputResult.error`.
    func deliver(_ image: CGImage) async -> OutputResult {
        if prefs.playSound { Self.playSound() }
        if prefs.copyToClipboard {
            copyToClipboard(image)
        }
        guard prefs.autoSave else { return OutputResult(fileURL: nil, error: nil) }
        return await saveFile(image)
    }

    /// Lưu ảnh vào thư mục lưu hiện tại theo định dạng trong Cài đặt.
    func saveFile(_ image: CGImage) async -> OutputResult {
        let format = prefs.format
        let base = FileNamer.baseName(for: Date())
        do {
            let url = try await folders.withAccess { folder in
                let url = FileNamer.uniqueURL(in: folder, base: base, ext: format.fileExtension)
                // Mã hoá và ghi ngoài luồng chính để không làm giật giao diện với ảnh 5K.
                try await Task.detached(priority: .userInitiated) {
                    try ImageEncoder.data(from: image, format: format).write(to: url, options: .atomic)
                }.value
                // Pictures trong container là liên kết tượng trưng; trả đường dẫn thật cho lịch sử và Finder.
                return url.resolvingSymlinksInPath()
            }
            return OutputResult(fileURL: url, error: nil)
        } catch {
            return OutputResult(fileURL: nil, error: error)
        }
    }

    /// Xoá file đã xuất (cần quyền thư mục nếu là thư mục người dùng chọn).
    func deleteFile(_ url: URL) async throws {
        try await folders.withAccess { _ in try FileManager.default.removeItem(at: url) }
    }

    func copyToClipboard(_ image: CGImage) {
        let pb = NSPasteboard.general
        pb.clearContents()
        if let png = try? ImageEncoder.data(from: image, format: .png) {
            pb.setData(png, forType: .png)
        }
        let size = NSSize(width: image.width, height: image.height)
        if let tiff = NSImage(cgImage: image, size: size).tiffRepresentation {
            pb.setData(tiff, forType: .tiff)
        }
    }
}
