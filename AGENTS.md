# AGENTS.md — Quy tắc dự án Party Royale 3D (Godot 4 + Blender MCP)

Mọi phiên phát triển (Phase 1 trở đi) BẮT BUỘC tuân thủ toàn bộ các quy tắc dưới đây:

---

## 1. QUY CHUẨN ĐỒ HỌA CHỈN CHU (ART DIRECTION — STYLIZED TOY PBR)
- **Nguồn tạo asset duy nhất**: Mọi asset 3D phải tạo qua **Blender MCP** (hoặc script Python chạy bằng Blender thật `blender --background --python ...` khi Blender GUI/MCP chưa mở). **TUYỆT ĐỐI KHÔNG** dùng khối hộp/trụ thô sơ (`BoxMesh`, `SphereMesh`...) của Godot để thay thế trong bản giao.
- **Yêu cầu dựng hình trong Blender**:
  - Mọi cạnh sắc phải có **Bevel nhẹ** để bắt ánh sáng tự nhiên (rim light).
  - Bật **Smooth Shading** kết hợp giữ cạnh sắc hợp lý (Weighted Normals / Auto Smooth), kiểm tra kỹ hướng pháp tuyến (**Recalculate Outside Normals** — `normals_make_consistent(inside=False)`), không để lỗi lật mặt hoặc đen bóng.
  - Bắt buộc **Apply All Transforms** (Location, Rotation, Scale = `1, 1, 1`), chuẩn hệ trục Godot 4 (**+Y Up**, **-Z Forward**), **Origin** đặt chính xác tại đáy chân hoặc tâm tiếp đất `(0, 0, 0)`.
  - Vật liệu PBR có tương phản chất liệu rõ ràng (**Roughness / Metallic** chuẩn giữa gỗ, đá, kim loại, nhựa, phát sáng **Emission** cho ô đặc biệt và vật phẩm), tông màu tươi sáng dễ đọc từ góc nhìn trên cao.
  - Nhân vật đổi màu phải gắn slot vật liệu tên `BodyColor` để Godot override màu động theo từng người chơi.
  - Xuất trực tiếp định dạng `.glb` vào `res://assets/models/`.
- **Giao diện (UI)**:
  - Bo góc mềm, có đổ bóng/viền phân tách rõ, phân cấp chữ tiếng Việt sắc nét (dùng font hệ thống / nhúng hỗ trợ đầy đủ dấu tiếng Việt), nút bấm có hiệu ứng hover/pressed/disabled rõ ràng.
  - Tuyệt đối không dùng theme mặc định xám thô của Godot.

---

## 2. QUY CHUẨN TỐI ƯU MÁY YẾU (LOW-END PC BUDGET)
- **Ngân sách đa giác (Triangle Budget)**:
  - Nhân vật chính: `1.500 – 3.500 tris` | Mũ (Hat Perks): `300 – 900 tris`.
  - Ô bàn cờ / Vật phẩm: `300 – 1.200 tris` | Đạo cụ môi trường (cây, đá, cầu): `400 – 2.000 tris`.
- **Batching & Draw Calls**:
  - Bắt buộc dùng `MultiMeshInstance3D` cho mọi vật thể môi trường lặp lại (cỏ, cây, đá, ô sàn minigame) và dùng chung material/texture atlas khi có thể để giữ Draw Calls thấp.
- **Texture & VRAM**:
  - Texture PBR tối đa **1K (`1024x1024`)** cho vật thể thường và **2K (`2048x2048`)** chỉ cho mặt đất/sàn lớn; bật nén VRAM (**VRAM Compressed**) trong Godot import.
- **Ánh sáng & Đổ bóng**:
  - Giới hạn tối đa **1 `DirectionalLight3D` đổ bóng chính**; các đèn phụ không bật bóng đổ động (`shadow_enabled = false`) trừ khi thật sự cần thiết.
  - Mọi scene 3D phải gọi `GraphicsSettings.apply_to_environment(env)` và áp dụng cấu hình chất lượng từ Autoload `GraphicsSettings`.
