#if DEBUG
import AppKit
import ChupCore

/// Tự kiểm thử (chỉ bản Debug): chạy một chuỗi lệnh vẽ trên canvas bằng sự kiện chuột/phím giả lập.
/// Cú pháp, toạ độ theo pixel ảnh gốc, các lệnh cách nhau bằng ";":
///   `A x1 y1 x2 y2` (chữ cái công cụ + kéo), `A x1 y1 x2 y2 shift`, `N x y` (bấm),
///   `K del | dup | undo | redo | left | enter | rotr | fliph | 16:9`, `T x y chữ` (gõ chữ; trúng chữ cũ thì sửa)
extension CanvasView {
    func runSelftestScript(_ script: String) {
        for raw in script.split(separator: ";") {
            let parts = raw.split(separator: " ").map(String.init)
            guard let head = parts.first else { continue }
            let nums = parts.dropFirst().compactMap { Double($0) }.map { CGFloat($0) }
            let shift = parts.contains("shift")
            if head == "T", nums.count >= 2 {
                // `T x y chữ cần gõ`: bấm công cụ Chữ tại (x, y), gõ (thay toàn bộ), kết thúc
                state.selectTool(.text)
                let p = CGPoint(x: nums[0], y: nums[1])
                mouse(.leftMouseDown, p, shift: false) { mouseDown(with: $0) }
                mouse(.leftMouseUp, p, shift: false) { mouseUp(with: $0) }
                let text = parts.dropFirst(3).joined(separator: " ").replacingOccurrences(of: "\\n", with: "\n")
                textEditor?.view.insertText(text, replacementRange: textEditor?.view.selectedRange() ?? NSRange())
                if !parts.contains("open") { finishTextEditing() }
                continue
            }
            if head == "E", nums.count >= 2 {
                // `E x y chữ mới [open]`: nhấp đúp vào khối dịch tại (x, y), thay chữ dịch, kết thúc
                let p = CGPoint(x: nums[0], y: nums[1])
                mouse(.leftMouseDown, p, shift: false, clicks: 2) { mouseDown(with: $0) }
                mouse(.leftMouseUp, p, shift: false, clicks: 2) { mouseUp(with: $0) }
                textEditor?.view.selectAll(nil)
                let text = parts.dropFirst(3).filter { $0 != "open" }.joined(separator: " ")
                textEditor?.view.insertText(text, replacementRange: textEditor?.view.selectedRange() ?? NSRange())
                if !parts.contains("open") { finishTextEditing() }
                continue
            }
            if head == "K" {
                switch parts.dropFirst().first {
                case "del": deleteSelection()
                case "dup": duplicateSelection()
                case "undo": state.performUndo()
                case "redo": state.performRedo()
                case "left": nudgeSelection(byOutput: CGVector(dx: -10, dy: 0))
                case "enter": applyCrop()
                case "save": commandHandler?(.save)
                case "zoomin": zoom(by: 2.5)
                case "panup": fitMode = false; viewport.offset.y += 400
                case "rotr": state.rotate(clockwise: true)
                case "fliph": state.flip(horizontal: true)
                case "16:9": state.cropAspect = .sixteenNine; applyAspectToDraft()
                default: break
                }
                continue
            }
            guard head.count == 1, let tool = EditorTool(shortcut: Character(head)) else { continue }
            state.selectTool(tool)
            guard nums.count >= 2 else { continue }
            let a = CGPoint(x: nums[0], y: nums[1])
            let b = nums.count >= 4 ? CGPoint(x: nums[2], y: nums[3]) : a
            mouse(.leftMouseDown, a, shift: shift) { mouseDown(with: $0) }
            for i in 1...8 {
                let t = CGFloat(i) / 8
                mouse(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t), shift: shift) { mouseDragged(with: $0) }
            }
            mouse(.leftMouseUp, b, shift: shift) { mouseUp(with: $0) }
        }
        needsDisplay = true
    }

    private func mouse(_ type: NSEvent.EventType, _ source: CGPoint, shift: Bool, clicks: Int = 1, _ handler: (NSEvent) -> Void) {
        let location = convert(sourceToView(source), to: nil)
        guard let e = NSEvent.mouseEvent(with: type, location: location, modifierFlags: shift ? [.shift] : [],
                                         timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window?.windowNumber ?? 0,
                                         context: nil, eventNumber: 0, clickCount: clicks, pressure: 1) else { return }
        handler(e)
    }
}
#endif
