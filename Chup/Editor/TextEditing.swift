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
        let block = existing?.translationBlock
        if let existing, case let .text(o, s) = existing.kind {
            origin = o
            string = s
            excludedID = existing.id
            state.selection = existing.id
        } else if let existing, let block {
            origin = block.rect.origin
            string = block.translated
            excludedID = existing.id
            state.selection = existing.id
        } else {
            state.selection = nil
        }

        let tv = AnnotationTextView(frame: .zero)
        tv.isRichText = false
        tv.allowsUndo = true
        tv.drawsBackground = false
        tv.textContainer?.lineFragmentPadding = 0
        tv.isHorizontallyResizable = false
        tv.isVerticallyResizable = true
        tv.textContainer?.widthTracksTextView = false
        tv.font = TextLayout.font(size: CGFloat(style.fontSize) * viewport.zoom) as NSFont
        tv.insertionPointColor = style.textBackground == .solid ? NSColor(cgColor: AnnotationRenderer.contrastingText(on: style.color)) : .controlAccentColor
        tv.textColor = style.textBackground == .solid ? NSColor(cgColor: AnnotationRenderer.contrastingText(on: style.color))
                                                      : NSColor(cgColor: style.color.cgColor)
        // Trông giống hệt kết quả cuối: cùng nền, bo góc và lề như AnnotationRenderer.
        let pad = CGFloat(style.fontSize) * 0.25 * viewport.zoom
        tv.textContainerInset = style.textBackground == .solid ? CGSize(width: pad, height: pad * 0.6) : CGSize(width: 2, height: 2)
        tv.wantsLayer = true
        if style.textBackground == .solid {
            tv.layer?.backgroundColor = style.color.cgColor
            tv.layer?.cornerRadius = pad
        } else {
            tv.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.8).cgColor
            tv.layer?.borderWidth = 1
            tv.layer?.cornerRadius = 3
            tv.shadow = { let s = NSShadow(); s.shadowBlurRadius = 3; s.shadowColor = .black.withAlphaComponent(0.5); return s }()
        }
        if let block {
            // Giống khối dịch: nền, màu chữ, cỡ chữ co vừa ô, xuống dòng theo bề rộng ô.
            let size = TextFit.fontSize(for: block.translated, in: block.rect.size, lineHeight: CGFloat(block.lineHeight))
            let pad = TextFit.padding(for: size) * viewport.zoom
            tv.font = TextLayout.font(size: size * viewport.zoom) as NSFont
            tv.textColor = NSColor(cgColor: block.foreground.cgColor)
            tv.insertionPointColor = NSColor(cgColor: block.foreground.cgColor)
            tv.textContainerInset = CGSize(width: pad, height: 2)
            tv.layer?.backgroundColor = block.background.cgColor
            tv.layer?.cornerRadius = 2
            tv.layer?.borderColor = NSColor.controlAccentColor.cgColor
            tv.layer?.borderWidth = 1
            tv.shadow = nil
        }
        tv.string = string
        tv.onFinish = { [weak self] in self?.finishTextEditing() }
        let observer = NotificationCenter.default.addObserver(forName: NSText.didChangeNotification, object: tv, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.layoutTextEditor() }
        }
        textEditor = TextEditorSession(view: tv, origin: origin, existing: existing, style: style, observer: observer, block: block)

        addSubview(tv)
        layoutTextEditor()
        window?.makeFirstResponder(tv)
        tv.selectAll(nil)
        needsDisplay = true
    }

    /// Ô gõ giữ góc trên-trái của chữ tại điểm gốc; rộng tối đa tới mép phải ảnh rồi tự xuống dòng.
    func layoutTextEditor() {
        guard let session = textEditor, let lm = session.view.layoutManager, let tc = session.view.textContainer else { return }
        let inset = session.view.textContainerInset
        if let block = session.block {
            // Ô cố định đúng khung khối dịch; chữ dài hơn thì ô cao thêm xuống dưới.
            let a = sourceToView(block.rect.origin), b = sourceToView(CGPoint(x: block.rect.maxX, y: block.rect.maxY))
            let frame = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
            tc.containerSize = CGSize(width: max(20, frame.width - inset.width * 2), height: .greatestFiniteMagnitude)
            lm.ensureLayout(for: tc)
            let height = max(frame.height, lm.usedRect(for: tc).height + inset.height * 2)
            session.view.frame = CGRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height)
            return
        }
        let topLeft = sourceToView(session.origin)
        let maxTextWidth = max(80, imageRectInView.maxX - topLeft.x - inset.width * 2 - 4)
        tc.containerSize = CGSize(width: maxTextWidth, height: .greatestFiniteMagnitude)
        lm.ensureLayout(for: tc)
        let used = lm.usedRect(for: tc).size
        let lineHeight = lm.defaultLineHeight(for: session.view.font ?? .systemFont(ofSize: 13))
        let text = CGSize(width: max(used.width + 2, lineHeight), height: max(used.height, lineHeight))
        let size = CGSize(width: text.width + inset.width * 2, height: text.height + inset.height * 2)
        session.view.frame = CGRect(x: topLeft.x - inset.width, y: topLeft.y + inset.height - size.height,
                                    width: size.width, height: size.height)
    }

    /// Chuỗi đã gõ, với mỗi chỗ tự xuống dòng đổi thành ngắt dòng thật để ảnh xuất ra giống lúc gõ.
    private func hardWrappedString(_ tv: NSTextView) -> String {
        guard let lm = tv.layoutManager, let tc = tv.textContainer else { return tv.string }
        let ns = tv.string as NSString
        var lines: [String] = []
        lm.enumerateLineFragments(forGlyphRange: lm.glyphRange(for: tc)) { _, _, _, glyphRange, _ in
            let r = lm.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
            lines.append(ns.substring(with: r))
        }
        guard !lines.isEmpty else { return tv.string }
        // Dòng kết thúc bằng \n giữ nguyên; dòng tự xuống thì bỏ khoảng trắng cuối rồi nối bằng \n.
        var out = ""
        for (i, line) in lines.enumerated() {
            if line.hasSuffix("\n") || i == lines.count - 1 {
                out += line
            } else {
                out += line.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression) + "\n"
            }
        }
        return out
    }

    /// Kết thúc gõ: chuỗi rỗng thì bỏ (hoặc xoá nét cũ), ngược lại lưu thành một bước hoàn tác.
    func finishTextEditing() {
        guard let session = textEditor else { return }
        textEditor = nil
        NotificationCenter.default.removeObserver(session.observer)
        let typed = hardWrappedString(session.view)
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : typed.trimmingCharacters(in: .newlines)
        session.view.removeFromSuperview()
        excludedID = nil
        var doc = state.document
        if let existing = session.existing, var block = session.block {
            // Khối dịch: giữ xuống dòng mềm (bộ vẽ tự xuống dòng theo khung); xoá hết chữ thì xoá khối.
            let edited = session.view.string.trimmingCharacters(in: .whitespacesAndNewlines)
            if edited.isEmpty {
                doc.annotations.removeAll { $0.id == existing.id }
                state.selection = nil
            } else if let i = doc.annotations.firstIndex(where: { $0.id == existing.id }) {
                block.translated = edited
                doc.annotations[i].kind = .translation(block)
            }
        } else if let existing = session.existing {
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
    /// Đang sửa chữ của một khối dịch.
    var block: TranslationBlock?
}
