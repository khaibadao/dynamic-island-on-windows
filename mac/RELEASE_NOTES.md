## Dynamic Island cho Mac 0.2.0-beta.3 — chép đủ từ bản Windows

Đưa chuột lên tai thỏ để mở. Bản này chép lại toàn bộ những gì bản Windows có (trừ vài thứ macOS không cho, ghi ở cuối).

**Lịch học**
- Lịch kiểu Calendar theo tuần T2–CN, vạch giờ hiện tại, bấm buổi để đổi loại (Lý thuyết, Lab, Thi…) hoặc sửa
- Nhập lịch: link Google Sheet, file .xlsx / .csv / .ics, dán chữ từ FAP, dán **ảnh chụp** lịch (đọc chữ trên máy), kéo thả file vào bảng
- Nhắc trước 15 phút, 20:00 báo lịch ngày mai, tự đồng bộ sheet mỗi 6 giờ

**Trồng cây**
- Đủ 12 loại cây, trồng càng nhiều giờ càng mở khoá thêm cây
- Tự do hoặc Pomodoro (có Tự chỉnh), thước kéo chọn phút, chuỗi ngày, Deep focus nhắc khi mở YouTube / Facebook…
- Thống kê theo ngày / tuần / tháng / năm, khu vườn của bạn, cửa sổ nhỏ nổi khi đang trồng

**Hạn chót**: gõ tự nhiên ("nộp lab 3 thứ 6 23h"), nhắc trước 1 ngày / 1 giờ, lịch thi, ghi chú nhanh ⌃⌥N, hẹn giờ nhanh ("15p nấu mì")

**Copy**: văn bản và hình ảnh, ghim, tìm kiếm, kéo ra app khác, mã hoá trên máy

**Nhạc**: lời bài hát chạy theo nhạc (LRCLIB, NetEase), tên bài chạy chữ, 7 cột sóng nhạc, đổi loa / tai nghe, Không làm phiền, viên báo âm lượng / tai nghe AirPods (% pin) / sạc pin, nút khoá màn hình thật

**Tai thỏ & Mây**
- Tai thỏ có **mắt**: vui, nháy mắt, ngạc nhiên, mắt tim, buồn ngủ, hờn dỗi, chóng mặt… mỗi 30 giây một kiểu; đưa chuột gần là mắt nhìn theo, lắc chuột qua lại là chóng mặt
- Mắt phản ứng: tim khi cây lớn, buồn khi cây chết, ngạc nhiên khi hết giờ, hờn khi bạn mở app gây xao nhãng
- Mây đi dạo dọc viên tai thỏ, nằm ngửa khi bạn đưa chuột gần, bấm vào đầu là vui; Mây lớn dần theo số cây đã trồng
- Vuốt hai ngón sang ngang trên bảng để đổi tab

**Menu & cài đặt**: Nhạc Bật/Tắt, Mở cùng máy, Giữ im, Không làm phiền, Hiện mèo, Mèo đi dạo, Ẩn khi toàn màn hình, Loang màu (Đầy đủ / Nhẹ / Tắt), **Cài đặt & quyền riêng tư**, **Kiểm tra cập nhật** (từ bản này app tự báo khi có bản mới, có kênh Beta)

**macOS không cho nên chưa có**: tab Thông báo (app không được đọc thông báo của app khác), chỉnh âm lượng từng app, ẩn banner trùng. Sóng nhạc lên xuống theo nhịp đều (muốn nhảy theo âm thật phải xin quyền Ghi màn hình).

**Cài / cập nhật**: mở **Terminal**, dán cả đoạn rồi Enter:

```
pkill -x DynamicIsland; curl -L -o /tmp/di.zip https://github.com/khaibadao/dynamic-island-on-windows/releases/download/mac-v0.2.0-beta.3/DynamicIsland-mac.zip && rm -rf /Applications/DynamicIsland.app && ditto -x -k /tmp/di.zip /Applications && open /Applications/DynamicIsland.app
```

Lần đầu chỉnh âm lượng / micro hoặc dùng Deep focus, macOS hỏi cho phép điều khiển: bấm **OK**.

Đọc nhạc nhờ [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (giấy phép BSD-3).
