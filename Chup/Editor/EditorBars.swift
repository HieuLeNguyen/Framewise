import AppKit
import ChupCore
import SwiftUI

/// Thao tác mà thanh công cụ/thanh dưới gọi về cửa sổ chỉnh sửa.
struct EditorActions {
    var selectTool: (EditorTool) -> Void
    var undo: () -> Void
    var redo: () -> Void
    var copy: () -> Void
    var save: () -> Void
    var chooseFolder: () -> Void
    var rotate: (Bool) -> Void          // true = theo chiều kim đồng hồ
    var flip: (Bool) -> Void            // true = ngang
    var aspectChanged: () -> Void
    var applyCrop: () -> Void
    var cancelCrop: () -> Void
    var focusCanvas: () -> Void
    var openSettings: () -> Void
    var dragView: () -> NSView
    var translate: () -> Void
    var copyText: () -> Void
}

extension EditorTool {
    var symbol: String {
        switch self {
        case .select: "cursorarrow"
        case .arrow: "arrow.up.right"
        case .rect: "rectangle"
        case .ellipse: "circle"
        case .line: "line.diagonal"
        case .pen: "pencil.tip"
        case .highlight: "highlighter"
        case .text: "textformat"
        case .counter: "1.circle"
        case .redact: "eye.slash"
        case .crop: "crop"
        }
    }

    var title: String {
        switch self {
        case .select: "Chọn"
        case .arrow: "Mũi tên"
        case .rect: "Khung"
        case .ellipse: "Elip"
        case .line: "Đường thẳng"
        case .pen: "Bút"
        case .highlight: "Bút đánh dấu"
        case .text: "Chữ"
        case .counter: "Số thứ tự"
        case .redact: "Che thông tin"
        case .crop: "Cắt, xoay"
        }
    }
}

// MARK: - Thanh công cụ

struct EditorToolbar: View {
    let state: EditorState
    let translator: TranslateController
    let actions: EditorActions

    var body: some View {
        HStack(spacing: 2) {
            ForEach(EditorTool.allCases, id: \.self) { tool in
                Button { actions.selectTool(tool) } label: {
                    Image(systemName: tool.symbol).font(.system(size: 14, weight: .medium)).frame(width: 30, height: 28)
                }
                .buttonStyle(ToolButtonStyle(selected: state.tool == tool))
                .help("\(tool.title) (\(String(tool.shortcut)))")
                .disabled(state.readOnly)
                if tool == .select || tool == .redact { Divider().frame(height: 18).padding(.horizontal, 4) }
            }
            Spacer()
            translateControl
            Divider().frame(height: 18).padding(.horizontal, 4)
            Button(action: actions.undo) { Image(systemName: "arrow.uturn.backward").frame(width: 28, height: 28) }
                .buttonStyle(ToolButtonStyle(selected: false)).disabled(!state.canUndo).help("Hoàn tác (⌘Z)")
            Button(action: actions.redo) { Image(systemName: "arrow.uturn.forward").frame(width: 28, height: 28) }
                .buttonStyle(ToolButtonStyle(selected: false)).disabled(!state.canRedo).help("Làm lại (⇧⌘Z)")
            Divider().frame(height: 18).padding(.horizontal, 4)
            Button(action: actions.openSettings) { Image(systemName: "gearshape").frame(width: 28, height: 28) }
                .buttonStyle(ToolButtonStyle(selected: false)).help("Cài đặt")
        }
        .padding(.horizontal, 10)
        .frame(height: EditorBarsLayout.toolbarHeight)
        .background(.bar)
    }
}

