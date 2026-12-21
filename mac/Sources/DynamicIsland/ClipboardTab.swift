import SwiftUI
import AppKit
import UniformTypeIdentifiers
import IslandCore

/// Copy, as on Windows: "Văn bản | Hình ảnh" with counts; texts with search, "Vừa copy" / "✓ Đã chép"
/// badges, pins, source app and time, pin / delete on hover; pictures as tiles you scroll sideways,
/// with a bigger preview on hover. Click copies it again; drag it out to another app.
struct ClipboardTab: View {
    @EnvironmentObject var model: IslandModel
    @State private var mode = "texts"
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    @State private var justCopied: UUID?
    @State private var toast: (String, Bool)?

    private var clips: ClipboardService { model.clipboard }

    var body: some View {
        let all = clips.items
        VStack(alignment: .leading, spacing: 0) {
            SegTrack {
                modeButton("texts", icon: "doc.text", label: "Văn bản  \(all.filter { !$0.isImage }.count)")
                modeButton("images", icon: "photo", label: "Hình ảnh  \(all.filter(\.isImage).count)")
            }
            .padding(.bottom, 8)
            if mode == "texts" { texts(all) } else { images(all) }
        }
    }

    private func modeButton(_ key: String, icon: String, label: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11.5))
            Text(label).font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 8).fill(mode == key ? Color.w(0x38) : .clear))
        .opacity(mode == key ? 1 : 0.65)
        .tap { if mode != key { searchFocused = false; withAnimation(.easeOut(duration: 0.2)) { mode = key } } }
    }

    private var accent: Color { model.music.palette.isNone ? .white : model.music.palette.accent.color }

    // ── Văn bản ──
    @ViewBuilder private func texts(_ all: [ClipItem]) -> some View {
        let mine = all.filter { !$0.isImage }
        let newest = mine.max { $0.time < $1.time }
        let q = query.trimmingCharacters(in: .whitespaces)
        let shown = mine.filter { q.isEmpty || ($0.text ?? "").localizedCaseInsensitiveContains(q) || ($0.source ?? "").localizedCaseInsensitiveContains(q) }
        let pinned = mine.filter(\.pinned).count
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                InputBox(icon: "magnifyingglass", iconColor: Color.w(0x99),
                         placeholder: mine.isEmpty ? "Tìm trong lịch sử copy…" : "Tìm trong \(mine.count) đoạn chữ" + (pinned > 0 ? " · \(pinned) đã ghim" : "") + "…",
                         text: $query, focus: $searchFocused,
                         onSubmit: { if let first = shown.first { copy(first) } }, onEscape: { query = "" })
                    .frame(height: 30)
                if let toast { Text(toast.0).font(.system(size: 12, weight: .semibold)).foregroundStyle(toast.1 ? Theme.focus : Color(hex: "#FF453A")).transition(.opacity) }
                if mine.contains(where: { !$0.pinned }) {
                    ActionButton(title: "Xoá mục chưa ghim", background: Color.w(0x22), foreground: Color.w(0xEE), padH: 10, padV: 3) { clips.clearUnpinned(images: false) }
                }
            }
            .padding(.bottom, 8)
            if shown.isEmpty {
                Text(mine.isEmpty ? "Chưa có gì. Copy (⌘C) một đoạn chữ, nó sẽ hiện ở đây." : "Không tìm thấy “\(q)”")
                    .font(.system(size: 12.5)).foregroundStyle(Color.w(0x99)).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).padding(.vertical, 18)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            ForEach(Array(shown.enumerated()), id: \.element.id) { i, item in
                                if i > 0 && shown[i - 1].pinned && !item.pinned {
                                    Rectangle().fill(Color.w(0x30)).frame(height: 1).padding(.horizontal, 6).padding(.top, 2).padding(.bottom, 6)
                                }
                                TextRow(item: item, newest: item.id == newest?.id, copied: item.id == justCopied, accent: accent,
                                        meta: meta(item), copy: { copy(item); proxy.scrollTo(shown.first?.id, anchor: .top) },
                                        pin: { clips.togglePin(item) }, delete: { clips.delete(item) })
                                    .id(item.id)
                            }
                        }
                    }
                    .frame(maxHeight: 190)
                }
            }
        }
    }

    /// "Edge · 2 phút trước · 120 ký tự"
    private func meta(_ item: ClipItem) -> String {
        var parts: [String] = []
        if let s = item.source, !s.isEmpty { parts.append(s) }
        parts.append(Timetable.ago(item.time, now: model.now))
        if !item.isImage { parts.append("\((item.text ?? "").count) ký tự") }
        return parts.joined(separator: " · ")
    }

    private func copy(_ item: ClipItem) {
        let ok = clips.copyBack(item)
        justCopied = ok ? item.id : nil
        withAnimation(.easeOut(duration: 0.12)) { toast = (ok ? "✓ Đã chép · ⌘V để dán" : "Không chép được, thử lại nhé", ok) }
        let id = item.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if justCopied == id || justCopied == nil { justCopied = nil; withAnimation(.easeOut(duration: 0.3)) { toast = nil } }
        }
    }

    // ── Hình ảnh ──
    @ViewBuilder private func images(_ all: [ClipItem]) -> some View {
        let imgs = all.filter(\.isImage)
        let newest = imgs.max { $0.time < $1.time }
        let pinned = imgs.filter(\.pinned).count
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 2) {
                Text(imgs.isEmpty ? "" : "\(imgs.count) ảnh" + (pinned > 0 ? " · \(pinned) đã ghim" : "") + (imgs.count > 6 ? " · cuộn để xem hết" : ""))
                    .font(.system(size: 12)).foregroundStyle(Color.w(0x99)).lineLimit(1)
                Spacer()
                if let toast { Text(toast.0).font(.system(size: 12, weight: .semibold)).foregroundStyle(toast.1 ? Theme.focus : Color(hex: "#FF453A")).padding(.trailing, 10) }
                if imgs.contains(where: { !$0.pinned }) {
                    ActionButton(title: "Xoá ảnh chưa ghim", background: Color.w(0x22), foreground: Color.w(0xEE), padH: 10, padV: 3) { clips.clearUnpinned(images: true) }
                }
            }
            .padding(.leading, 2).padding(.bottom, 8)
            if imgs.isEmpty {
                Text("Chưa có ảnh nào. Chụp màn hình (⌘⌃⇧4) hoặc copy một ảnh, nó sẽ hiện ở đây.")
                    .font(.system(size: 12.5)).foregroundStyle(Color.w(0x99)).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).padding(.vertical, 24)
            } else {
                // rows and columns: three across, scrolling down
                let rows: Int = (imgs.count + 2) / 3
                ScrollView(.vertical, showsIndicators: rows > 2) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(imgs) { item in
                            ImageTile(item: item, image: clips.image(item), newest: item.id == newest?.id, copied: item.id == justCopied,
                                      accent: accent, label: (item.source.map { "\($0) · " } ?? "") + Timetable.ago(item.time, now: model.now),
                                      copy: { copy(item) }, pin: { clips.togglePin(item) }, delete: { clips.delete(item) },
                                      dragFile: { clips.dragFile(item) })
                        }
                    }
                    .padding(.horizontal, 1).padding(.vertical, 1)
                }
                .frame(height: CGFloat(min(rows, 2)) * ImageTile.height + CGFloat(min(rows, 2) - 1) * 8 + 4)
            }
        }
    }
}

