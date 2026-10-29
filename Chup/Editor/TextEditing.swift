import AppKit
import ChupCore

/// Ô gõ chữ trên canvas. Dùng NSTextView thật để bộ gõ tiếng Việt (Telex/VNI) hoạt động.
final class AnnotationTextView: NSTextView {
    var onFinish: (() -> Void)?

    override func cancelOperation(_ sender: Any?) { onFinish?() }

    override func keyDown(with event: NSEvent) {
        // ⌘Enter kết thúc; Enter thường xuống dòng.
        if event.keyCode == 36, event.modifierFlags.contains(.command) { onFinish?(); return }
        super.keyDown(with: event)
    }
}

extension CanvasView {
    var isEditingText: Bool { textEditor != nil }

    /// Bắt đầu gõ ở điểm nguồn `p`, hoặc sửa một nét chữ có sẵn.
    func beginTextEditing(at p: CGPoint, existing: Annotation? = nil) {
        finishTextEditing()
        guard !state.readOnly else { return }
        let style = existing?.style ?? state.styleForNewAnnotation()
        var origin = p
        var string = ""
        if let existing, case let .text(o, s) = existing.kind {
            origin = o
            string = s
            excludedID = existing.id
            state.selection = existing.id
        } else {
            state.selection = nil
        }

        let tv = AnnotationTextView(frame: .zero)
        tv.isRichText = false
        tv.allowsUndo = true
        tv.drawsBackground = false
        tv.textContainerInset = .zero
        tv.textContainer?.lineFragmentPadding = 0
        tv.isHorizontallyResizable = true
        tv.isVerticallyResizable = true
        tv.textContainer?.widthTracksTextView = false
        tv.textContainer?.containerSize = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.font = TextLayout.font(size: CGFloat(style.fontSize) * viewport.zoom) as NSFont
        tv.textColor = style.textBackground == .solid ? NSColor(cgColor: AnnotationRenderer.contrastingText(on: style.color)) : NSColor(cgColor: style.color.cgColor)
        tv.insertionPointColor = .controlAccentColor
        tv.wantsLayer = true
        tv.layer?.borderColor = NSColor.controlAccentColor.cgColor
        tv.layer?.borderWidth = 1
        if style.textBackground == .solid { tv.layer?.backgroundColor = style.color.cgColor }
        tv.string = string
        tv.onFinish = { [weak self] in self?.finishTextEditing() }
        let observer = NotificationCenter.default.addObserver(forName: NSText.didChangeNotification, object: tv, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.layoutTextEditor() }
        }
        textEditor = TextEditorSession(view: tv, origin: origin, existing: existing, style: style, observer: observer)

        addSubview(tv)
        layoutTextEditor()
        window?.makeFirstResponder(tv)
        tv.selectAll(nil)
        needsDisplay = true
    }

    /// Ô gõ giữ góc trên-trái tại điểm gốc, co giãn theo nội dung.
    func layoutTextEditor() {
        guard let session = textEditor, let lm = session.view.layoutManager, let tc = session.view.textContainer else { return }
        lm.ensureLayout(for: tc)
        let used = lm.usedRect(for: tc).size
        let minHeight = (session.view.font?.boundingRectForFont.height ?? 20)
        let size = CGSize(width: max(used.width + 4, 40), height: max(used.height, minHeight))
        let topLeft = sourceToView(session.origin)
        session.view.frame = CGRect(x: topLeft.x, y: topLeft.y - size.height, width: size.width, height: size.height)
    }

    /// Kết thúc gõ: chuỗi rỗng thì bỏ (hoặc xoá nét cũ), ngược lại lưu thành một bước hoàn tác.
    func finishTextEditing() {
        guard let session = textEditor else { return }
        textEditor = nil
        NotificationCenter.default.removeObserver(session.observer)
        let text = session.view.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : session.view.string
        session.view.removeFromSuperview()
        excludedID = nil
        var doc = state.document
        if let existing = session.existing {
            if text.isEmpty {
                doc.annotations.removeAll { $0.id == existing.id }
                state.selection = nil
            } else if let i = doc.annotations.firstIndex(where: { $0.id == existing.id }) {
                doc.annotations[i].kind = .text(origin: session.origin, string: text)
            }
        } else if !text.isEmpty {
            let a = Annotation(kind: .text(origin: session.origin, string: text), style: session.style)
            doc.annotations.append(a)
            state.selection = a.id
        }
        state.commit(doc)
        window?.makeFirstResponder(self)
        needsDisplay = true
    }
}

/// Phiên gõ chữ đang mở.
struct TextEditorSession {
    let view: AnnotationTextView
    let origin: CGPoint
    let existing: Annotation?
    let style: AnnotationStyle
    let observer: NSObjectProtocol
}
