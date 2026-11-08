import ChupCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: SettingsModel
    @State private var tab = Self.initialTab

    #if DEBUG
    /// Tự kiểm thử: CHUP_SELFTEST_TAB=<tên tab> mở sẵn tab đó.
    private static var initialTab: Tab {
        ProcessInfo.processInfo.environment["CHUP_SELFTEST_TAB"].flatMap { name in Tab.allCases.first { "\($0)" == name } } ?? .afterCapture
    }
    #else
    private static let initialTab = Tab.afterCapture
    #endif

    enum Tab: String, CaseIterable {
        case general = "Chung", saving = "Lưu ảnh", afterCapture = "Sau khi chụp", history = "Lịch sử", editor = "Chỉnh sửa", translate = "Dịch"
    }

    // TabView trong NSWindow thường bị dồn tab vào nút tràn trên thanh tiêu đề, nên tự làm thanh chọn tab.
    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            Group {
                switch tab {
                case .general: general
                case .saving: saving
                case .afterCapture: afterCapture
                case .history: historyTab
                case .editor: editor
                case .translate: translateTab
                }
            }
            .formStyle(.grouped)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(width: 560, height: 420)
    }

    private var general: some View {
        Form {
            Section("Phím tắt ⇧⌘3 / ⇧⌘4 / ⇧⌘5") {
                Text("Bấm phím mà công cụ chụp của macOS hiện ra thay vì Framewise? Tắt phím chụp ảnh màn hình của macOS một lần: Cài đặt hệ thống → Bàn phím → Phím tắt bàn phím… → Ảnh màn hình, bỏ chọn cả 5 ô.")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Mở Cài đặt Bàn phím") { NSWorkspace.shared.open(SystemShortcuts.keyboardSettingsURL) }
                    Button("Xem hướng dẫn từng bước…") { model.onShowShortcutGuide?() }
                }
            }
            Toggle("Mở Framewise khi đăng nhập", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
            if let error = model.launchError { Text(error).foregroundStyle(.red).font(.caption) }
            Toggle("Âm thanh khi chụp", isOn: $model.playSound)
            Toggle("Đóng băng màn hình khi chọn vùng", isOn: $model.freezeScreen)
            Text("Tắt thì video và animation vẫn chạy trong lúc chọn vùng.").font(.caption).foregroundStyle(.secondary)
            Toggle("Giữ bóng đổ khi chụp cửa sổ", isOn: $model.windowShadow)
            Section("Quay video") {
                Toggle("Âm thanh hệ thống", isOn: $model.recordAudio)
                Toggle("Hiện cú bấm chuột", isOn: $model.recordShowClicks)
                Toggle("Đếm ngược 3 giây", isOn: $model.recordCountdown)
                Picker("Khung hình/giây", selection: $model.recordFPS) {
                    Text("30").tag(30)
                    Text("60").tag(60)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                Text("Mở thanh công cụ bằng ⇧⌘5 để quay vùng hoặc cả màn hình. Không ghi micro.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var saving: some View {
        Form {
            Toggle("Tự động lưu file sau khi chụp", isOn: $model.autoSave)
            Text(model.autoSave ? "Ảnh được lưu vào thư mục dưới đây."
                                : "Ảnh chỉ vào clipboard và Lịch sử. Bấm Lưu trên thẻ nếu muốn giữ file.")
                .font(.caption).foregroundStyle(.secondary)
            LabeledContent("Thư mục lưu") {
                HStack {
                    Text(model.folderPath).lineLimit(1).truncationMode(.middle).frame(maxWidth: 220, alignment: .leading)
                    Button("Đổi…") { model.chooseFolder() }
                    if model.isCustomFolder { Button("Về mặc định") { model.resetFolder() } }
                }
            }
            Picker("Định dạng", selection: $model.format) {
                Text("PNG").tag(ImageFormat.png)
                Text("JPG").tag(ImageFormat.jpg)
            }.pickerStyle(.segmented).frame(width: 260)
            Toggle("Tự copy vào clipboard", isOn: $model.copyToClipboard)
        }
    }

    private var afterCapture: some View {
        Form {
            Picker("Chụp xong thì", selection: $model.afterCapture) {
                Text("Hiện chồng thẻ").tag(AfterCaptureAction.stack)
                Text("Mở trình chỉnh sửa").tag(AfterCaptureAction.editor)
                Text("Không làm gì").tag(AfterCaptureAction.nothing)
            }
            LabeledContent("Vị trí hiển thị") { PositionPicker(selection: $model.overlayPosition) }
            Picker("Tự ẩn sau", selection: $model.overlayAutoHide) {
                Text("6 giây").tag(6)
                Text("15 giây").tag(15)
                Text("1 phút").tag(60)
                Text("Không tự ẩn").tag(0)
            }
            Text("Cũng có thể kéo thanh cầm phía trên chồng thẻ để đổi vị trí.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var historyTab: some View {
        Form {
            Picker("Giữ ảnh trong lịch sử", selection: $model.retention) {
                Text("7 ngày").tag(RetentionPolicy.days7)
                Text("30 ngày").tag(RetentionPolicy.days30)
                Text("90 ngày").tag(RetentionPolicy.days90)
                Text("Mãi mãi").tag(RetentionPolicy.forever)
            }
            Button("Xoá toàn bộ lịch sử…", role: .destructive) { model.clearHistory() }.disabled(!model.hasHistory)
        }
    }

    private var editor: some View {
        Form {
            Toggle("Bóng đổ cho mũi tên, khung, chữ", isOn: $model.annotationShadow)
        }
    }

    private var translateTab: some View {
        Form {
            Picker("Dịch sang", selection: $model.translateTarget) {
                ForEach(model.targetLanguages, id: \.id) { Text($0.name).tag($0.id) }
            }
            Toggle("Tự dịch sau khi chụp", isOn: $model.autoTranslate)
            Text("Chụp xong, nếu ảnh có chữ tiếng khác thì tự mở trình chỉnh sửa và dịch.")
                .font(.callout).foregroundStyle(.secondary)
            Section {
                LabeledContent("Dịch trên màn hình", value: "⇧⌘2")
                Text("Kéo qua vùng có chữ: bản dịch hiện đè tại chỗ. Ghim khung để tự dịch lại khi chữ đổi (game, phần mềm).")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section {
                Button("Quản lý gói ngôn ngữ…") { TranslateController.openLanguageSettings() }
                Text("Dịch chạy trên máy. Lần đầu dịch một cặp ngôn ngữ, macOS sẽ hỏi tải gói ngôn ngữ.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .task { await model.loadLanguages() }
    }
}

/// Hình màn hình thu nhỏ với 6 điểm bấm được.
struct PositionPicker: View {
    @Binding var selection: OverlayPosition

    var body: some View {
        let size = CGSize(width: 180, height: 112)
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.12))
            RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.5))
            Rectangle().fill(Color.secondary.opacity(0.25)).frame(height: 8).frame(maxHeight: .infinity, alignment: .top)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            ForEach(OverlayPosition.allCases, id: \.self) { p in
                let f = p.frame(for: CGSize(width: 34, height: 22), in: CGRect(x: 0, y: 0, width: size.width, height: size.height - 8), margin: 8)
                RoundedRectangle(cornerRadius: 4)
                    .fill(selection == p ? Color.accentColor : Color.secondary.opacity(0.35))
                    .frame(width: f.width, height: f.height)
                    // Toạ độ Cocoa (gốc dưới-trái) → SwiftUI (gốc trên-trái)
                    .position(x: f.midX, y: size.height - f.midY)
                    .onTapGesture { selection = p }
                    .help(p.title)
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

extension OverlayPosition {
    var title: String {
        switch self {
        case .topLeft: "Trên trái"
        case .topCenter: "Giữa trên"
        case .topRight: "Trên phải"
        case .bottomLeft: "Dưới trái"
        case .bottomCenter: "Giữa dưới"
        case .bottomRight: "Dưới phải"
        }
    }
}
