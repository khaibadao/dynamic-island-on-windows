import SwiftUI

/// The black shape hanging from the top: square top corners, round bottom ones.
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
        p.addQuadCurve(to: CGPoint(x: r.maxX - rad, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + rad, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - rad), control: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

struct IslandView: View {
    @EnvironmentObject var model: IslandModel

    private var size: CGSize {
        if model.expanded { return model.expandedSize }
        if model.alert != nil { return CGSize(width: model.collapsedWidth, height: model.notchSize.height + 46) }
        return CGSize(width: model.collapsedWidth, height: model.notchSize.height)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                NotchShape(radius: model.expanded ? 26 : (model.alert != nil ? 18 : 10))
                    .fill(Color.black)
                    .shadow(color: .black.opacity(model.expanded ? 0.45 : 0), radius: 14, y: 6)
                content
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .clipShape(NotchShape(radius: model.expanded ? 26 : 10))
            }
            .frame(width: size.width, height: size.height)
            .animation(.spring(response: 0.38, dampingFraction: 0.82), value: model.expanded)
            .animation(.spring(response: 0.38, dampingFraction: 0.82), value: model.alert)
            Spacer(minLength: 0)
        }
        .frame(width: NotchController.windowSize.width, height: NotchController.windowSize.height, alignment: .top)
    }

    @ViewBuilder private var content: some View {
        if model.expanded {
            ExpandedView()
                .padding(.top, model.notchSize.height + 4)
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        } else if let a = model.alert {
            HStack(spacing: 10) {
                Image(systemName: a.symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 1) {
                    Text(a.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                    Text(a.subtitle).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 22)
            .padding(.top, model.notchSize.height + 6)
            .transition(.opacity)
        } else {
            CollapsedView()
        }
    }
}

/// Closed: small things beside the notch (album art and bars, or the tree's countdown).
struct CollapsedView: View {
    @EnvironmentObject var model: IslandModel

    var body: some View {
        HStack {
            if model.focus.running {
                Image(systemName: model.focus.resting ? "cup.and.saucer.fill" : "leaf.fill")
                    .foregroundStyle(model.focus.resting ? Color.orange : Color.green).font(.system(size: 12))
                Spacer()
                Text(clock(model.focus.remaining)).font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(.white)
            } else if let t = model.music.track {
                Artwork(url: t.artworkURL, size: 20)
                Spacer()
                Bars(playing: t.playing).frame(width: 18, height: 12)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: model.notchSize.height)
    }
}

func clock(_ t: TimeInterval) -> String {
    let s = Int(t.rounded(.up))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%02d:%02d", s / 60, s % 60)
}

struct Artwork: View {
    let url: URL?
    let size: CGFloat
    var body: some View {
        Group {
            if let url {
                AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { placeholder }
            } else { placeholder }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22))
    }
    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [.pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "music.note").font(.system(size: size * 0.45, weight: .bold)).foregroundStyle(.white)
        }
    }
}

/// Little equaliser bars, moving while music plays.
struct Bars: View {
    let playing: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: !playing)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<4) { i in
                    let h = playing ? 0.35 + 0.65 * abs(sin(t * (2.2 + Double(i) * 0.7) + Double(i))) : 0.25
                    Capsule().fill(Color.white).frame(width: 2.5).scaleEffect(x: 1, y: h, anchor: .center)
                }
            }
        }
    }
}