extension EditorToolbar {
    /// Chưa có bản dịch: nút Dịch. Có rồi: Gốc | Bản dịch + menu dịch lại.
    @ViewBuilder var translateControl: some View {
        if translator.hasTranslation {
            Picker("", selection: Binding(get: { state.document.showTranslation },
                                          set: { translator.setShowTranslation($0); actions.focusCanvas() })) {
                Text("Gốc").tag(false)
                Text("Bản dịch").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            .help("Chuyển Gốc / Bản dịch (⌘T)")
            Menu {
                Button("Dịch lại", action: actions.translate)
                Button("Copy chữ", action: actions.copyText)
            } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .disabled(state.readOnly || translator.isBusy)
        } else {
            Button(action: actions.translate) {
                SwiftUI.Label("Dịch", systemImage: "translate").labelStyle(.titleAndIcon).padding(.horizontal, 8).frame(height: 28)
            }
            .buttonStyle(ToolButtonStyle(selected: translator.isBusy))
            .disabled(state.readOnly || translator.isBusy)
            .help("Nhận chữ và dịch sang \(Translator.displayName(translator.targetID)) (⌘T)")
        }
    }
}

private struct ToolButtonStyle: ButtonStyle {
    let selected: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(RoundedRectangle(cornerRadius: 6)
                .fill(selected ? Color.accentColor : (configuration.isPressed ? Color.primary.opacity(0.15) : .clear)))
            .contentShape(Rectangle())
    }
}

enum EditorBarsLayout {
    static let toolbarHeight: CGFloat = 44
    static let bottomHeight: CGFloat = 52
}

// MARK: - Thanh dưới

struct EditorBottomBar: View {
    let state: EditorState
    let translator: TranslateController
    let actions: EditorActions
    private static let swatches: [RGBA] = [.red, .yellow, .green, .blue, .white]

