## Dynamic Island cho Mac 0.2.0-beta.5

**Sửa**
- Bỏ đĩa than. Khi có nhạc, viên tai thỏ hiện một nốt nhạc nhỏ màu theo bài hát bên trái và sóng nhạc bên phải.
- Viền trắng giờ bọc kín cả viên tai thỏ: viên thấp hơn phần khuyết một chút, để đoạn viền đáy không bị phần khuyết che mất.
- Số pin và pin tai nghe ở đầu bảng luôn nằm trên một dòng, không còn bị bẻ thành "1 / 0".

**Cài / cập nhật**: bấm "Kiểm tra cập nhật" ở menu trên thanh menu, hoặc dán vào Terminal:

```
pkill -x DynamicIsland; curl -L -o /tmp/di.zip https://github.com/khaibadao/dynamic-island-on-windows/releases/download/mac-v0.2.0-beta.5/DynamicIsland-mac.zip && rm -rf /Applications/DynamicIsland.app && ditto -x -k /tmp/di.zip /Applications && open /Applications/DynamicIsland.app
```

Đọc nhạc nhờ [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (giấy phép BSD-3).
