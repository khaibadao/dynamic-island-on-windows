import AppKit
import SwiftUI

/// "Cài đặt & quyền riêng tư": what the app looks at, what it sends where, and switches for
/// each (Windows: SettingsWindow). Saved at once.
final class SettingsWindow {
    static let shared = SettingsWindow()
    private var window: NSWindow?

    func show() {
        if let w = window { w.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); return }
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 640), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "Dynamic Island · Cài đặt & quyền riêng tư"
        w.contentView = NSHostingView(rootView: SettingsView(store: Store.shared))
        w.isReleasedWhenClosed = false
        w.center()
        window = w
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
            self?.window = nil
        }
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct SettingsView: View {
    @ObservedObject var store: Store
    private let ink = Color(hex: "#F2F2F2")

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Cài đặt & quyền riêng tư").font(.system(size: 18, weight: .semibold)).foregroundStyle(ink)
                note("Mọi thứ dưới đây chỉ xử lý trên máy bạn, trừ những gì ghi rõ là gửi ra mạng. Lịch sử copy được mã hoá, khoá nằm trong Keychain của bạn.")
                    .padding(.top, 6)

                header("Trên máy bạn")
                toggle("Thông báo các app lên tai thỏ",
                       "Như bản Windows: thông báo của Messenger, Zalo, Mail… hiện trên tai thỏ thay cho banner góc phải của macOS (banner được đóng ngay để không bị trùng). Cần quyền Trợ năng (Accessibility). Nội dung chỉ giữ trong bộ nhớ, tắt app là mất, không gửi đi. App bị tắt tiếng trong tab Thông báo thì để macOS hiện như cũ.",
                       \.mirrorBanners)
                toggle("Đọc tên cửa sổ đang mở",
                       "Để Deep focus nhận ra YouTube, Facebook… khi đang trồng cây (tên app đang mở và tên tab trình duyệt). Chỉ xem, không lưu, không gửi đi. Lần đầu macOS sẽ hỏi quyền điều khiển trình duyệt.",
                       \.readWindowTitles)
                toggle("Dừng nốt nhạc trôi khi macOS giảm chuyển động",
                       "Mặc định nốt vẫn trôi dù bật \"Reduce motion\" trong Accessibility. Bật mục này nếu bạn muốn hạn chế chuyển động trên màn hình.",
                       \.respectReduceMotion)
                toggle("Nhẹ hiệu ứng khi đang gọi video",
                       "Khi camera đang bật (Meet, Zoom, Teams, FaceTime…), nốt nhạc dừng trôi, Mây đứng yên để cuộc gọi mượt hơn. App chỉ xem macOS ghi là camera có đang được dùng không (như đèn xanh cạnh camera), không mở camera.",
                       \.lightDuringCalls)
                toggle("Ẩn khỏi chia sẻ / quay màn hình",
                       "Khi bạn chia sẻ màn hình (Meet, Zoom…) hoặc quay màn hình, tai thỏ không hiện trong hình người khác thấy. Bạn vẫn thấy bình thường. Lưu ý: ảnh chụp màn hình cũng sẽ không có tai thỏ.",
                       \.hideFromScreenShare)
                toggle("Nhắc hạn chót cả khi Không làm phiền",
                       "Nhắc trước 1 ngày, 1 giờ và lúc đến hạn vẫn hiện dù đang bật Không làm phiền.",
                       \.deadlinesBypassDnd)

                header("Gửi ra mạng")
                toggle("Tìm lời bài hát trên NetEase",
                       "Ngoài LRCLIB, tìm thêm trên NetEase (Trung Quốc) để có nhiều bài hơn. Chỉ gửi tên bài và ca sĩ.",
                       \.netEaseLyrics)
                toggle("Nhận bản thử nghiệm (Beta)",
                       "Nhận cả các bản đang thử trước khi thành bản chính thức. Có thể còn lỗi. Tắt đi thì ở lại bản beta đang có cho tới khi bản chính thức mới hơn ra.",
                       \.betaChannel)
                note("Luôn dùng: LRCLIB (tên bài, ca sĩ, để tìm lời) và GitHub (kiểm tra bản mới khi mở app và mỗi 6 giờ). Không có quảng cáo, không thống kê, không gửi nội dung copy.")
                    .padding(.top, 10)
            }
            .padding(EdgeInsets(top: 18, leading: 22, bottom: 22, trailing: 22))
        }
        .frame(width: 520, height: 640)
        .background(Color(hex: "#161619"))
        .preferredColorScheme(.dark)
    }

    private func header(_ text: String) -> some View {
        Text(text.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(0.6)
            .foregroundStyle(Color.white.opacity(0.55)).padding(.top, 18).padding(.bottom, 4)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(Color.white.opacity(0xA8 / 255.0)).fixedSize(horizontal: false, vertical: true)
    }

    private func toggle(_ title: String, _ detail: String, _ key: WritableKeyPath<AppSettings, Bool>) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(ink)
                note(detail)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: Binding(get: { store.s[keyPath: key] }, set: { v in store.change { $0[keyPath: key] = v } }))
                .toggleStyle(.switch).labelsHidden().controlSize(.small)
        }
        .padding(.vertical, 9)
        .overlay(Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1), alignment: .bottom)
    }
}
