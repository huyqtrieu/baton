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
- Chỉ có tác dụng với phiên mở qua `baton run`, hàm `claude` trong zsh, hoặc lệnh trung gian ở [mục Orca](#orca).
- MCP của plugin và `.mcp.json` trong repo vẫn hiện.
- Chưa có Slack, Gmail, API token của Jira và MCP chạy bằng lệnh.
- Đổi profile chỉ áp dụng cho phiên mở sau đó.

## Orca

Dựa trên mã nguồn [stablyai/orca](https://github.com/stablyai/orca) ở commit `65039e67` (27/12/2026).

- **Phiên terminal của Orca** gõ lệnh vào shell đăng nhập của người dùng, và chỉ tự định nghĩa hàm `claude` khi chưa có. Vì vậy hàm của `baton shell-init` được dùng, trừ khi workspace đợi script cài đặt xong.
- **Orca Chat** chạy Claude qua Agent SDK, không qua hàm zsh. Orca hỏi `PATH` của shell đăng nhập (`zsh -ilc`) rồi lấy `claude` đầu tiên tìm thấy, nên đoạn trong `~/.zshrc` đặt lệnh trung gian của Baton lên đầu `PATH`. Không phải sửa gì trong Orca.
- Orca có danh sách MCP riêng, chọn được theo repo, và cho hai kết nối cùng địa chỉ. Nó không ẩn MCP trong `~/.claude.json`.
- Nút "Move to Orca" xóa MCP khỏi cấu hình của Claude Code, nên Warp và iTerm sẽ mất MCP đó.

### Lệnh trung gian

`~/.local/share/baton/bin/claude` là một script nhỏ do `baton shell on` tạo. Phiên thì chuyển cho `baton run`; `claude auth`, `mcp`, `--version` và các lệnh quản lý khác chuyển thẳng cho Claude Code. Thư mục của nó đứng đầu `PATH`. Baton và script này bỏ thư mục đó ra khi tìm Claude Code thật, để không gọi lại chính mình.

- `--settings` của người gọi được gộp với của Baton: danh sách nối lại, còn trùng thì phần của Baton thắng. Bản gộp nằm trong file `0600` và bị xóa khi phiên kết thúc, vì tham số dòng lệnh ai cũng xem được. Có `apiKeyHelper` hoặc biến đăng nhập thì từ chối.
- Người gọi truyền `--strict-mcp-config` thì Baton không thêm MCP của profile.
- Phiên không có terminal không in dòng nào của Baton, và không được tính là đã chứng minh API key dùng được, vì khi đó Claude không hỏi trước khi dùng key.
- Claude không chạy status line khi không có terminal, nên quota của phiên chat chỉ cập nhật theo lịch.

- Agent SDK có cách mới gửi settings qua stdin (`settingsDelivery: 'initialize'`), Claude không cho dùng chung với `--settings`. Orca chưa dùng cách này. Gặp nó thì Baton từ chối mở và nói lý do, vì nếu bỏ `--settings` thì không ẩn được MCP của client khác.

Đã thử ngày 28/12/2026 với Agent SDK 0.3.346, bản Orca dùng, và Claude Code 2.1.358 thật: MCP của profile và của Orca cùng hiện, MCP dùng chung bị ẩn, đóng chat không để lại tiến trình. Chưa thử trong app Orca.

Để account của Orca ở "System default". Account riêng của Orca dùng `CLAUDE_CONFIG_DIR` khác, trộn với lựa chọn của Baton.
