import Carbon
import ChupCore

/// Phím tắt toàn cục qua Carbon. Không cần quyền Trợ năng; chỉ nhận đúng các tổ hợp đã đăng ký.
/// Lưu ý: khi phím chụp của macOS còn bật, đăng ký vẫn trả `noErr` nhưng sự kiện không tới app.
@MainActor
final class HotkeyService {
    enum Action: UInt32, CaseIterable { case fullScreen = 1, region = 2, toolbar = 3, lens = 4 }

    var onAction: ((Action) -> Void)?
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private static let signature: OSType = 0x4348_5550 // 'CHUP'

    /// Trả về các phím đăng ký thất bại (thường do app khác đã giữ).
    @discardableResult
    func start() -> [Action] {
        stop()
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let me = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, userData in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard let userData, let action = HotkeyService.Action(rawValue: hotKeyID.id) else { return noErr }
            // Carbon gửi sự kiện trên luồng chính.
            MainActor.assumeIsolated {
                Unmanaged<HotkeyService>.fromOpaque(userData).takeUnretainedValue().onAction?(action)
            }
            return noErr
        }, 1, &spec, me, &handler)

        var failed: [Action] = []
        for action in Action.allCases {
            let combo = Self.combo(for: action)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(combo.keyCode, combo.modifiers,
                                             EventHotKeyID(signature: Self.signature, id: action.rawValue),
                                             GetEventDispatcherTarget(), 0, &ref)
            if status == noErr, let ref { refs.append(ref) } else { failed.append(action) }
        }
        return failed
    }

    func stop() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    private static func combo(for action: Action) -> KeyCombo {
        switch action {
        case .fullScreen: .fullScreen
        case .region: .region
        case .toolbar: .toolbar
        case .lens: .lens
        }
    }
}
