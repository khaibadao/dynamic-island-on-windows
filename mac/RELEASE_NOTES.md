## Dynamic Island cho Mac 0.2.0-beta.10

**Thông báo của các app lên tai thỏ (giống bản Windows)**
- Thông báo của Messenger, Zalo, Mail… hiện trên tai thỏ kèm icon app, rồi banner góc phải của macOS được đóng ngay để không bị trùng. Bấm vào thông báo để mở app đó.
- Cần quyền **Trợ năng**: System Settings → Privacy & Security → Accessibility → bật **DynamicIsland**. Nội dung chỉ nằm trong bộ nhớ, tắt app là mất, không gửi đi đâu. Tắt được trong Cài đặt & quyền riêng tư.
- **Tab Thông báo mới** (chuông cam): xem lại thông báo gần đây, lọc theo app, Xoá tất cả, rê chuột vào một dòng để tắt tiếng app đó (app bị tắt tiếng thì để macOS hiện như cũ).

**Thông báo gọn và nhanh hơn**
- Một chấm tròn rơi ra từ tai thỏ, rồi dãn đều sang hai bên thành thông báo; tắt thì thu lại thành chấm và chui vào tai thỏ.
- Hiện khoảng 2 giây như bản Windows. Rê chuột lên để giữ lại, rời chuột là tắt.
- Vuốt hai ngón sang phải trên thông báo để gạt đi.
- Bảng tự đóng nhanh hơn khi đưa chuột ra.

**Trồng cây**
- Ô đếm giờ ở góc kéo đi chỗ khác được, vị trí được nhớ.
- Rê chuột vào ô thì ô mờ gần hết để thấy phía sau.

**Copy**
- Ảnh xếp thành lưới 3 cột, cuộn dọc, dễ tìm hơn.
- Kéo thả văn bản và ảnh ra app khác: bảng giữ mở cho đến khi thả.

**Giao diện**
- Nền theo bài hát tối hơn một chút, chữ và icon luôn rõ kể cả với ảnh bìa sáng.
- Hàng trên cùng chia đều hai bên tai thỏ, không còn lọt chữ vào tai thỏ.
- Cột icon tab không còn sát đáy.

**Cài / cập nhật**: bấm "Kiểm tra cập nhật" ở menu trên thanh menu, hoặc dán vào Terminal:

```
pkill -x DynamicIsland; curl -L -o /tmp/di.zip https://github.com/khaibadao/dynamic-island-on-windows/releases/download/mac-v0.2.0-beta.10/DynamicIsland-mac.zip && rm -rf /Applications/DynamicIsland.app && ditto -x -k /tmp/di.zip /Applications && open /Applications/DynamicIsland.app
```

Sau khi cập nhật, nếu thông báo không lên tai thỏ: tắt rồi bật lại DynamicIsland trong mục Accessibility.

Đọc nhạc nhờ [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (giấy phép BSD-3).