    var body: some View {
        HStack(spacing: 12) {
            if let error = state.saveError {
                SwiftUI.Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).lineLimit(1)
                Button("Chọn thư mục khác", action: actions.chooseFolder)
            } else if translator.isBusy {
                ProgressView().controlSize(.small)
                Text(translator.phase == .recognizing ? "Đang nhận chữ…" : "Đang dịch…").foregroundStyle(.secondary)
                Button("Huỷ") { translator.cancel(); actions.focusCanvas() }
            } else if let message = translator.message {
                SwiftUI.Label(message, systemImage: "character.bubble").lineLimit(1)
                if translator.needsLanguagePack { Button("Quản lý gói ngôn ngữ…") { TranslateController.openLanguageSettings() } }
            } else if state.tool == .crop {
                cropControls
            } else if state.tool == .select && state.selectedAnnotation == nil {
                Text("Bấm vào một nét vẽ để chọn. Giữ ⌘ ở công cụ bất kỳ để chọn nhanh.").foregroundStyle(.secondary)
            } else {
                styleControls
            }
            Spacer(minLength: 8)
            if translator.canCopyText {
                Button("Copy chữ", action: actions.copyText).help("Copy chữ trong ảnh (⇧⌘C)")
            }
            DragSourceRepresentable(make: actions.dragView).frame(width: 64, height: 28).help("Kéo ảnh đã sửa ra Finder, Zalo, Xcode…")
            Button("Copy", action: actions.copy).help("Copy ảnh đã sửa (⌘C)")
            if !state.readOnly {
                Button("Lưu", action: actions.save).buttonStyle(.borderedProminent).help("Ghi đè file đã chụp (⌘S)")
            }
        }
        .controlSize(.regular)
        .padding(.horizontal, 12)
        .frame(height: EditorBarsLayout.bottomHeight)
        .background(.bar)
    }

    // MARK: Thuộc tính nét vẽ

    @ViewBuilder private var styleControls: some View {
        let tool = state.styleTool
        let s = state.currentStyle
        if tool != .redact || s.redactMode == .solid {
            HStack(spacing: 10) {
                ForEach(Self.swatches, id: \.self) { c in
                    Circle().fill(Color(cgColor: c.cgColor)).frame(width: 20, height: 20)
                        .overlay(Circle().stroke(Color.primary.opacity(s.color == c ? 0.9 : 0.25), lineWidth: s.color == c ? 2 : 1))
                        .onTapGesture { set { $0.color = c } }
                }
                ColorPicker("", selection: Binding(
                    get: { Color(cgColor: s.color.cgColor) },
                    set: { color in
                        guard let c = NSColor(color).usingColorSpace(.sRGB) else { return }
                        set { $0.color = RGBA(r: c.redComponent, g: c.greenComponent, b: c.blueComponent, a: c.alphaComponent) }
                    }), supportsOpacity: false).labelsHidden().frame(width: 28).padding(.leading, 2)
            }
            .padding(.trailing, 6)
        }
        switch tool {
        case .arrow, .line, .rect, .ellipse, .pen, .highlight:
            slider("Độ dày", value: s.width, range: tool == .highlight ? 8...48 : 2...24) { $0.width = $1 }
            if tool == .rect || tool == .ellipse {
                Toggle("Tô đặc", isOn: Binding(get: { s.filled }, set: { v in set { $0.filled = v } })).toggleStyle(.checkbox)
            }
            if tool == .rect {
                Toggle("Bo góc", isOn: Binding(get: { s.cornerRadius > 0 }, set: { v in set { $0.cornerRadius = v ? 12 : 0 } })).toggleStyle(.checkbox)
            }
        case .text:
            slider("Cỡ chữ", value: s.fontSize, range: 14...96) { $0.fontSize = $1 }
            Picker("", selection: Binding(get: { s.textBackground }, set: { v in set { $0.textBackground = v } })) {
                Text("Không nền").tag(TextBackground.none)
                Text("Nền đặc").tag(TextBackground.solid)
                Text("Viền").tag(TextBackground.outline)
            }.labelsHidden().frame(width: 110)
        case .counter:
            slider("Cỡ", value: s.fontSize, range: 16...64) { $0.fontSize = $1 }
        case .redact:
            Picker("", selection: Binding(get: { s.redactMode }, set: { v in set { $0.redactMode = v } })) {
                Text("Làm vỡ ô").tag(RedactMode.pixelate)
                Text("Làm mờ").tag(RedactMode.blur)
                Text("Che đặc").tag(RedactMode.solid)
            }.pickerStyle(.segmented).labelsHidden().frame(width: 240)
        default:
            EmptyView()
        }
    }

    private func slider(_ title: String, value: Double, range: ClosedRange<Double>,
                        apply: @escaping (inout AnnotationStyle, Double) -> Void) -> some View {
        HStack(spacing: 6) {
            Text(title).foregroundStyle(.secondary)
            Slider(value: Binding(get: { value }, set: { v in set { apply(&$0, v.rounded()) } }), in: range) { editing in
                editing ? state.beginStyleChange() : state.endStyleChange()
            }.frame(width: 110)
            Text("\(Int(value))").monospacedDigit().foregroundStyle(.secondary).frame(width: 24, alignment: .leading)
        }
    }

    private func set(_ change: (inout AnnotationStyle) -> Void) {
        var s = state.currentStyle
        change(&s)
        state.updateStyle(s)
    }

    // MARK: Cắt, xoay, lật

    @ViewBuilder private var cropControls: some View {
        Picker("", selection: Binding(get: { state.cropAspect }, set: { state.cropAspect = $0; actions.aspectChanged() })) {
            ForEach(CropAspect.allCases) { Text($0.label).tag($0) }
        }.pickerStyle(.segmented).labelsHidden().frame(width: 220)
        HStack(spacing: 4) {
            Button { actions.rotate(false) } label: { Image(systemName: "rotate.left") }.help("Xoay trái 90°")
            Button { actions.rotate(true) } label: { Image(systemName: "rotate.right") }.help("Xoay phải 90°")
            Button { actions.flip(true) } label: { Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right") }.help("Lật ngang")
            Button { actions.flip(false) } label: { Image(systemName: "arrow.up.and.down.righttriangle.up.righttriangle.down") }.help("Lật dọc")
        }
        Button("Huỷ", action: actions.cancelCrop)
        Button("Áp dụng", action: actions.applyCrop)
    }
}

/// Bọc NSView nguồn kéo-thả (Nhiệm vụ 17) vào SwiftUI.
struct DragSourceRepresentable: NSViewRepresentable {
    let make: () -> NSView
    func makeNSView(context: Context) -> NSView { make() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
