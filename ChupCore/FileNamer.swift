import Foundation

/// Đặt tên file ảnh chụp và tránh trùng tên.
public enum FileNamer {
    /// `prefix`: "Chụp" cho ảnh, "Quay" cho video.
    public static func baseName(for date: Date, prefix: String = "Chụp", calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(format: "%@ %04d-%02d-%02d lúc %02d.%02d.%02d", prefix,
                      c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }

    /// `exists` được truyền vào để kiểm thử không cần chạm ổ đĩa.
    public static func uniqueURL(in directory: URL, base: String, ext: String,
                                 exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }) -> URL {
        var url = directory.appendingPathComponent("\(base).\(ext)")
        var n = 2
        while exists(url) {
            url = directory.appendingPathComponent("\(base) (\(n)).\(ext)")
            n += 1
        }
        return url
    }
}
