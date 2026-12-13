## Dynamic Island cho Mac 0.2.0-beta.9

**Mở bảng giống bản Windows**
- Chỉ mở khi đưa chuột chạm sát mép trên cùng, ngay chỗ tai thỏ.
- Chuột ở trên viên tai thỏ mà chưa chạm mép: viên mờ đi gần trong suốt, thấy và bấm được thanh menu / tab phía sau.

**Sóng nhạc theo tiếng thật** (macOS 14.2 trở lên)
- 7 cột nhảy theo đúng âm thanh đang phát: trái là âm trầm, phải là âm cao. Bài lặng thì sóng lặng.
- Lần đầu macOS hỏi quyền "ghi âm thanh hệ thống": bấm Cho phép. App chỉ đo độ to nhỏ trên máy, không ghi lại và không gửi đi đâu. Không cho phép thì sóng giữ kiểu hoạt ảnh như trước.

**Hiệu ứng rê chuột vào icon tab**
- Ô nền màu theo từng tab (hồng cho Nhạc, xanh lá cho Trồng cây…) hiện ra sau icon, có viền và ánh sáng nhẹ cùng màu; icon sáng và to lên một chút, con trỏ thành bàn tay, hiện tên tab.

**Cài / cập nhật**: bấm "Kiểm tra cập nhật" ở menu trên thanh menu, hoặc dán vào Terminal:

```
pkill -x DynamicIsland; curl -L -o /tmp/di.zip https://github.com/khaibadao/dynamic-island-on-windows/releases/download/mac-v0.2.0-beta.9/DynamicIsland-mac.zip && rm -rf /Applications/DynamicIsland.app && ditto -x -k /tmp/di.zip /Applications && open /Applications/DynamicIsland.app
```

Đọc nhạc nhờ [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (giấy phép BSD-3).
