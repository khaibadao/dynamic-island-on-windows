## Dynamic Island cho Mac 0.2.0-beta.7

**Viên tai thỏ bớt vuông**
- Hai đầu viên bo tròn hẳn như viên thuốc, không còn trông như hộp vuông.
- Hai góc trên cong loe ra chỗ chạm mép màn hình, nên viên trông như tai thỏ dài ra chứ không phải một khối dán lên. Bảng mở ra cũng có góc cong như vậy.

**Vạch tiến độ chạy dọc mép dưới**
- Vạch chạy liền một đường dưới đáy viên, đầy dần từ trái sang phải. Viên dài xuống dưới tai thỏ đúng 3 điểm để vạch đi *bên dưới* tai thỏ, không bị che.
- Xanh khi trồng cây, cam khi nghỉ / hẹn giờ, màu bài hát khi nghe nhạc.

**Cài / cập nhật**: bấm "Kiểm tra cập nhật" ở menu trên thanh menu, hoặc dán vào Terminal:

```
pkill -x DynamicIsland; curl -L -o /tmp/di.zip https://github.com/khaibadao/dynamic-island-on-windows/releases/download/mac-v0.2.0-beta.7/DynamicIsland-mac.zip && rm -rf /Applications/DynamicIsland.app && ditto -x -k /tmp/di.zip /Applications && open /Applications/DynamicIsland.app
```

Đọc nhạc nhờ [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (giấy phép BSD-3).
