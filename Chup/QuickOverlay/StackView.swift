import AppKit
import ChupCore
import SwiftUI

/// Trạng thái hiển thị của chồng thẻ.
@MainActor @Observable
final class StackModel {
    var cards: [CardModel] = []          // cũ → mới
    var isExpanded = false
    var hoveredID: UUID?
    var panelHovering = false
    var position: OverlayPosition = .bottomLeft
    var autoSave = true
    /// Lưới khi xoè (controller tính theo màn hình).
    var grid = StackGrid(count: 0, maxSize: .zero)
    /// Khung từng thẻ trong toạ độ của panel (gốc trên-trái), để AppKit biết chuột đang trên thẻ nào.
    @ObservationIgnored var cardFrames: [UUID: CGRect] = [:]

    var top: CardModel? { cards.last }

    /// Thẻ ở từng ô của lưới xoè (khoá: hàng × số cột + cột); thẻ mới nhất ở góc gần mép màn hình.
    var gridCells: [Int: CardModel] {
        var out: [Int: CardModel] = [:]
        for (i, card) in cards.reversed().enumerated() {
            let slot = grid.slot(i, position: position)
            out[slot.row * grid.columns + slot.column] = card
        }
        return out
    }
}

/// Thao tác của cả chồng.
struct StackActions {
    var expand: () -> Void
    var collapse: () -> Void
    var dragChanged: () -> Void
    var dragEnded: () -> Void
}

enum StackLayout {
    static let padding: CGFloat = 12
    static let peek: CGFloat = 8
    static let spacing: CGFloat = 8
    static let header: CGFloat = 30
    static let maxPeeks = 2
}

struct StackView: View {
    let model: StackModel
    let cardActions: (CardModel) -> CardActions
    let actions: StackActions

    var body: some View {
        Group {
            if model.isExpanded { expanded } else { collapsed }
        }
        .coordinateSpace(name: "stack")
        .onPreferenceChange(CardFramesKey.self) { frames in
            MainActor.assumeIsolated { model.cardFrames = frames }
        }
    }

    // MARK: - Thu gọn

    @ViewBuilder private var collapsed: some View {
        if let top = model.top {
            let behind = Array(model.cards.dropLast().suffix(StackLayout.maxPeeks))
            let up = model.position.expandsUpward
            ZStack(alignment: up ? .bottom : .top) {
                // Thẻ cũ ló ra phía trong màn hình, nhỏ dần
                ForEach(Array(behind.enumerated()), id: \.element.id) { index, card in
                    let depth = CGFloat(behind.count - index)
                    RoundedRectangle(cornerRadius: 11)
                        .fill(.regularMaterial)
                        .overlay(Image(nsImage: card.thumbnail).resizable().aspectRatio(contentMode: .fill)
                            .clipShape(RoundedRectangle(cornerRadius: 8)).padding(4).opacity(0.6))
                        .frame(width: top.cardSize.width, height: top.cardSize.height)
                        .scaleEffect(1 - 0.04 * depth)
                        .offset(y: (up ? -1 : 1) * StackLayout.peek * depth)
                        .onTapGesture(perform: actions.expand)
                }
                card(top, onTap: model.cards.count > 1 ? actions.expand : nil)
            }
            .overlay(alignment: model.position.isTrailing ? .topLeading : .topTrailing) {
                if model.cards.count > 1 {
                    Button(action: actions.expand) {
                        Text("\(model.cards.count)")
                            .font(.system(size: 12, weight: .bold)).monospacedDigit()
                            .padding(.horizontal, 7).frame(minWidth: 24, minHeight: 24)
                            .background(Color.accentColor, in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .help("Xem \(model.cards.count) ảnh")
                    .offset(x: model.position.isTrailing ? -8 : 8, y: -8)
                }
            }
            .overlay(alignment: .top) { grip.offset(y: -10) }
            .padding(StackLayout.padding)
        }
    }

    /// Thanh cầm để kéo đổi vị trí.
    @ViewBuilder private var grip: some View {
        if model.panelHovering {
            Capsule().fill(.secondary).frame(width: 36, height: 5)
                .padding(.vertical, 3).padding(.horizontal, 10)
                .contentShape(Rectangle())
                .help("Kéo để đổi vị trí")
                .gesture(DragGesture(minimumDistance: 2)
                    .onChanged { _ in actions.dragChanged() }
                    .onEnded { _ in actions.dragEnded() })
        }
    }

    // MARK: - Xoè

    private var expanded: some View {
        VStack(spacing: 6) {
            HStack {
                Text("\(model.cards.count) ảnh vừa chụp").font(.headline)
                Spacer()
                Button("Thu gọn", action: actions.collapse)
            }
            .frame(height: StackLayout.header)
            ScrollView {
                let cells = model.gridCells
                Grid(horizontalSpacing: StackGrid.spacing, verticalSpacing: StackGrid.spacing) {
                    ForEach(0..<model.grid.rows, id: \.self) { row in
                        GridRow {
                            ForEach(0..<model.grid.columns, id: \.self) { column in
                                if let c = cells[row * model.grid.columns + column] {
                                    card(c, size: StackGrid.cell)
                                } else {
                                    Color.clear.frame(width: StackGrid.cell.width, height: StackGrid.cell.height)
                                }
                            }
                        }
                    }
                }
            }
            .scrollIndicators(.automatic)
            // Vừa xoè đã thấy phía có ảnh mới nhất (gần mép màn hình).
            .defaultScrollAnchor(model.position.expandsUpward ? .bottom : .top)
        }
        .padding(StackLayout.padding)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    private func card(_ c: CardModel, size: CGSize? = nil, onTap: (() -> Void)? = nil) -> some View {
        ThumbnailCardView(model: c, isHovering: model.hoveredID == c.id,
                          needsSave: c.fileURL == nil && (!model.autoSave || c.video != nil), actions: cardActions(c), onTap: onTap)
            .frame(width: (size ?? c.cardSize).width, height: (size ?? c.cardSize).height)
            // Ô lưới: nền riêng để các ảnh khác tỉ lệ vẫn thẳng hàng (vật liệu của thẻ lẫn vào nền panel).
            .background(size == nil ? Color.clear : Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
            .background(GeometryReader { g in
                Color.clear.preference(key: CardFramesKey.self, value: [c.id: g.frame(in: .named("stack"))])
            })
    }
}

private struct CardFramesKey: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Bọc StackView: theo dõi chuột bằng tracking area `.activeAlways` (onHover của SwiftUI không chạy trong
/// panel không lấy focus), nhận cú bấm đầu tiên, Esc để thu gọn.
final class StackHostingView: NSHostingView<StackView> {
    var onHover: ((CGPoint?) -> Void)?
    var onEscape: (() -> Void)?
    private var area: NSTrackingArea?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let new = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                 owner: self, userInfo: nil)
        addTrackingArea(new)
        area = new
    }

    override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); report(event) }
    override func mouseMoved(with event: NSEvent) { super.mouseMoved(with: event); report(event) }
    override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); onHover?(nil) }

    /// Toạ độ gốc trên-trái như SwiftUI.
    private func report(_ event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        onHover?(isFlipped ? p : CGPoint(x: p.x, y: bounds.height - p.y))
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onEscape?() } else { super.keyDown(with: event) }
    }
}
