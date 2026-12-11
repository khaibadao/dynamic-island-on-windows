## Dynamic Island cho Mac 0.2.0-beta.5

**Viên tai thỏ làm lại cho hợp thanh menu**
- Cao đúng bằng thanh menu, không viền, chỉ rộng vừa đủ cho nội dung.
- Trồng cây: chiếc lá xanh đung đưa bên trái (giờ nghỉ là cốc trà cam), thời gian còn lại bên phải bằng chữ số tròn, đậm (bỏ kiểu LED).
- **Vạch tiến độ** mảnh dọc mép dưới, đầy dần theo thời gian: nửa đầu ở cánh trái (chạy vào phía tai thỏ), nửa sau ở cánh phải. Xanh khi trồng cây, cam khi nghỉ / hẹn giờ, màu bài hát khi nghe nhạc.
- Nghe nhạc: nốt nhạc màu theo bài hát bên trái, sóng nhạc bên phải. Bỏ đĩa than.
- Số pin và pin tai nghe ở đầu bảng luôn nằm trên một dòng, không còn bị bẻ thành "1 / 0".

**Cài / cập nhật**: bấm "Kiểm tra cập nhật" ở menu trên thanh menu, hoặc dán vào Terminal:

```
pkill -x DynamicIsland; curl -L -o /tmp/di.zip https://github.com/khaibadao/dynamic-island-on-windows/releases/download/mac-v0.2.0-beta.5/DynamicIsland-mac.zip && rm -rf /Applications/DynamicIsland.app && ditto -x -k /tmp/di.zip /Applications && open /Applications/DynamicIsland.app
```

Đọc nhạc nhờ [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (giấy phép BSD-3).
