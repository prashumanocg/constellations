import SwiftUI

// SwiftUI takes on effects popular in React libraries: spotlight card, border beam, shimmer button, meteors.

let accent = Color(hue: 0.105, saturation: 0.42, brightness: 0.98)

private final class Hover: ObservableObject { @Published var point: CGPoint? }

/// A soft glow that follows the cursor.
private struct Spotlight: ViewModifier {
    let radius: CGFloat
    @StateObject private var hover = Hover()

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { box in
                    if let p = hover.point {
                        RadialGradient(colors: [.white.opacity(0.16), .clear],
                                       center: UnitPoint(x: p.x / box.size.width, y: p.y / box.size.height),
                                       startRadius: 0, endRadius: radius)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .allowsHitTesting(false)
            }
            .onContinuousHover { phase in
                if case let .active(p) = phase { hover.point = p } else { hover.point = nil }
            }
    }
}

/// A light running round the edge of the selected card.
private struct BorderBeam: ViewModifier {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        content.overlay {
            if on {
                let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                shape.stroke(accent.opacity(0.55), lineWidth: 1.5)
                if !still {
                    TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                        let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3) / 3
                        shape.stroke(AngularGradient(colors: [.clear, .clear, .clear, accent, .white],
                                                     center: .center, angle: .degrees(turn * 360)), lineWidth: 2)
                    }
                }
            }
        }
    }
}

extension View {
    func spotlight(radius: CGFloat = 80) -> some View { modifier(Spotlight(radius: radius)) }
    func borderBeam(_ on: Bool) -> some View { modifier(BorderBeam(on: on)) }

    func panel() -> some View {
        padding(16)
            .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.white.opacity(0.08)))
    }
}

struct ShimmerButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.black.opacity(0.85))
                .frame(maxWidth: .infinity).padding(.vertical, 11)
                .background(accent)
                .overlay {
                    if !still {
                        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                            GeometryReader { box in
                                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.8) / 2.8
                                LinearGradient(colors: [.clear, .white.opacity(0.65), .clear], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: 90)
                                    .offset(x: -90 + (box.size.width + 180) * t)
                            }
                        }
                        .allowsHitTesting(false)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.defaultAction)
    }
}

/// Segmented control whose highlight slides to the chosen option.
struct SlidingPicker<T: Hashable & RawRepresentable>: View where T.RawValue == String {
    let options: [T]
    @Binding var selection: T
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let on = option == selection
                Button {
                    withAnimation(still ? nil : .spring(response: 0.32, dampingFraction: 0.82)) { selection = option }
                } label: {
                    Text(option.rawValue).font(.system(size: 12, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? .white : .white.opacity(0.65))
                        .lineLimit(1).frame(maxWidth: .infinity).padding(.vertical, 6)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.white.opacity(0.14))
                                    .matchedGeometryEffect(id: "pill", in: space)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// Shooting stars behind the welcome title.
struct Meteors: View {
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { context in
            Canvas { g, size in
                var rng = Seeded(state: 11)
                let time = context.date.timeIntervalSinceReferenceDate
                for _ in 0..<60 {
                    let p = CGPoint(x: Double.random(in: 0...size.width, using: &rng), y: Double.random(in: 0...size.height, using: &rng))
                    g.fill(Path(ellipseIn: CGRect(x: p.x, y: p.y, width: 1.2, height: 1.2)), with: .color(.white.opacity(0.35)))
                }
                for _ in 0..<7 {
                    let period = Double.random(in: 2.5...5, using: &rng)
                    let start = Double.random(in: 0...(size.width * 1.2), using: &rng)
                    let t = (time / period + Double.random(in: 0...1, using: &rng)).truncatingRemainder(dividingBy: 1)
                    let head = CGPoint(x: start - t * 260, y: -20 + t * (size.height + 60))
                    let tail = CGPoint(x: head.x + 46, y: head.y - 34)
                    var streak = Path()
                    streak.move(to: head)
                    streak.addLine(to: tail)
                    g.stroke(streak, with: .linearGradient(Gradient(colors: [accent.opacity(1 - t), .clear]), startPoint: head, endPoint: tail),
                             lineWidth: 1.5)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
