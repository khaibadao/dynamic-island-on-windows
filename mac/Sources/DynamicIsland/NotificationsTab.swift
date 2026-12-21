import SwiftUI
import IslandCore

/// Thông báo (Windows: the Recent notifications tab): what other apps sent, newest first, with a
/// filter per app, "mute this app" and clear all.
struct NotificationsTab: View {
    @EnvironmentObject var model: IslandModel
    @State private var filter: String?
    private let accent = Theme.notifications

    var body: some View {
        let n = model.notifications
        let apps: [String] = n.items.reduce(into: []) { if !$0.contains($1.app) { $0.append($1.app) } }
        let shown = n.items.filter { filter == nil || $0.app == filter }
        VStack(alignment: .leading, spacing: 0) {
            if !n.trusted {
                permission
            } else {
                HStack(spacing: 6) {
                    if !apps.isEmpty {
                        chip("Tất cả", on: filter == nil) { filter = nil }
                        ForEach(apps.prefix(5), id: \.self) { a in chip(a, on: filter == a) { filter = filter == a ? nil : a } }
                    }
                    Spacer(minLength: 0)
                    if !n.items.isEmpty {
                        ActionButton(title: "Xoá tất cả", background: Color.w(0x22), foreground: Color.w(0xEE), padH: 10, padV: 3) {
                            n.clear(); filter = nil
                        }
                    }
                }
                .padding(.bottom, 6)
                if shown.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "bell.slash").font(.system(size: 24)).foregroundStyle(Color.w(0x40))
                        Text("Chưa có thông báo nào").font(.system(size: 13)).foregroundStyle(Color.w(0x99))
                        Text("Thông báo của các app sẽ hiện trên tai thỏ và nằm ở đây").font(.system(size: 11.5)).foregroundStyle(Color.w(0x77))
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 5) {
                            ForEach(shown) { item in NoteRow(item: item, accent: accent) }
                        }
                    }
                    .frame(height: min(CGFloat(shown.count) * 63, 200))
                }
                let muted = Store.shared.s.mutedApps
                if !muted.isEmpty {
                    HStack(spacing: 6) {
                        Text("Đang tắt tiếng:").font(.system(size: 11)).foregroundStyle(Color.w(0x88))
                        ForEach(muted, id: \.self) { a in
                            Text(a + "  ✕").font(.system(size: 11)).foregroundStyle(Color.w(0xCC))
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Capsule().fill(Color.w(0x22)))
                                .tap { n.toggleMute(a) }
                                .help("Bật lại thông báo của \(a) trên tai thỏ")
                        }
                    }
                    .padding(.top, 6)
                }
            }
        }
        .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 6)
    }

    private var permission: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "hand.raised.fill").foregroundStyle(accent)
                Text("Cần quyền Trợ năng để đọc thông báo").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white)
            }
            Text("macOS không cho app đọc thông báo của app khác. Với quyền Trợ năng, Dynamic Island đọc banner góc phải rồi hiện nó trên tai thỏ (và đóng banner để không bị trùng). Nội dung chỉ nằm trong bộ nhớ, không gửi đi.")
                .font(.system(size: 11.5)).foregroundStyle(Color.w(0xAA)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ActionButton(title: "Mở cài đặt Trợ năng", background: accent.opacity(0.25), foreground: accent, padH: 12, padV: 4) {
                    model.expanded = false
                    model.notifications.openSettings()
                }
                Text("Bật Dynamic Island trong danh sách, rồi quay lại đây").font(.system(size: 11)).foregroundStyle(Color.w(0x88))
            }
        }
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Text(title).font(.system(size: 11.5, weight: on ? .semibold : .regular)).lineLimit(1)
            .foregroundStyle(on ? accent : Color.w(0xCC))
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(Capsule().fill(on ? accent.opacity(0.2) : Color.w(0x1C)))
            .tap(action)
    }
}

private struct NoteRow: View {
    @EnvironmentObject var model: IslandModel
    let item: MirroredNote, accent: Color
    @State private var hover = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Group {
                if let icon = model.notifications.icon(for: item.app) {
                    Image(nsImage: icon).resizable().interpolation(.high).frame(width: 30, height: 30)
                } else {
                    Image(systemName: "bell.fill").font(.system(size: 13)).foregroundStyle(accent)
                        .frame(width: 30, height: 30).background(Circle().fill(accent.opacity(0.2)))
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(item.app + " · " + Timetable.ago(item.time, now: model.now)).font(.system(size: 10.5)).foregroundStyle(Color.w(0x88)).lineLimit(1)
                }
                if !item.body.isEmpty {
                    Text(item.body).font(.system(size: 11.5)).foregroundStyle(Color.w(0xBB)).lineLimit(2)
                }
            }
            if hover {
                HStack(spacing: 0) {
                    Image(systemName: "bell.slash").font(.system(size: 10.5)).foregroundStyle(.white).frame(width: 24, height: 24)
                        .tap { model.notifications.toggleMute(item.app) }.help("Tắt tiếng \(item.app): để macOS hiện như cũ")
                    Image(systemName: "xmark").font(.system(size: 10)).foregroundStyle(.white).frame(width: 24, height: 24)
                        .tap { model.notifications.remove(item) }.help("Xoá")
                }
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 10).fill(hover ? Color.w(0x2E) : Color.w(0x1C)))
        .onHover { hover = $0 }
        .tap { model.expanded = false; model.notifications.open(app: item.app) }
        .help("Bấm để mở \(item.app)")
    }
}
