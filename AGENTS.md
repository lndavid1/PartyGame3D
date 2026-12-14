# AGENTS.md — Quy tắc dự án Party Royale 3D (Godot 4 + Blender MCP)

Mọi phiên phát triển (Phase 1 trở đi) BẮT BUỘC tuân thủ các quy tắc dưới đây:

## 1. Quy chuẩn Asset 3D (Blender MCP)
- **Nguồn tạo asset duy nhất**: Mọi mô hình 3D phải được tạo bằng **Blender** thông qua **Blender MCP** (hoặc fallback bằng script Python chạy qua `blender --background --python ...` khi Blender GUI/MCP chưa mở). **KHÔNG** dùng các khối primitive thô của Godot (`BoxMesh`, `SphereMesh`...) để thay thế asset 3D chính thức.
- **Chuẩn biến đổi & hướng trục**:
  - Đã `Apply All Transforms` (Location, Rotation, Scale) trước khi xuất.
  - Chuẩn trục xuất glTF/GLB của Godot 4: **+Y Up**, **-Z Forward**.
  - Đã kiểm tra và recalculate face normals hướng ra ngoài (`normals_make_consistent(inside=False)`).
- **Đường dẫn xuất**: Xuất trực tiếp định dạng `.glb` vào `res://assets/models/`.
- **Vật liệu động**: Các nhân vật có thể đổi màu phải gắn slot vật liệu tên `BodyColor` để Godot override màu theo từng người chơi.

## 2. Kiến trúc Multiplayer (Host-Authoritative)
- **Host quyết định mọi trạng thái**: Mọi thay đổi trạng thái (đăng ký người chơi, đổi màu/tên, sẵn sàng, thêm/xóa Bot, kick, chỉnh cài đặt, bắt đầu trận, kết quả minigame, điểm số/xu/cúp/HP) đều do Host (`multiplayer.is_server()`) kiểm tra và quyết định.
- **Client chỉ gửi yêu cầu**: Client không tự sửa dữ liệu cốt lõi; Client gọi RPC yêu cầu lên Host, sau đó Host cập nhật và broadcast lại trạng thái chuẩn xuống tất cả các máy.
- **Chống lỗi Godot 4 RPC `sender_id == 0`**:
  Khi viết `@rpc("any_peer", "call_local", "reliable")` chạy trên Host, LUÔN lấy ID người gửi an toàn:
  ```gdscript
  var sender_id := multiplayer.get_remote_sender_id()
  if sender_id == 0:
      sender_id = 1
  ```
- **Hỗ trợ song song 2 chế độ**: Local Hotseat (không mở socket mạng) và Online P2P qua ENet (LAN / Radmin VPN / Tailscale).

## 3. Quy trình kiểm thử & đóng gói bắt buộc cuối mỗi phiên
Không được kết thúc phiên làm việc khi chưa hoàn thành đủ 3 bước sau:
1. **Import & kiểm tra lỗi**: Chạy Godot headless (`--headless --import --quit`) và xác nhận **0 lỗi parse GDScript**, **0 missing resource**.
2. **Đóng gói Single-File EXE**: Chạy `scripts/build_exe.ps1` xuất thành công `builds/LATEST_PartyGame.exe` với `binary_format/embed_pck=true`.
3. **Commit Git & Báo cáo**: Commit toàn bộ source code + asset `.glb` + script với thông điệp rõ ràng (không commit file `.exe` nặng) và báo cáo đầy đủ trạng thái công cụ, danh sách file, dung lượng `.exe`, và mã commit Git.
