## Dynamic Island cho Mac — bản thử nghiệm

Tai thỏ thật của MacBook giờ biết làm việc: đưa chuột lên tai thỏ để mở.

- **Nhạc**: bài đang phát trong Spotify / Apple Music, ảnh bìa, thanh thời gian, nút phát / dừng / chuyển bài; đổi bài thì tai thỏ báo
- **Trồng cây**: hẹn giờ tập trung tự do (5–180 phút) hoặc Pomodoro (25·5, 45·10, 50·10, 90·20, 4 phiên); đếm ngược hiện ngay cạnh tai thỏ
- **Copy**: 40 thứ copy gần nhất (chữ và ảnh), bấm để copy lại, kéo ra chỗ khác được; bỏ qua mật khẩu từ trình quản lý mật khẩu
- **Hạn chót**: gõ "Nộp báo cáo 15/12 17h" hay "Thi PE mai 7h30", được nhắc trước 1 ngày, 1 giờ và lúc đến hạn
- 📌 Giữ im Dynamic, mở cùng máy (tắt được ở biểu tượng trên thanh menu)

Cài: mở **Terminal**, dán cả đoạn rồi Enter:

```
curl -L -o /tmp/di.zip https://github.com/khaibadao/dynamic-island-on-windows/releases/download/mac-v0.1.0/DynamicIsland-mac.zip && ditto -x -k /tmp/di.zip /Applications && open /Applications/DynamicIsland.app
```

Lần đầu bấm phát nhạc, macOS hỏi cho phép điều khiển Spotify / Music: bấm **OK**.

Chưa có trên Mac (macOS không cho app đọc thông báo của app khác): tab Thông báo, Lịch học từ Google Sheet, mèo Mây.
