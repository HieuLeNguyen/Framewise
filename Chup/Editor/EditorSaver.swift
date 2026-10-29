import AppKit
import ChupCore

/// Xuất ảnh đã sửa: ghi đè file đã chụp, clipboard, lịch sử.
@MainActor
final class EditorSaver {
    private let state: EditorState
    private let history: HistoryStore
    private let output: OutputService
    private let prefs: Preferences
    private let renderer = AnnotationRenderer()

    init(state: EditorState, history: HistoryStore, output: OutputService, prefs: Preferences) {
        self.state = state
        self.history = history
        self.output = output
        self.prefs = prefs
    }

    func render() -> CGImage? { renderer.render(state.document, base: state.base) }

    func copy() {
        guard let image = render() else { return }
        output.copyToClipboard(image)
    }

    /// Trả `true` khi đã ghi được file. Không ghi được file thì clipboard và lịch sử vẫn được cập nhật.
    @discardableResult
    func save(forceNewFile: Bool = false) async -> Bool {
        guard !state.readOnly, let image = render() else { return false }
        var written: URL?
        do {
            written = try await output.folders.withAccess { folder -> URL in
                let target: URL
                let format: ImageFormat
                if !forceNewFile, let path = state.item.exportedPath {
                    target = URL(fileURLWithPath: path)
                    format = target.pathExtension.lowercased() == "png" ? .png : .jpg
                } else {
                    format = prefs.format
                    target = FileNamer.uniqueURL(in: folder, base: FileNamer.baseName(for: Date()), ext: format.fileExtension)
                }
                let data = try ImageEncoder.data(from: image, format: format)
                try data.write(to: target, options: .atomic)
                return target.resolvingSymlinksInPath()
            }
            state.saveError = nil
        } catch {
            state.saveError = "Không lưu được file: \(error.localizedDescription)"
        }
        if prefs.copyToClipboard { output.copyToClipboard(image) }
        try? await history.saveEdited(id: state.item.id, rendered: image, document: state.document, exportedURL: written)
        state.markSaved(exportedPath: written?.path)
        return written != nil
    }

    /// File tạm của ảnh hiện tại để kéo-thả (đúng ảnh đang thấy, kể cả khi chưa lưu).
    func temporaryFile() -> URL? {
        guard let image = render() else { return nil }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Kéo thả", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = state.item.exportedPath.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent }
            ?? FileNamer.baseName(for: Date())
        let url = dir.appendingPathComponent("\(name).png")
        guard let data = try? ImageEncoder.data(from: image, format: .png), (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        return url
    }
}

/// Nút "Kéo": kéo ra ngoài để thả ảnh đã sửa thành file.
final class DragSourceView: NSView, NSDraggingSource {
    var makeFile: (() -> URL?)?
    var makeThumbnail: (() -> NSImage?)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.separatorColor.cgColor
        let label = NSTextField(labelWithString: "⠿ Kéo")
        label.translatesAutoresizingMaskIntoConstraints = false
        label.textColor = .secondaryLabelColor
        addSubview(label)
        NSLayoutConstraint.activate([label.centerXAnchor.constraint(equalTo: centerXAnchor),
                                     label.centerYAnchor.constraint(equalTo: centerYAnchor)])
    }

    required init?(coder: NSCoder) { fatalError("không dùng") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

    override func mouseDragged(with event: NSEvent) {
        guard let url = makeFile?() else { return }
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        let image = makeThumbnail?() ?? NSImage(systemSymbolName: "photo", accessibilityDescription: nil) ?? NSImage()
        let size = CGSize(width: 120, height: 120 * image.size.height / max(image.size.width, 1))
        let p = convert(event.locationInWindow, from: nil)
        item.setDraggingFrame(CGRect(x: p.x - size.width / 2, y: p.y - size.height / 2, width: size.width, height: size.height), contents: image)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }
}
