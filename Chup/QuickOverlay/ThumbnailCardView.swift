import ChupCore
import SwiftUI
import UniformTypeIdentifiers

/// Trạng thái một thẻ ảnh thu nhỏ.
@MainActor @Observable
final class CardModel {
    let image: CGImage
    let thumbnail: NSImage
    let item: HistoryItem?
    var fileURL: URL?
    var saveError: String?
    var isHovering = false

    init(image: CGImage, item: HistoryItem?, result: OutputResult) {
        self.image = image
        let thumb = (try? ImageEncoder.thumbnail(from: image, maxWidth: 480)) ?? image
        thumbnail = NSImage(cgImage: thumb, size: NSSize(width: thumb.width, height: thumb.height))
        self.item = item
        fileURL = result.fileURL
        saveError = result.error?.localizedDescription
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

/// Các thao tác của thẻ, do QuickOverlayController cung cấp.
struct CardActions {
    var copy: () -> Void
    var saveAs: () -> Void
    var showInFinder: () -> Void
    var delete: () -> Void
    var close: () -> Void
    var chooseFolder: () -> Void
    var edit: () -> Void
}

struct ThumbnailCardView: View {
    let model: CardModel
    let actions: CardActions

    var body: some View {
        ZStack {
            Image(nsImage: model.thumbnail)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            if model.isHovering {
                RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.45))
                VStack(spacing: 6) {
                    if model.item != nil {
                        Button("Chỉnh sửa", action: actions.edit)
                    }
                    Button("Copy", action: actions.copy)
                    Button("Lưu thành…", action: actions.saveAs)
                }
                .buttonStyle(CardButtonStyle())
                hoverCorners
            }

            if let error = model.saveError {
                VStack {
                    Spacer()
                    VStack(spacing: 4) {
                        Text("Không lưu được file").font(.caption.bold())
                        Button("Chọn thư mục khác", action: actions.chooseFolder)
                            .buttonStyle(CardButtonStyle())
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
        .onTapGesture { if model.item != nil { actions.edit() } }
        .onDrag { model.itemProvider() }
        .animation(.easeOut(duration: 0.15), value: model.isHovering)
    }

    private var hoverCorners: some View {
        VStack {
            HStack {
                iconButton("xmark", "Đóng", actions.close)
                Spacer()
            }
            Spacer()
            HStack {
                if model.fileURL != nil {
                    iconButton("folder", "Hiện trong Finder", actions.showInFinder)
                }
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
                .frame(width: 22, height: 22)
                .background(.black.opacity(0.6), in: Circle())
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private struct CardButtonStyle: ButtonStyle {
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