/// A small coloured label: "Vừa copy" for the newest, "✓ Đã chép" right after copying.
private struct Badge: View {
    let copied: Bool, accent: Color, dark: Bool
    var body: some View {
        let c = copied ? Theme.focus : accent
        Text(copied ? "✓ Đã chép" : "Vừa copy").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(c)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 6).fill(dark ? Color.black.opacity(0xDD / 255.0) : c.opacity(0x33 / 255.0)))
    }
}

/// Pin / unpin and delete, shown on hover.
private struct ClipButtons: View {
    let pinned: Bool, pin: () -> Void, delete: () -> Void
    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: pinned ? "pin.slash" : "pin").font(.system(size: 10.5)).foregroundStyle(.white).frame(width: 24, height: 24)
                .tap(pin).help(pinned ? "Bỏ ghim" : "Ghim (giữ lại, không bị xoá)")
            Image(systemName: "trash").font(.system(size: 10)).foregroundStyle(.white).frame(width: 24, height: 24).tap(delete).help("Xoá")
        }
    }
}

private struct TextRow: View {
    @EnvironmentObject var model: IslandModel
    let item: ClipItem, newest: Bool, copied: Bool, accent: Color, meta: String
    let copy: () -> Void, pin: () -> Void, delete: () -> Void
    @State private var hover = false

