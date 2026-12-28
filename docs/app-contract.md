# Hợp đồng giữa Baton.app và lõi `baton`

App chạy file `baton` bằng danh sách tham số, không qua shell. Mã thoát `0` là xong. Khác `0` thì stderr là một câu tiếng Việt, app hiện nguyên câu đó.

| Lệnh | Việc |
|---|---|
| `baton status --json` | In trạng thái. Mẫu: `app/Tests/BatonKitTests/Fixtures/status.json` |
| `baton use ID` | Chọn account |
| `baton account add TÊN --token --stdin [--created YYYY-MM-DD]` | Thêm token, đọc bí mật từ stdin |
| `baton account add TÊN --api-key --stdin` | Thêm API key |
| `baton account token ID --stdin` | Thay token hoặc key |
| `baton account test ID` | Gửi một câu rất ngắn qua Claude bằng account đó. Có thể mất tới 60 giây |
| `baton account rename ID TÊN`, `baton account remove ID` | Đổi tên, xóa |
| `baton warn-at N` | Ngưỡng cảnh báo, 1 đến 50 |
| `baton refresh [--now]` | Hỏi Claude quota của các account đến hạn; `--now` không đợi đến hạn. Lần nào cũng kiểm tra ai đang đăng nhập Claude, Antigravity và Codex. Có thể mất vài giây mỗi account |
| `baton forget CÔNG_CỤ EMAIL` | Bỏ một gói không còn đăng nhập khỏi `logins` |
| `baton refresh-every N` | Số phút giữa hai lần hỏi, 0 đến 60. App tự gọi `refresh` theo `refresh_min` |
| `baton auto stop` | Ngừng dùng API key lần này, vẫn bật cho lần sau |
| `baton auto accept BẢN` | Cho tự chuyển chạy với một bản Claude Code chưa được thử |
| `baton auto on [--at N]`, `baton auto off` | Tự dùng API key cho phiên mới |

- Tên bắt đầu bằng `-` phải đứng sau `--`, cùng mọi tham số vị trí khác: `baton account add --token --stdin -- -tên`.
- `version` lớn hơn `1`: app báo cần cập nhật app, không đoán.
- `fallback` có `to` và `until` khi phiên mới đang tạm dùng API key thay cho `active`. App phải hiện rõ điều này.
- `logins` là các gói đang (`current`) hoặc từng đăng nhập. `email` rỗng nghĩa là không có gói nào, `problem` nói lý do. Trong `limits`, `minutes` bằng 0 là không rõ độ dài khung, `resets_at` bằng 0 là khung chưa bắt đầu. Dòng `claude` đang đăng nhập chính là account `main`; quota của nó nằm trong `accounts`.
- `paused_claude` là bản Claude Code chưa được thử đang làm tự chuyển tạm dừng. App hiện điều này và cho người dùng chọn dùng tiếp.
- Trường vắng mặt nghĩa là không có: `fallback`, `paused_claude`, `days_left`, `quota`, `five_hour`, `seven_day`.
- Trạng thái đổi khi có file đổi trong `state_dir` hoặc `~/.config/baton`. App theo dõi hai thư mục này rồi gọi lại `status`; không tự đọc file bên trong.
- Bí mật chỉ đi qua stdin, theo một chiều. Lõi chỉ trả về 3 ký tự cuối.
