import ChalkboxCore
import SwiftUI

struct PickerView: View {
    let state: PickerState
    let onPick: (Int) -> Void
    let onCancel: () -> Void

    private let tileWidth: CGFloat = 200

    private var aspect: CGFloat {
        let v = state.screen.visibleFrame
        return v.height > 0 ? v.width / v.height : 16 / 10
    }

    var body: some View {
        let visible = state.screen.visibleRect
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.45)
                .contentShape(Rectangle())
                .onTapGesture(perform: onCancel)

            if let i = state.highlighted, state.boxes.indices.contains(i) {
                let r = Geometry.viewRect(for: state.boxes[i].rect, in: visible).insetBy(dx: 3, dy: 3)
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.accentColor.opacity(0.28))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white, lineWidth: 2))
                    .frame(width: r.width, height: r.height)
                    .offset(x: r.minX, y: r.minY)
                    .allowsHitTesting(false)
                    .animation(.easeOut(duration: 0.12), value: i)
            }

            panel
                .frame(width: visible.width, height: visible.height)
                .offset(x: visible.minX, y: visible.minY)
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }

    private var panel: some View {
        VStack(spacing: 14) {
            Text(state.appName.map { "Move \($0) to…" } ?? "Move window to…")
                .font(.title3.weight(.semibold))
            if state.boxes.isEmpty {
                Text("No boxes on this display. Open Edit Boxes… to draw some.")
                    .foregroundStyle(.secondary)
            } else {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.fixed(tileWidth + 16), spacing: 12),
                        count: min(state.boxes.count, 5)
                    ),
                    spacing: 12
                ) {
                    ForEach(Array(state.boxes.enumerated()), id: \.element.id) { index, box in
                        tile(index: index, box: box)
                    }
                }
            }
            Text("Press a number or click  ·  arrows + ↩  ·  Esc to cancel")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.15)))
    }

    private func tile(index: Int, box: Box) -> some View {
        let highlighted = state.highlighted == index
        let miniHeight = tileWidth / aspect
        return VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 5)
                    .fill(.black.opacity(0.35))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(0.2)))
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.accentColor.opacity(highlighted ? 0.9 : 0.6))
                    .frame(
                        width: max(2, box.rect.w * tileWidth - 4),
                        height: max(2, box.rect.h * miniHeight - 4)
                    )
                    .offset(x: box.rect.x * tileWidth + 2, y: box.rect.y * miniHeight + 2)
            }
            .frame(width: tileWidth, height: miniHeight)

            HStack(spacing: 6) {
                if index < 10 {
                    Text("\((index + 1) % 10)")
                        .font(.system(.callout, design: .rounded).weight(.bold))
                        .frame(width: 20, height: 20)
                        .background(highlighted ? Color.white : Color.white.opacity(0.2), in: Circle())
                        .foregroundStyle(highlighted ? Color.black : Color.white)
                }
                Text(box.name).lineLimit(1)
                Spacer(minLength: 0)
                if let combo = box.shortcut {
                    Text(combo.shortcut.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(highlighted ? Color.white.opacity(0.14) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { inside in if inside { state.highlighted = index } }
        .onTapGesture { onPick(index) }
    }
}
