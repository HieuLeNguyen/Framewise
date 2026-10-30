import CoreGraphics

/// Một dòng chữ nhận được; `rect` theo pixel ảnh gốc, gốc trên-trái.
public struct RecognizedLine: Sendable, Equatable {
    public var text: String
    public var rect: CGRect
    public var confidence: Double

    public init(text: String, rect: CGRect, confidence: Double) {
        self.text = text
        self.rect = rect
        self.confidence = confidence
    }
}

/// Một đoạn: các dòng gần nhau, dịch chung để giữ ngữ cảnh.
public struct TextBlock: Sendable, Equatable {
    public var rect: CGRect
    public var lines: [RecognizedLine]
    public var text: String
    /// Chiều cao dòng trung bình (pixel).
    public var lineHeight: CGFloat
}

public enum TextBlockGrouper {
    /// Gộp dòng thành đoạn, trả theo thứ tự đọc (trên xuống, trái sang).
    public static func group(_ lines: [RecognizedLine]) -> [TextBlock] {
        var groups: [[RecognizedLine]] = []
        for l in lines.sorted(by: { ($0.rect.minY, $0.rect.minX) < ($1.rect.minY, $1.rect.minX) }) {
            if let i = groups.firstIndex(where: { continues($0.last!, with: l) }) {
                groups[i].append(l)
            } else {
                groups.append([l])
            }
        }
        return groups.map(makeBlock).sorted { ($0.rect.minY, $0.rect.minX) < ($1.rect.minY, $1.rect.minX) }
    }

    /// `next` nằm ngay dưới `prev`, cỡ chữ gần bằng và chồng lên nhau theo chiều ngang.
    static func continues(_ prev: RecognizedLine, with next: RecognizedLine) -> Bool {
        let a = prev.rect, b = next.rect
        let h = max(a.height, b.height)
        guard h > 0, abs(a.height - b.height) / h <= 0.35 else { return false }
        let gap = b.minY - a.maxY
        guard gap >= -0.3 * h, gap <= 0.8 * h else { return false }
        let overlap = min(a.maxX, b.maxX) - max(a.minX, b.minX)
        return overlap >= 0.3 * min(a.width, b.width) && !startsNewItem(after: prev.text, next: next.text)
    }

    /// Dòng kế là một mục riêng của danh sách (hàng cài đặt "Tên: giá trị", các nút xếp dọc), không phải dòng gói
    /// của cùng một câu: dòng kế mở đầu bằng chữ hoa, số hoặc gạch đầu dòng; dòng trước không kết thúc bằng dấu câu
    /// và hoặc có dấu hai chấm, hoặc chỉ tối đa 4 từ.
    static func startsNewItem(after prev: String, next: String) -> Bool {
        let p = prev.trimmingCharacters(in: .whitespaces), n = next.trimmingCharacters(in: .whitespaces)
        guard let first = n.first, first.isUppercase || first.isNumber || "•-–—·*".contains(first) else { return false }
        guard let last = p.last, !".!?,;。！？、，；".contains(last) else { return false }
        return p.contains(":") || p.split(separator: " ").count <= 4
    }

    private static func makeBlock(_ lines: [RecognizedLine]) -> TextBlock {
        var text = ""
        for (i, l) in lines.enumerated() {
            if i > 0 {
                let ends = text.last.map { ".:!?。！？".contains($0) } ?? false
                text += ends ? "\n" : " "
            }
            text += l.text.trimmingCharacters(in: .whitespaces)
        }
        let rect = lines.dropFirst().reduce(lines[0].rect) { $0.union($1.rect) }
        let height = lines.reduce(0) { $0 + $1.rect.height } / CGFloat(lines.count)
        return TextBlock(rect: rect, lines: lines, text: text, lineHeight: height)
    }
}

/// Cỡ chữ lớn nhất để bản dịch vừa ô.
public enum TextFit {
    public static let minimum: CGFloat = 8
    public static let maximum: CGFloat = 72

    /// Lề trong mỗi bên của ô dịch.
    public static func padding(for fontSize: CGFloat) -> CGFloat { (fontSize * 0.15).rounded(.up) }

    public static func fontSize(for text: String, in size: CGSize, lineHeight: CGFloat) -> CGFloat {
        let upper = max(minimum, min(maximum, lineHeight * 1.2))
        func fits(_ s: CGFloat) -> Bool {
            let pad = padding(for: s)
            let m = TextLayout.size(of: text, fontSize: s, maxWidth: size.width - 2 * pad)
            return m.height <= size.height && m.width <= size.width - 2 * pad + 1
        }
        if fits(upper) { return upper }
        var lo = minimum, hi = upper
        guard fits(lo) else { return minimum }
        while hi - lo > 0.5 {
            let mid = (lo + hi) / 2
            if fits(mid) { lo = mid } else { hi = mid }
        }
        return lo.rounded(.down)
    }
}

/// Bố trí khối dịch: chữ dịch thường dài hơn bản gốc.
public enum TranslationLayout {
    /// Khối một dòng mà chữ dịch không vừa ở cỡ gần bằng bản gốc thì giãn sang phải,
    /// tối đa tới mép ảnh (chừa 4 px) hoặc trước khối bên cạnh (chừa 8 px). Khối nhiều dòng giữ nguyên.
    public static func expanded(_ rect: CGRect, text: String, lineHeight: CGFloat, lineCount: Int,
                                others: [CGRect], canvas: CGSize) -> CGRect {
        guard lineCount == 1 else { return rect }
        let target = max(TextFit.minimum, min(TextFit.maximum, lineHeight * 0.85))
        let need = TextLayout.size(of: text, fontSize: target).width + 2 * TextFit.padding(for: target) + 2
        guard need > rect.width else { return rect }
        var limit = canvas.width - 4
        for o in others where o.minX >= rect.maxX - 1 && o.minY < rect.maxY && o.maxY > rect.minY {
            limit = min(limit, o.minX - 8)
        }
        var out = rect
        out.size.width = max(rect.width, min(need, limit - rect.minX))
        return out
    }

    /// Đoạn nhiều dòng mà chữ dịch phải co dưới 0,75 × chiều cao dòng gốc thì giãn xuống phần nền
    /// đồng màu ngay bên dưới (gần màu `background`), từng bước 0,5 × chiều cao dòng. Dừng trước khối khác
    /// (chừa 4 px), ở mép ảnh, hoặc khi chữ đã vừa.
    public static func expandedDown(_ rect: CGRect, text: String, lineHeight: CGFloat, others: [CGRect],
                                    snap: BitmapSnapshot, background: RGBA) -> CGRect {
        let target = lineHeight * 0.75
        func fits(_ r: CGRect) -> Bool { TextFit.fontSize(for: text, in: r.size, lineHeight: lineHeight) >= target }
        guard !fits(rect) else { return rect }
        let step = max(2, (lineHeight * 0.5).rounded())
        var out = rect
        while true {
            let strip = CGRect(x: out.minX, y: out.maxY, width: out.width, height: step)
            guard strip.maxY <= CGFloat(snap.height) else { break }
            let guarded = CGRect(x: strip.minX, y: strip.minY, width: strip.width, height: strip.height + 4)
            guard !others.contains(where: { $0.intersects(guarded) }) else { break }
            guard let c = BackgroundSampler.uniformColor(strip, in: snap),
                  abs(c.r - background.r) <= 0.1, abs(c.g - background.g) <= 0.1, abs(c.b - background.b) <= 0.1 else { break }
            out.size.height += step
            if fits(out) { break }
        }
        return out
    }
}
