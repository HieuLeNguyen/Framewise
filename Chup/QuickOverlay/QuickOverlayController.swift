import AppKit
import ChupCore
import SwiftUI
import UniformTypeIdentifiers

/// Chồng thẻ ảnh thu nhỏ ở góc dưới-trái màn hình sau mỗi lần chụp.
@MainActor
final class QuickOverlayController {
    @MainActor private final class Card {
        let model: CardModel
        let panel: QuickOverlayPanel
        var hideTask: Task<Void, Never>?
        init(model: CardModel, panel: QuickOverlayPanel) {
            self.model = model
            self.panel = panel
        }
    }

    private static let maxCards = 5
    private static let margin: CGFloat = 16
    private static let spacing: CGFloat = 10
    private static let maxThumb = CGSize(width: 220, height: 160)
    private static let autoHide: Duration = .seconds(6)

    private let output: OutputService
    private let history: HistoryStore?
    private var cards: [Card] = []          // cũ nhất trước; thẻ mới nhất nằm dưới cùng
    private var screen: NSScreen?
    /// Bấm vào ảnh hoặc nút Chỉnh sửa trên thẻ.
    var onEdit: ((UUID) -> Void)?

    init(output: OutputService, history: HistoryStore?) {
        self.output = output
        self.history = history
    }

    func show(image: CGImage, item: HistoryItem?, result: OutputResult) {
        if cards.isEmpty {
            let mouse = NSEvent.mouseLocation
            screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        }
        let model = CardModel(image: image, item: item, result: result)
        let panel = QuickOverlayPanel(size: Self.cardSize(for: image))
        let card = Card(model: model, panel: panel)
        let host = CardHostingView(rootView: ThumbnailCardView(model: model, actions: actions(for: card)))
        host.onHoverChange = { [weak self] hovering in
            model.isHovering = hovering
            // Rê chuột giữ thẻ; rời chuột thì đếm lại từ đầu.
            if hovering { card.hideTask?.cancel() } else { self?.scheduleHide(card) }
        }
        panel.contentView = host

        cards.append(card)
        while cards.count > Self.maxCards { remove(cards[0]) }
        layout(animatedExcept: card)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 1 }
        scheduleHide(card)
        #if DEBUG
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST_HOVER"] != nil { host.onHoverChange?(true) }
        #endif
    }

    // MARK: - Bố cục

    private static func cardSize(for image: CGImage) -> CGSize {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let scale = min(maxThumb.width / w, maxThumb.height / h, 1)
        // Đủ rộng cho các nút khi rê chuột, kể cả ảnh rất hẹp
        return CGSize(width: max(140, (w * scale).rounded()) + 8, height: max(100, (h * scale).rounded()) + 8)
    }

    private func layout(animatedExcept newCard: Card? = nil) {
        guard let visible = (screen ?? NSScreen.main)?.visibleFrame else { return }
        var y = visible.minY + Self.margin
        for card in cards.reversed() {
            let frame = CGRect(origin: CGPoint(x: visible.minX + Self.margin, y: y), size: card.panel.frame.size)
            if card === newCard {
                card.panel.setFrame(frame, display: false)
            } else {
                NSAnimationContext.runAnimationGroup { $0.duration = 0.2; card.panel.animator().setFrame(frame, display: true) }
            }
            y = frame.maxY + Self.spacing
        }
    }

    // MARK: - Tự ẩn

    private func scheduleHide(_ card: Card) {
        card.hideTask?.cancel()
        card.hideTask = Task { [weak self, weak card] in
            try? await Task.sleep(for: Self.autoHide)
            guard !Task.isCancelled, let self, let card else { return }
            self.dismiss(card)
        }
    }

    private func dismiss(_ card: Card) {
        card.hideTask?.cancel()
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; card.panel.animator().alphaValue = 0 }) { [weak self] in
            MainActor.assumeIsolated {
                self?.remove(card)
                self?.layout()
            }
        }
    }

    private func remove(_ card: Card) {
        card.hideTask?.cancel()
        card.panel.orderOut(nil)
        cards.removeAll { $0 === card }
    }

    // MARK: - Thao tác

    private func actions(for card: Card) -> CardActions {
        CardActions(
            copy: { [weak self] in
                self?.output.copyToClipboard(card.model.image)
                self?.dismiss(card)
            },
            saveAs: { [weak self] in self?.saveAs(card) },
            showInFinder: { [weak self] in
                guard let url = card.model.fileURL else { return }
                NSWorkspace.shared.activateFileViewerSelecting([url.resolvingSymlinksInPath()])
                self?.dismiss(card)
            },
            delete: { [weak self] in self?.delete(card) },
            close: { [weak self] in self?.dismiss(card) },
            chooseFolder: { [weak self] in self?.retrySave(card) },
            edit: { [weak self] in
                guard let id = card.model.item?.id else { return }
                self?.dismiss(card)
                self?.onEdit?(id)
            }
        )
    }

    private func saveAs(_ card: Card) {
        card.hideTask?.cancel()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png, .jpeg]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = card.model.fileURL?.lastPathComponent
            ?? "\(FileNamer.baseName(for: Date())).png"
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return scheduleHide(card) }
        let format: ImageFormat = url.pathExtension.lowercased() == "png" ? .png : .jpg
        do {
            try ImageEncoder.data(from: card.model.image, format: format).write(to: url, options: .atomic)
            dismiss(card)
        } catch {
            card.model.saveError = error.localizedDescription
            scheduleHide(card)
        }
    }

    private func delete(_ card: Card) {
        let model = card.model
        dismiss(card)
        Task {
            if let url = model.fileURL { try? await output.deleteFile(url) }
            if let id = model.item?.id { try? await history?.remove(id) }
        }
    }

    private func retrySave(_ card: Card) {
        card.hideTask?.cancel()
        guard output.folders.chooseFolder() else { return scheduleHide(card) }
        Task {
            let result = await output.saveFile(card.model.image)
            card.model.fileURL = result.fileURL
            card.model.saveError = result.error?.localizedDescription
            if let id = card.model.item?.id, let url = result.fileURL {
                try? await history?.setExportedURL(url, for: id)
            }
            scheduleHide(card)
        }
    }
}
