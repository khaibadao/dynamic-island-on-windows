## Dynamic Island cho Mac 0.2.0-beta.4

**Sửa**
- Ở tab Nhạc giờ bấm được tất cả icon tab. Nguyên nhân: tên bài chạy chữ trượt sang trái che lên cột icon và "ăn" mất cú bấm.
- Bỏ đôi mắt trên tai thỏ.
- Bỏ mèo trên viên tai thỏ lúc thu gọn. Mây chỉ còn trong bảng khi mở ra.

**Mới**
- **Đĩa than**: bìa bài hát thành một đĩa than nhỏ đứng riêng bên trái tai thỏ, quay khi đang phát, dừng khi tạm dừng. Mở bảng ra thì đĩa ẩn đi.
- **Viền trắng mỏng** quanh viên tai thỏ khi nó đang hiện gì đó (nhạc, trồng cây, hẹn giờ).
- **Màu nền theo bài hát đậm và rực hơn**: bìa xám, nhạt màu không còn làm nền bị bạc.

**Cài / cập nhật**: nếu đang dùng 0.2.0-beta.3, app tự hiện "Có bản mới" (trong vài giờ). Muốn cài ngay thì mở Terminal, dán:

```
pkill -x DynamicIsland; curl -L -o /tmp/di.zip https://github.com/khaibadao/dynamic-island-on-windows/releases/download/mac-v0.2.0-beta.4/DynamicIsland-mac.zip && rm -rf /Applications/DynamicIsland.app && ditto -x -k /tmp/di.zip /Applications && open /Applications/DynamicIsland.app
```

Đọc nhạc nhờ [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (giấy phép BSD-3).
