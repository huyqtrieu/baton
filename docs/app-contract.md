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
| `baton mcp profile-add TÊN`, `profile-rename ID TÊN`, `profile-remove ID` | Tạo, đổi tên, xóa profile. Xóa thì đăng xuất mọi kết nối, có thể mất vài giây mỗi cái |
| `baton mcp add ID DỊCH_VỤ [--name=…] [--url=…] [--account=…]` | Thêm kết nối: `jira`, `github`, `notion`, `custom` |
| `baton mcp login TÊN` | Mở trình duyệt và đợi tới 5 phút. Gửi `SIGTERM` để hủy |
| `baton mcp check TÊN`, `baton mcp remove TÊN` | Kiểm tra; đăng xuất và xóa |
| `baton mcp share TÊN [--off]`, `baton mcp connectors [--off]` | MCP có sẵn và connector claude.ai có hiện trong project có profile không |
| `baton mcp gh-accounts` | In mảng JSON `"host/tên"` các account của `gh` dùng được với MCP. Báo lỗi khi chưa có `gh` hoặc `gh` quá cũ |
| `baton shell on`, `baton shell off` | Cài lệnh `baton` và thêm hoặc gỡ đoạn trong `~/.zshrc` |
| `baton shell sync` | App gọi khi mở: cập nhật lệnh `baton` nếu đã từng cài, không bao giờ thay bản mới hơn |
| `baton project set THƯ_MỤC ID`, `baton project clear THƯ_MỤC` | Gắn, bỏ profile |

- `mcp.profiles[].servers[].state` là `ok`, `sign_in`, `failed`, hoặc rỗng khi chưa kiểm tra. Đây là kết quả lần cuối, lúc `checked_ms`, không phải trạng thái tức thời. Với GitHub, `ok` chỉ nghĩa là `gh` đã đăng nhập.
- `shell` là `on`, `off`, hoặc `manual` khi người dùng tự thêm dòng `baton shell-init`. `shell_chosen` là `false` khi chưa ai từng bật hay tắt; chỉ lúc đó app mới tự bật.
- `mcp.everywhere` là các MCP Claude Code hiện ở mọi project; `shared` cho biết project có profile có thấy không.
- Tên bắt đầu bằng `-` phải đứng sau `--`, cùng mọi tham số vị trí khác: `baton account add --token --stdin -- -tên`.
- `version` lớn hơn `1`: app báo cần cập nhật app, không đoán.
- `fallback` có `to` và `until` khi phiên mới đang tạm dùng API key thay cho `active`. App phải hiện rõ điều này.
- `logins` là các gói đang (`current`) hoặc từng đăng nhập. `email` rỗng nghĩa là không có gói nào, `problem` nói lý do; app ẩn các dòng này, trừ Claude. Trong `limits`, `minutes` bằng 0 là không rõ độ dài khung, `resets_at` bằng 0 là khung chưa bắt đầu. Dòng `claude` đang đăng nhập chính là account `main`; quota của nó nằm trong `accounts`.
- `paused_claude` là bản Claude Code chưa được thử đang làm tự chuyển tạm dừng. App hiện điều này và cho người dùng chọn dùng tiếp.
- Trường vắng mặt nghĩa là không có: `fallback`, `paused_claude`, `days_left`, `quota`, `five_hour`, `seven_day`.
- Trạng thái đổi khi có file đổi trong `state_dir` hoặc `~/.config/baton`. App theo dõi hai thư mục này rồi gọi lại `status`; không tự đọc file bên trong.
- Bí mật chỉ đi qua stdin, theo một chiều. Lõi chỉ trả về 3 ký tự cuối.
