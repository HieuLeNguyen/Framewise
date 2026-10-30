/// Tổ hợp phím theo mã Carbon. cmdKey = 0x0100, shiftKey = 0x0200.
/// Không import Carbon để framework lõi giữ thuần.
public struct KeyCombo: Hashable, Sendable {
    public let keyCode: UInt32
    public let modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public static let cmdShift: UInt32 = 0x0100 | 0x0200
    public static let fullScreen = KeyCombo(keyCode: 0x14, modifiers: cmdShift) // ⌘⇧3 (kVK_ANSI_3)
    public static let region     = KeyCombo(keyCode: 0x15, modifiers: cmdShift) // ⌘⇧4 (kVK_ANSI_4)
    public static let toolbar    = KeyCombo(keyCode: 0x17, modifiers: cmdShift) // ⌘⇧5 (kVK_ANSI_5)
    public static let lens       = KeyCombo(keyCode: 0x13, modifiers: cmdShift) // ⌘⇧2 (kVK_ANSI_2)
}
