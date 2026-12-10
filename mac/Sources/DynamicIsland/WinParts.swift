import SwiftUI

/// Pieces of the Windows panel, measured from its XAML, used by the Hạn chót / Lịch học / Trồng
/// cây tabs so they look the same on both.
extension Color {
    /// #RRGGBB or #AARRGGBB.
    init(hex: String) {
        var s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        if s.count == 6 { s = "FF" + s }
        let v = UInt64(s, radix: 16) ?? 0xFFFFFFFF
        self.init(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255, opacity: Double((v >> 24) & 0xFF) / 255)
    }
    /// White at a WPF alpha byte (0x88 → 0.53).
    static func w(_ a: Int) -> Color { Color.white.opacity(Double(a) / 255) }
}

/// One choice in a segmented row (Windows: Segment): rounded 8, 12·4 padding, 12 semibold.
struct Seg: View {
    let label: String
    let on: Bool
    var padH: CGFloat = 12, padV: CGFloat = 4
    var underline = false
    let action: () -> Void
    var body: some View {
        Text(label)
            .font(.system(size: 12, weight: .semibold))
            .underline(underline)
            .foregroundStyle(on ? Color.white : Color.w(0xA0))
            .padding(.horizontal, padH).padding(.vertical, padV)
            .background(RoundedRectangle(cornerRadius: 8).fill(on ? Color.w(0x38) : .clear))
            .tap(action)
    }
}

/// The dark track segments sit in (#1AFFFFFF, rounded 10, padding 3).
struct SegTrack<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        HStack(spacing: 2) { content }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.w(0x1A)))
    }
}

/// Windows' ActionButton: rounded 14, 12.5 semibold, padding 14·5.
struct ActionButton: View {
    let title: String
    var background: Color = Color.w(0x1A)
    var foreground: Color = .white
    var padH: CGFloat = 14, padV: CGFloat = 5
    var fill = false
    let action: () -> Void
    var body: some View {
        Text(title)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .frame(maxWidth: fill ? .infinity : nil)
            .padding(.horizontal, padH).padding(.vertical, padV)
            .background(RoundedRectangle(cornerRadius: 14).fill(background))
            .tap(action)
    }
}

/// A text box on the dark panel (#1AFFFFFF, rounded 10, 32 high) with a leading icon and a
/// placeholder; Enter submits, Esc cancels. Keeps the panel open while you type.
struct InputBox: View {
    var icon: String? = nil
    var iconColor: Color = .white
    let placeholder: String
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    var onSubmit: () -> Void
    var onEscape: () -> Void = {}
    @EnvironmentObject var model: IslandModel

    var body: some View {
        HStack(spacing: 8) {
            if let icon { Image(systemName: icon).font(.system(size: 11.5, weight: .bold)).foregroundStyle(iconColor) }
            ZStack(alignment: .leading) {
                if text.isEmpty {
                    Text(placeholder).font(.system(size: 12)).foregroundStyle(Color.w(0x88)).lineLimit(1).allowsHitTesting(false)
                }
                TextField("", text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
                    .focused(focus)
                    .onSubmit(onSubmit)
                    .onExitCommand { onEscape(); focus.wrappedValue = false }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.w(0x1A)))
        .onChange(of: focus.wrappedValue) { model.typing = $0 }
    }
}

/// Windows' small on/off switch (38 × 22).
struct SmallSwitch: View {
    let on: Bool
    var tint: Color = Theme.schedule
    let action: () -> Void
    var body: some View {
        ZStack(alignment: on ? .trailing : .leading) {
            Capsule().fill(on ? tint : Color.w(0x40)).frame(width: 38, height: 22)
            Circle().fill(.white).frame(width: 16, height: 16).padding(.horizontal, 3)
        }
        .frame(width: 38, height: 22)
        .tap(action)
    }
}

/// A dashed rounded outline (sessions typed in by hand).
struct DashedBox: View {
    let colour: Color
    var body: some View {
        RoundedRectangle(cornerRadius: 9).strokeBorder(colour, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .allowsHitTesting(false)
    }
}
