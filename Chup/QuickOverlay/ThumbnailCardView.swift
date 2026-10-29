import ChupCore
import SwiftUI
import UniformTypeIdentifiers

/// Một ảnh vừa chụp trong chồng thẻ.
@MainActor @Observable
final class CardModel: Identifiable {
    let id = UUID()
    let image: CGImage
    let thumbnail: NSImage
    let item: HistoryItem?
    var fileURL: URL?
    var saveError: String?

    init(image: CGImage, item: HistoryItem?, fileURL: URL?, saveError: String? = nil) {
        self.image = image
        let thumb = (try? ImageEncoder.thumbnail(from: image, maxWidth: 480)) ?? image
        thumbnail = NSImage(cgImage: thumb, size: NSSize(width: thumb.width, height: thumb.height))
        self.item = item
        self.fileURL = fileURL
        self.saveError = saveError
    }

    /// Kích thước thẻ (điểm): ảnh vừa khung 220×160, đủ rộng cho các nút.
    var cardSize: CGSize {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let scale = min(220 / w, 160 / h, 1)
        return CGSize(width: max(150, (w * scale).rounded()) + 8, height: max(104, (h * scale).rounded()) + 8)
    }

    /// Kéo ra ngoài: file đã lưu nếu có, không thì ảnh PNG trong bộ nhớ.
    func itemProvider() -> NSItemProvider {
        if let fileURL, let provider = NSItemProvider(contentsOf: fileURL) { return provider }
        let provider = NSItemProvider()
        let image = self.image
        provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { done in
            done(try? ImageEncoder.data(from: image, format: .png), nil)
            return nil
        }
        provider.suggestedName = FileNamer.baseName(for: Date())
        return provider
    }
}

/// Các thao tác của một thẻ.
struct CardActions {
    var copy: () -> Void
    var save: () -> Void          // "Lưu" khi tắt tự lưu, hoặc "Lưu thành…"
    var showInFinder: () -> Void
    var delete: () -> Void
    var close: () -> Void
    var chooseFolder: () -> Void
    var edit: () -> Void
    var translate: () -> Void
}

struct ThumbnailCardView: View {
    let model: CardModel
    let isHovering: Bool
    /// Tự lưu đang tắt và ảnh chưa có file: nút chính là "Lưu".
    let needsSave: Bool
    let actions: CardActions
    /// Bấm vào ảnh (không trúng nút): thẻ trên cùng dùng để xoè chồng.
    var onTap: (() -> Void)?

    var body: some View {
        ZStack {
            Image(nsImage: model.thumbnail)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            if isHovering {
                RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.45))
                VStack(spacing: 6) {
                    Button("Copy", action: actions.copy)
                    Button(needsSave ? "Lưu" : "Lưu thành…", action: actions.save)
                }
                .buttonStyle(CardButtonStyle())
                corners
            }

            if let error = model.saveError {
                VStack {
                    Spacer()
                    VStack(spacing: 4) {
                        Text("Không lưu được file").font(.caption.bold())
                        Button("Chọn thư mục khác", action: actions.chooseFolder).buttonStyle(CardButtonStyle())
                    }
                    .help(error)
                    .frame(maxWidth: .infinity)
                    .padding(6)
                    .background(.red.opacity(0.85), in: RoundedRectangle(cornerRadius: 6))
                    .foregroundStyle(.white)
                }
            }
        }
        .padding(4)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 11))
        .contentShape(Rectangle())
        .onTapGesture { onTap?() }
        .onDrag { model.itemProvider() }
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }

    private var corners: some View {
        VStack {
            HStack {
                iconButton("xmark", "Đóng", actions.close)
                Spacer()
                if model.item != nil {
                    iconButton("translate", "Dịch chữ trong ảnh", actions.translate)
                    iconButton("pencil", "Chỉnh sửa", actions.edit)
                }
            }
            Spacer()
            HStack {
                if model.fileURL != nil { iconButton("folder", "Hiện trong Finder", actions.showInFinder) }
                Spacer()
                iconButton("trash", "Xoá", actions.delete)
            }
        }
        .padding(6)
    }

    private func iconButton(_ symbol: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 24, height: 24)
                .background(.black.opacity(0.6), in: Circle())
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .frame(minWidth: 96)
            .background(.white.opacity(configuration.isPressed ? 0.75 : 0.95), in: Capsule())
            .foregroundStyle(.black)
    }
}