    var body: some View {
        let full = (item.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(full.prefix(400))).font(.system(size: 12.5)).foregroundStyle(.white).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) {
                    if copied || newest { Badge(copied: copied, accent: accent, dark: false) }
                    if item.pinned { Image(systemName: "pin.fill").font(.system(size: 10)).foregroundStyle(Theme.timer) }
                    Text(meta).font(.system(size: 11)).foregroundStyle(Color.w(0x99)).lineLimit(1)
                }
            }
            ClipButtons(pinned: item.pinned, pin: pin, delete: delete).opacity(hover ? 1 : 0)
        }
        .padding(.leading, 10).padding(.trailing, 6).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 10).fill(hover ? Color.w(0x2E) : Color.w(0x1C)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(newest ? accent.opacity(0x99 / 255.0) : .clear, lineWidth: 1))
        .padding(.bottom, 5)
        .onHover { hover = $0 }
        .tap(copy)
        .help(full.count > 800 ? String(full.prefix(800)) + "…" : full)
        .onDrag { model.draggingOut = true; return NSItemProvider(object: full as NSString) }
    }
}

private struct ImageTile: View {
    static let height: CGFloat = 112
    @EnvironmentObject var model: IslandModel
    let item: ClipItem, image: NSImage?, newest: Bool, copied: Bool, accent: Color, label: String
    let copy: () -> Void, pin: () -> Void, delete: () -> Void, dragFile: () -> URL?
    @State private var hover = false
    @State private var showBig = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Theme.rgb(0x1C, 0x1C, 0x1E))
            if let image { Color.clear.overlay(Image(nsImage: image).resizable().scaledToFill()).clipped() }
            VStack { Spacer()
                Text(label).font(.system(size: 11)).foregroundStyle(Color.w(0xDD)).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 7).padding(.top, 12).padding(.bottom, 4)
                    .background(LinearGradient(colors: [.clear, Color.black.opacity(0xCC / 255.0)], startPoint: .top, endPoint: .bottom))
            }
            HStack(spacing: 4) {
                if copied || newest { Badge(copied: copied, accent: accent, dark: true) }
                if item.pinned {
                    Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(Theme.timer)
                        .frame(width: 18, height: 18).background(Circle().fill(Color.black.opacity(0xDD / 255.0)))
                }
            }
            .padding(5)
            ClipButtons(pinned: item.pinned, pin: pin, delete: delete)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0xDD / 255.0)))
                .padding(.top, 4).padding(.trailing, 4)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .opacity(hover ? 1 : 0)
        }
        .frame(maxWidth: .infinity).frame(height: Self.height)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(newest || hover ? accent : Color.w(0x26), lineWidth: 1.5))
        .onHover { h in hover = h; if h { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { if hover { showBig = true } } } else { showBig = false } }
        .tap(copy)
        .popover(isPresented: $showBig, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                if let image {
                    Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 440, maxHeight: 300)
                    Text("\(Int(image.size.width))×\(Int(image.size.height)) · \(label) · bấm để chép").font(.system(size: 11)).foregroundStyle(.secondary)
                } else { Text("Không mở được ảnh") }
            }
            .padding(4)
        }
        .onDrag {
            model.draggingOut = true   // the panel waits for the drop
            if let url = dragFile() { return NSItemProvider(contentsOf: url) ?? NSItemProvider() }
            if let image { return NSItemProvider(object: image) }
            return NSItemProvider()
        }
    }
}
