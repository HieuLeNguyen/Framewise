import AppKit
import ChupCore

/// Chuột và bàn phím của canvas: vẽ nét mới, chọn, di chuyển, đổi kích thước.
extension CanvasView {
    // MARK: - Chuột

    override func mouseDown(with event: NSEvent) {
        if isEditingText { finishTextEditing() }
        window?.makeFirstResponder(self)
        let v = convert(event.locationInWindow, from: nil)
        if spaceDown {
            drag = .panning(last: v)
            NSCursor.closedHand.set()
            return
        }
        guard !state.readOnly else { return }
        let p = viewToSource(v)
        let tool = state.tool
        if isCropping {
            beginCropDrag(at: v, source: p)
            return
        }
        // Nhấp đúp vào chữ có sẵn (ở mọi công cụ) để sửa; công cụ Chữ bấm trúng chữ cũng sửa.
        if event.clickCount == 2 || tool == .text,
           let id = AnnotationGeometry.hitTest(p, in: hittableAnnotations, scale: sourcePerPoint),
           let hit = state.document.annotations.first(where: { $0.id == id }), case .text = hit.kind {
            beginTextEditing(at: p, existing: hit)
            return
        }
        // Nhấp đúp vào khối dịch để sửa chữ dịch.
        if event.clickCount == 2, state.document.showTranslation,
           let id = AnnotationGeometry.hitTest(p, in: state.document.annotations.filter(\.isTranslation), scale: sourcePerPoint),
           let hit = state.document.annotations.first(where: { $0.id == id }) {
            beginTextEditing(at: p, existing: hit)
            return
        }
        if tool == .select || event.modifierFlags.contains(.command) {
            beginSelectDrag(at: v, source: p)
            return
        }
        switch tool {
        case .counter:
            placeCounter(at: p)
        case .text:
            beginTextEditing(at: p)
        case .crop, .select:
            break   // cắt: Nhiệm vụ 15
        default:
            state.selection = nil
            transient = Annotation(kind: Self.initialKind(for: tool, at: p), style: state.styleForNewAnnotation())
            drag = .creating(start: p)
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let v = convert(event.locationInWindow, from: nil)
        let p = viewToSource(v)
        let shift = event.modifierFlags.contains(.shift)
        switch drag {
        case .none:
            return
        case let .panning(last):
            fitMode = false
            viewport.offset.x += v.x - last.x
            viewport.offset.y += v.y - last.y
            drag = .panning(last: v)
        case let .creating(start):
            guard var t = transient else { return }
            t.kind = Self.updatedKind(t.kind, start: start, to: p, shift: shift)
            transient = t
        case let .moving(original, start):
            var d = CGVector(dx: p.x - start.x, dy: p.y - start.y)
            if shift { if abs(d.dx) > abs(d.dy) { d.dy = 0 } else { d.dx = 0 } }
            transient = AnnotationGeometry.moved(original, by: d)
        case let .resizing(original, handle):
            transient = AnnotationGeometry.resizing(original, handle: handle, to: p, constrain: shift)
        case .cropCreating, .cropMoving, .cropResizing:
            updateCropDrag(to: p)
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        switch drag {
        case .none:
            break
        case .panning:
            window?.invalidateCursorRects(for: self)
        case .creating:
            if let t = transient, Self.isMeaningful(t) {
                var doc = state.document
                doc.annotations.append(t)
                state.commit(doc)
                state.selection = t.id
            }
        case let .moving(original, _), let .resizing(original, _):
            if let t = transient, t != original { replace(t) }
        case .cropCreating, .cropMoving, .cropResizing:
            break
        }
        transient = nil
        excludedID = nil
        drag = .none
        needsDisplay = true
    }

    private func beginSelectDrag(at v: CGPoint, source p: CGPoint) {
        if let h = handle(at: v), let selected = state.selectedAnnotation {
            drag = .resizing(original: selected, handle: h)
            excludedID = selected.id
            transient = selected
        } else if let id = AnnotationGeometry.hitTest(p, in: hittableAnnotations, scale: sourcePerPoint),
                  let hit = state.document.annotations.first(where: { $0.id == id }) {
            state.selection = id
            drag = .moving(original: hit, start: p)
            excludedID = id
            transient = hit
        } else {
            state.selection = nil
        }
        needsDisplay = true
    }

    private func placeCounter(at p: CGPoint) {
        let next = state.document.annotations.reduce(0) { n, a in
            if case let .counter(_, k) = a.kind { return max(n, k) }
            return n
        } + 1
        let a = Annotation(kind: .counter(center: p, number: next), style: state.styleForNewAnnotation())
        var doc = state.document
        doc.annotations.append(a)
        state.commit(doc)
        state.selection = a.id
    }

    func replace(_ a: Annotation) {
        var doc = state.document
        guard let i = doc.annotations.firstIndex(where: { $0.id == a.id }) else { return }
        doc.annotations[i] = a
        state.commit(doc)
    }

    // MARK: - Hình của nét mới

    static func initialKind(for tool: EditorTool, at p: CGPoint) -> Annotation.Kind {
        let r = CGRect(origin: p, size: .zero)
        switch tool {
        case .line: return .line(from: p, to: p)
        case .rect: return .rect(r)
        case .ellipse: return .ellipse(r)
        case .pen: return .pen([p])
        case .highlight: return .highlight([p])
        case .redact: return .redact(r)
        default: return .arrow(from: p, to: p)
        }
    }

    static func updatedKind(_ kind: Annotation.Kind, start: CGPoint, to p: CGPoint, shift: Bool) -> Annotation.Kind {
        func box() -> CGRect { shift ? AnnotationGeometry.square(from: start, to: p) : Geometry.rect(from: start, to: p) }
        switch kind {
        case .arrow: return .arrow(from: start, to: shift ? AnnotationGeometry.snap45(from: start, to: p) : p)
        case .line: return .line(from: start, to: shift ? AnnotationGeometry.snap45(from: start, to: p) : p)
        case .rect: return .rect(box())
        case .ellipse: return .ellipse(box())
        case .redact: return .redact(box())
        case var .pen(ps):
            // Bỏ điểm sát nhau dưới 1 pixel để nét nhẹ và mượt
            if let last = ps.last, hypot(p.x - last.x, p.y - last.y) >= 1 { ps.append(p) }
            return .pen(ps)
        case var .highlight(ps):
            if shift { return .highlight([start, CGPoint(x: p.x, y: start.y)]) }
            if let last = ps.last, hypot(p.x - last.x, p.y - last.y) >= 1 { ps.append(p) }
            return .highlight(ps)
        default: return kind
        }
    }

    /// Nét quá nhỏ (vô tình bấm) thì bỏ.
    static func isMeaningful(_ a: Annotation) -> Bool {
        switch a.kind {
        case let .arrow(from, to), let .line(from, to): return hypot(to.x - from.x, to.y - from.y) >= 4
        case let .rect(r), let .ellipse(r), let .redact(r): return r.width >= 3 && r.height >= 3
        case let .pen(ps), let .highlight(ps): return ps.count >= 2
        default: return true
        }
    }

    // MARK: - Bàn phím

    /// Nét bấm chọn được: khối dịch đang ẩn (chế độ Gốc) thì bỏ qua.
    var hittableAnnotations: [Annotation] {
        state.document.showTranslation ? state.document.annotations : state.document.annotations.filter { !$0.isTranslation }
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 49:                                            // Space: giữ để kéo ảnh
            if !event.isARepeat { spaceDown = true; window?.invalidateCursorRects(for: self) }
            return
        case 36 where isCropping, 76 where isCropping:      // Enter: áp dụng khung cắt
            applyCrop()
            return
        case 53 where isCropping:                           // Esc: huỷ cắt
            cancelCrop()
            return
        case 53 where isTranslating?() == true:             // Esc: huỷ dịch
            commandHandler?(.cancelTranslation)
            return
        case 53:                                            // Esc
            if case .creating = drag { transient = nil; drag = .none; needsDisplay = true }
            else if state.selection != nil { state.selection = nil }
            else { window?.performClose(nil) }
            return
        case 51, 117:                                       // ⌫, Delete
            deleteSelection()
            return
        case 123, 124, 125, 126:                            // mũi tên: dịch 1 pixel, ⇧ dịch 10
            let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
            let d: CGVector = switch event.keyCode {
            case 123: CGVector(dx: -step, dy: 0)
            case 124: CGVector(dx: step, dy: 0)
            case 125: CGVector(dx: 0, dy: step)
            default: CGVector(dx: 0, dy: -step)
            }
            nudgeSelection(byOutput: d)
            return
        default:
            break
        }
        let mods = event.modifierFlags.intersection([.command, .control, .option])
        if mods.isEmpty, let c = event.charactersIgnoringModifiers?.first, let tool = EditorTool(shortcut: c), !state.readOnly {
            state.selectTool(tool)
            return
        }
        super.keyDown(with: event)
    }

    override func keyUp(with event: NSEvent) {
        if event.keyCode == 49 {
            spaceDown = false
            window?.invalidateCursorRects(for: self)
            return
        }
        super.keyUp(with: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard mods.contains(.command), let c = event.charactersIgnoringModifiers?.lowercased() else {
            return super.performKeyEquivalent(with: event)
        }
        switch (c, mods.contains(.shift)) {
        case ("z", false): commandHandler?(.undo) ?? state.performUndo()
        case ("z", true): commandHandler?(.redo) ?? state.performRedo()
        case ("c", false): commandHandler?(.copy)
        case ("s", false): commandHandler?(.save)
        case ("t", false): commandHandler?(.toggleTranslation)
        case ("c", true): commandHandler?(.copyText)
        case ("d", false): duplicateSelection()
        case ("=", _), ("+", _): zoom(by: 1.25)
        case ("-", _): zoom(by: 1 / 1.25)
        case ("0", _): fitToWindow()
        default: return super.performKeyEquivalent(with: event)
        }
        needsDisplay = true
        return true
    }

    // MARK: - Sửa nét đang chọn

    func deleteSelection() {
        guard let id = state.selection, !state.readOnly else { return }
        var doc = state.document
        doc.annotations.removeAll { $0.id == id }
        doc.annotations = AnnotationGeometry.renumbered(doc.annotations)
        state.selection = nil
        state.commit(doc)
    }

    func duplicateSelection() {
        guard var copy = state.selectedAnnotation, !state.readOnly else { return }
        copy = AnnotationGeometry.moved(copy, by: sourceDelta(forOutput: CGVector(dx: 16, dy: 16)))
        copy.id = UUID()
        var doc = state.document
        doc.annotations.append(copy)
        doc.annotations = AnnotationGeometry.renumbered(doc.annotations)
        state.commit(doc)
        state.selection = copy.id
    }

    /// Dịch theo hướng nhìn thấy trên màn hình (đúng cả khi ảnh đã xoay/lật).
    func nudgeSelection(byOutput d: CGVector) {
        guard let selected = state.selectedAnnotation, !state.readOnly else { return }
        replace(AnnotationGeometry.moved(selected, by: sourceDelta(forOutput: d)))
    }

    private func sourceDelta(forOutput d: CGVector) -> CGVector {
        let t = displayTransform
        let a = t.toSource(.zero), b = t.toSource(CGPoint(x: d.dx, y: d.dy))
        return CGVector(dx: b.x - a.x, dy: b.y - a.y)
    }
}
