## Dynamic Island cho Mac 0.2.0-beta.7

**Viên tai thỏ bớt vuông**
- Góc dưới bo tròn như tai thỏ thật.
- Hai góc trên cong loe ra chỗ chạm mép màn hình, nên viên trông như tai thỏ dài ra chứ không phải một khối dán lên. Bảng mở ra cũng có góc cong như vậy.

**Vạch tiến độ dễ thấy hơn**
- Vạch chuyển vào nằm ngay dưới chữ số giờ (hoặc dưới sóng nhạc), không còn bị tai thỏ hay góc bo che.
- Xanh khi trồng cây, cam khi nghỉ / hẹn giờ, màu bài hát khi nghe nhạc.

**Cài / cập nhật**: bấm "Kiểm tra cập nhật" ở menu trên thanh menu, hoặc dán vào Terminal:

```
pkill -x DynamicIsland; curl -L -o /tmp/di.zip https://github.com/khaibadao/dynamic-island-on-windows/releases/download/mac-v0.2.0-beta.7/DynamicIsland-mac.zip && rm -rf /Applications/DynamicIsland.app && ditto -x -k /tmp/di.zip /Applications && open /Applications/DynamicIsland.app
```

Đọc nhạc nhờ [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (giấy phép BSD-3).
