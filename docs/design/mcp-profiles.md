# Profile MCP theo project

Trạng thái (2026-12-28): bản đầu cho phiên mở trong terminal (Warp, iTerm, Terminal). Thay cho cách "cài vào từng repo" ở [thiết kế account, mục 4.6](accounts.md).

## Mục đích
Mỗi client có Jira, GitHub, Notion riêng. Mở Claude trong thư mục của client nào thì chỉ thấy MCP của client đó, không phải cài gì vào repo.

## Khái niệm
- **Profile**: bộ kết nối của một client. Mỗi kết nối có tên riêng trên cả máy, ví dụ `jira-client-a`.
- **Project**: một thư mục và profile của nó. Áp dụng cho mọi thư mục con; thư mục khớp dài nhất thắng. Worktree nằm chỗ khác vẫn theo repo gốc.
- **Dùng chung**: MCP cài sẵn cho mọi project trong Claude Code. Trong project có profile, chúng bị ẩn trừ khi được chọn là dùng chung.

## Cách làm
1. `baton run` tìm profile theo thư mục hiện tại, rồi thêm `--mcp-config` với kết nối của profile. Chỉ có tên và địa chỉ, không có bí mật.
2. `--settings` của phiên có thêm `deniedMcpServers` cho các MCP không dùng chung và `disableClaudeAiConnectors`. Không sửa file cấu hình nào của Claude Code. Không đọc được danh sách MCP thì không mở phiên, để không lộ MCP của client khác.
3. Đăng nhập bằng `claude mcp login` trong một thư mục riêng của Baton. Claude Code giữ đăng nhập trong Keychain theo tên và địa chỉ, nên dùng lại được ở mọi project và mọi account.
4. GitHub không cần đăng nhập thêm: Claude gọi `baton mcp header TÊN` lúc kết nối, lệnh này lấy token bằng `gh auth token`. Baton không lưu token.

Project không có profile thì chạy như trước, không bị ẩn gì.

## Các cách đã cân nhắc
| Cách | Vì sao không chọn |
|---|---|
| Cài MCP vào từng repo (`local`) | Phải quét repo mới, đổi profile phải gỡ và cài lại từng repo |
| `--strict-mcp-config` | Tắt luôn `.mcp.json` của repo và MCP của plugin; muốn giữ MCP dùng chung thì phải chép cấu hình, có thể kèm bí mật |
| Mỗi client một `CLAUDE_CONFIG_DIR` | Tách luôn cài đặt, lịch sử và đăng nhập |

## Giới hạn
- Chỉ có tác dụng với phiên mở qua `baton run` hoặc hàm `claude` của `baton shell-init`.
- MCP của plugin và `.mcp.json` trong repo vẫn hiện.
- Chưa có Slack, Gmail, API token của Jira và MCP chạy bằng lệnh.
- Đổi profile chỉ áp dụng cho phiên mở sau đó.

## Orca

Đọc mã nguồn [stablyai/orca](https://github.com/stablyai/orca) ở commit `65039e67` (27/12/2026), chưa chạy thử.

- **Phiên terminal của Orca** gõ lệnh vào shell đăng nhập của người dùng, và chỉ tự định nghĩa hàm `claude` khi chưa có. Vì vậy hàm của `baton shell-init` được dùng, trừ khi workspace đợi script cài đặt xong.
- **Orca Chat** chạy Claude qua Agent SDK, không qua hàm zsh, nên không theo profile của Baton. Đặt lệnh của Orca thành `baton run` hiện sẽ lỗi, vì Orca Chat truyền `--settings` mà `baton run` từ chối cờ này.
- Orca có danh sách MCP riêng, chọn được theo repo, và cho hai kết nối cùng địa chỉ. Nó không ẩn MCP trong `~/.claude.json`.
- Nút "Move to Orca" xóa MCP khỏi cấu hình của Claude Code, nên Warp và iTerm sẽ mất MCP đó.

Muốn hỗ trợ Orca Chat thì `baton run` phải gộp được `--settings` của người gọi với của mình, và có một lệnh trung gian tên `claude`. Khi đó để account của Orca ở "System default".
