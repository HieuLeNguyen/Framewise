import CoreGraphics
import CoreText
import Foundation

/// Đo và dựng chữ bằng CoreText, dùng chung cho hit-test và bộ vẽ để hai bên khớp nhau.
public enum TextLayout {
    public static func font(size: CGFloat) -> CTFont {
        CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
    }

    public static func attributed(_ string: String, fontSize: CGFloat, color: CGColor) -> NSAttributedString {
        NSAttributedString(string: string, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font(size: fontSize),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ])
    }

    /// Kích thước khối chữ (nhiều dòng), không giới hạn chiều rộng. Chuỗi rỗng vẫn có chiều cao một dòng.
    public static func size(of string: String, fontSize: CGFloat) -> CGSize {
        let text = string.isEmpty ? " " : string
        let setter = CTFramesetterCreateWithAttributedString(attributed(text, fontSize: fontSize, color: CGColor(gray: 0, alpha: 1)))
        let s = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(location: 0, length: 0), nil,
                                                             CGSize(width: CGFloat.greatestFiniteMagnitude,
                                                                    height: CGFloat.greatestFiniteMagnitude), nil)
        return CGSize(width: ceil(s.width), height: ceil(s.height))
    }

    /// Kích thước khi xuống dòng theo bề rộng `maxWidth`.
    public static func size(of string: String, fontSize: CGFloat, maxWidth: CGFloat) -> CGSize {
        let text = string.isEmpty ? " " : string
        let setter = CTFramesetterCreateWithAttributedString(attributed(text, fontSize: fontSize, color: CGColor(gray: 0, alpha: 1)))
        let s = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(location: 0, length: 0), nil,
                                                             CGSize(width: max(maxWidth, 1), height: CGFloat.greatestFiniteMagnitude), nil)
        return CGSize(width: ceil(s.width), height: ceil(s.height))
    }
}
