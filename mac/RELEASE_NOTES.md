## Dynamic Island cho Mac 0.2.0-beta.2 — nhạc từ mọi app, cả trình duyệt

Đưa chuột lên tai thỏ để mở.

**Mới trong bản này**
- 🎵 Nhận nhạc từ **mọi app**: Edge, Chrome, Safari, YouTube, SoundCloud, Spotify, Apple Music… kèm ảnh bìa, thời gian và nút phát / dừng / chuyển bài
- Bấm vào thanh sóng để tua bài
- Không cần cấp quyền gì thêm

**Từ bản trước (beta.1)**
- Bảng mở ra kiểu bản Windows: hàng trên hai bên tai thỏ (mèo Mây, giờ 24h, % pin · ghim, micro, chụp vùng màn hình, tắt màn hình), cột icon tab màu bên trái
- Nền lấy màu theo bìa bài hát, có nốt nhạc ♪ trôi và ✦ lấp lánh
- Tab Nhạc mới: bìa to, thanh tua dạng sóng, nút phát tròn trắng, chỉnh âm lượng có số
- Khi đóng: bìa nhạc bên trái tai thỏ, sóng nhạc theo màu bài hát bên phải
- Copy và Hạn chót đổi sang kiểu thẻ, ngày giờ tiếng Việt

**Chưa có (đang làm tiếp)**
- Trồng cây đầy đủ (12 loại cây, vườn, thống kê): tab hiện tại còn là bản tạm
- Lịch học từ Google Sheet, Mây đổi tâm trạng, tự cập nhật
- Tab Thông báo: macOS không cho app đọc thông báo của app khác

**Cài / cập nhật**: mở **Terminal**, dán cả đoạn rồi Enter:

```
pkill -x DynamicIsland; curl -L -o /tmp/di.zip https://github.com/khaibadao/dynamic-island-on-windows/releases/download/mac-v0.2.0-beta.2/DynamicIsland-mac.zip && rm -rf /Applications/DynamicIsland.app && ditto -x -k /tmp/di.zip /Applications && open /Applications/DynamicIsland.app
```

Lần đầu chỉnh âm lượng hoặc bật / tắt micro, macOS hỏi cho phép điều khiển: bấm **OK**.

Đọc nhạc nhờ [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (giấy phép BSD-3).
