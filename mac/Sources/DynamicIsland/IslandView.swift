import SwiftUI

/// The black shape hanging from the top: square top corners (they sit under the menu bar,
/// against the real notch), round bottom ones.
struct NotchShape: Shape {
    var radius: CGFloat
    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }
    func path(in r: CGRect) -> Path {
        var p = Path()
        let rad = min(radius, r.height / 2, r.width / 2)
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - rad))
        p.addArc(center: CGPoint(x: r.maxX - rad, y: r.maxY - rad), radius: rad, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX + rad, y: r.maxY))
        p.addArc(center: CGPoint(x: r.minX + rad, y: r.maxY - rad), radius: rad, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.closeSubpath()
        return p
    }
}

struct IslandView: View {
    @EnvironmentObject var model: IslandModel

    private var size: CGSize {
        if model.expanded { return model.expandedSize }
        if model.alert != nil { return CGSize(width: model.collapsedWidth, height: model.notchSize.height + 50) }
        return CGSize(width: model.collapsedWidth, height: model.notchSize.height)
    }
    private var radius: CGFloat { model.expanded ? 23 : model.alert != nil ? 20 : 9 }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                if model.expanded {
                    AmbientBackdrop(palette: model.tab == .deadlines ? .none : model.music.palette, moving: model.expanded)
                        .transition(.opacity)
                } else {
                    Color.black
                }
                content
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .clipShape(NotchShape(radius: radius))
            .overlay(NotchShape(radius: radius).stroke(Color.white.opacity(model.expanded ? 0.10 : 0), lineWidth: 1))
            .softShadow(model.expanded ? 0.5 : 0, radius: 18, y: 8)
            .animation(.spring(response: 0.4, dampingFraction: 0.82), value: model.expanded)
            .animation(.spring(response: 0.4, dampingFraction: 0.82), value: model.alert)
            .animation(.spring(response: 0.4, dampingFraction: 0.82), value: model.collapsedWidth)
            Spacer(minLength: 0)
        }
        .frame(width: NotchController.windowSize.width, height: NotchController.windowSize.height, alignment: .top)
    }

    @ViewBuilder private var content: some View {
        if model.expanded {
            ExpandedView()
                .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
        } else if let a = model.alert {
            VStack(spacing: 0) {
                CollapsedView().frame(height: model.notchSize.height)
                HStack(spacing: 10) {
                    Group {
                        if let k = a.tree {
                            TreeView(kind: k, dead: a.treeDead, animated: false, size: 26)
                                .frame(width: 30, height: 30).background(Circle().fill(a.treeDead ? Theme.rgb(0x3A, 0x2E, 0x26) : Theme.rgb(0x1F, 0x3A, 0x2A)))
                                .clipShape(Circle())
                        } else {
                            Image(systemName: a.symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(a.tint)
                                .frame(width: 30, height: 30).background(Circle().fill(Color.white.opacity(0.12)))
                        }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(a.title).font(Theme.font(13, .semibold)).foregroundStyle(.white).lineLimit(1)
                        Text(a.subtitle).font(Theme.font(11.5)).foregroundStyle(Theme.dim).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
            }
            .transition(.opacity)
        } else {
            CollapsedView()
        }
    }
}

/// Closed: the notch, with album art and moving bars on its two sides while music plays
/// (or the tree's leaf and countdown while one is growing), like the Windows pill.
struct CollapsedView: View {
    @EnvironmentObject var model: IslandModel

    var body: some View {
        HStack(spacing: 0) {
            if (model.focus.running || model.focus.onBreak) {
                Image(systemName: model.focus.onBreak ? "cup.and.saucer.fill" : "leaf.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(model.focus.onBreak ? Theme.timer : Theme.focus)
                    .frame(width: 24)
                Spacer()
                Text(clock(model.focus.onBreak ? model.focus.breakRemaining : model.focus.remaining)).font(Theme.digits(12)).foregroundStyle(.white)
                MayPeek(mood: model.catMood, size: 22).padding(.leading, 6)
            } else if let t = model.music.track {
                Artwork(image: model.music.artwork, size: 22)
                Spacer()
                Bars(playing: t.playing, tint: model.music.palette.isNone ? .white : model.music.palette.accent.color)
                    .frame(width: 18, height: 13)
                MayPeek(mood: model.catMood, size: 22).padding(.leading, 6)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: model.notchSize.height)
    }
}

func clock(_ t: TimeInterval) -> String {
    let s = max(0, Int(t.rounded(.up)))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

struct Artwork: View {
    let image: NSImage?
    let size: CGFloat
    var radius: CGFloat?
    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [Theme.music, Theme.rgb(0x8E, 0x5C, 0xFF)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note").font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius ?? size * 0.2, style: .continuous))
    }
}

/// Little equaliser bars, moving while music plays, in the song's colour.
struct Bars: View {
    let playing: Bool
    var tint: Color = .white
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !playing)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<4) { i in
                    let h = playing ? 0.3 + 0.7 * abs(sin(t * (2.3 + Double(i) * 0.8) + Double(i) * 1.3)) : 0.25
                    Capsule().fill(tint).frame(width: 2.6).scaleEffect(x: 1, y: h, anchor: .center)
                }
            }
        }
    }
}