- **Hiệu năng Runtime**:
  - Tránh tạo object rác (allocate) mỗi khung hình trong `_process` / `_physics_process`.

---

## 3. KIẾN TRÚC MULTIPLAYER (HOST-AUTHORITATIVE)
- **Host quyết định mọi trạng thái**: Mọi thay đổi trạng thái (đăng ký người chơi, đổi màu/tên, sẵn sàng, thêm/xóa Bot, kick, chỉnh cài đặt, bắt đầu trận, kết quả minigame, điểm số/xu/cúp/HP, vật phẩm, cược) đều do Host (`multiplayer.is_server()`) kiểm tra và quyết định.
- **Client chỉ gửi yêu cầu**: Client không tự sửa dữ liệu cốt lõi; Client gọi RPC yêu cầu lên Host, sau đó Host cập nhật và broadcast lại trạng thái chuẩn xuống tất cả các máy.
- **Chống lỗi Godot 4 RPC `sender_id == 0`**:
  Khi viết `@rpc("any_peer", "call_local", "reliable")` chạy trên Host, LUÔN lấy ID người gửi an toàn:
  ```gdscript
  var sender_id := multiplayer.get_remote_sender_id()
  if sender_id == 0:
      sender_id = 1
  ```
- **Hỗ trợ song song 2 chế độ**: Local Hotseat (không mở socket mạng) và Online P2P qua ENet (LAN / Radmin VPN / Tailscale).

---

## 4. LÕI THIẾT KẾ GAME ĐÃ CHỐT (ĐỒNG BỘ MỌI PHIÊN)
- **Cơ chế cốt lõi**:
  - **Chu kỳ Đêm Huyết Nguyệt (Blood Moon)** diễn ra mỗi 4 vòng.
  - **Cược Xanh Chín** trước mỗi Minigame.
  - **Đặc quyền Mũ Nhân Vật (Hat Perks)**: Mũ Hải Tặc, Mũ Pháp Sư, Mũ Công Binh, Mũ Hề.
- **12 Vật phẩm chiến thuật**:
  - Gồm các nhóm: Di chuyển, Tương tác, Bẫy/Sát thương, Kinh tế và Bị động (như *Gương Phản Chiêu*, *Chìa Khóa Đen*).
- **9 Minigame kỹ năng / tâm lý chia 3 đợt phát triển**:
  - **Đợt 1**: *Tháp Bập Bênh Tử Thần*, *Kẻ Giả Mạo Trong Đám Đông*, *Hầm Kho Báu Tham Lam*.
  - **Đợt 2**: *Sàn Băng Cưa Máy Phản Đòn*, *Xưởng Phân Loại Bom*, *Mê Cung Tắt Đèn*.
  - **Đợt 3**: *Quả Cầu Xích*, *Nóc Tàu Siêu Tốc Đứt Khúc*, *Đua Xe Đứt Phanh*.

---

## 5. QUY TRÌNH KẾT THÚC BẮT BUỘC SAU MỌI PHIÊN / MỌI BẢN UPDATE
Không được báo hoàn thành khi chưa chạy trọn vẹn quy trình 4 bước sau:
1. **Import & kiểm tra lỗi**: Chạy Godot headless (`--headless --import --quit`) và xác nhận **0 lỗi parse GDScript**, **0 missing resource**.
2. **Build + Commit + Push + Upload Release**:
   Chạy:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts/build_exe.ps1 -CommitMsg "<mo ta thay doi>" -PushGitHub
   ```
3. **Chuỗi tự động của `scripts/build_exe.ps1`**:
   Build `builds/LATEST_PartyGame.exe` (`embed_pck=true`) → `git commit` (không commit `.exe`) → `git push -u origin main` → Upload đè `builds/LATEST_PartyGame.exe` lên GitHub Release tag `latest`.
4. **Báo cáo đầy đủ**:
   Ghi rõ: thay đổi đã làm, danh sách `.glb` mới/sửa, dung lượng `.exe`, mã commit Git, trạng thái push GitHub và link tải trực tiếp Release mới nhất.
