## Dynamic Island cho Mac 0.2.0-beta.8

**Sửa**
- Nền loang màu không còn bị lệch một mảng khi bảng đổi cỡ (rõ nhất ở Loang màu "Nhẹ").
- Tab Nhạc không còn bự ra khi quay lại từ tab khác.
- Bỏ thông báo khi chuyển bài. Tên tab trình duyệt đổi (tin nhắn Messenger mới…) cũng không còn bật thông báo, và tên bài được bỏ đuôi kiểu "| Messenger", "(3)".

**Thông báo rõ hơn và nhiều hơn**
- To hơn: biểu tượng lớn trên nền màu theo loại, tiêu đề to hơn, chi tiết hai dòng. Hiện 8 giây thay vì 4.
- Việc gấp (vào học, hạn còn dưới 1 giờ, thi hôm nay) ở lại tới khi bạn mở bảng, kêu "ting" một tiếng, và vẫn hiện khi Không làm phiền.
- Buổi học: nhắc trước 30 phút, 10 phút và lúc vào học; 7:00 sáng báo lịch hôm nay; 20:00 báo lịch mai.
- Hạn chót: nhắc trước 3 ngày, 1 ngày, 6 giờ, 1 giờ, 15 phút và lúc đến hạn.
- Trồng cây: nhắc còn 5 phút, và còn 5 phút nghỉ.

**Cài / cập nhật**: bấm "Kiểm tra cập nhật" ở menu trên thanh menu, hoặc dán vào Terminal:

```
pkill -x DynamicIsland; curl -L -o /tmp/di.zip https://github.com/khaibadao/dynamic-island-on-windows/releases/download/mac-v0.2.0-beta.8/DynamicIsland-mac.zip && rm -rf /Applications/DynamicIsland.app && ditto -x -k /tmp/di.zip /Applications && open /Applications/DynamicIsland.app
```

Đọc nhạc nhờ [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (giấy phép BSD-3).
