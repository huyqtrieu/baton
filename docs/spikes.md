# Kết quả bản thử

Môi trường: macOS 27.2.1 arm64, Blood 0.0.25, Claude Code 2.1.358. Mã thử nằm ngoài repo và đã bỏ. "Kế hoạch" là thiết kế trong docs/design/accounts.md.

| Mã | Câu hỏi | Kết quả | Quyết định |
|---|---|---|---|
| 0 | Blood 0.0.25 có đúng bản chính thức không? | `.archive-sha256` khớp `SHA256SUMS.txt` | Dùng bản có sẵn trong `~/.blood` |
| S1 | Token dài hạn có trả `rate_limits` không? | **Có**, đủ `five_hour` và `seven_day`, số riêng cho từng account. Trước câu trả lời đầu tiên của mỗi lần mở thì chưa có | Dùng token, không cần đăng nhập đầy đủ từng account |
| S1 | Token sai | Hook `StopFailure`, `last_assistant_message` chứa `401 Invalid bearer token` | Dùng để báo token hỏng; kiểm tra tiền tố `sk-ant-oat01-` khi thêm |
| S2 | `--settings` gắn được status line và hook cho một phiên không? | Được. Status line thay cái của người dùng; `BATON_SESSION` tới được hook và status line | Theo kế hoạch |
| S2 | Tín hiệu bận và rảnh | `UserPromptSubmit` là bận. `Stop` khi xong lượt. Bấm Esc: chỉ có `Interrupt`, không có `Stop` | Theo kế hoạch |
| S2 | `/clear` | `SessionEnd` (`reason: clear`) rồi `SessionStart` (`source: clear`), `session_id` mới | `on_start` cập nhật `claude_id` |
| S2 | Phiên bản Claude | Trường `version` trong JSON status line | Dùng cho `claude_version` |
| S2 | Chưa thử | `StopFailure`, `/compact`, từ chối quyền, hook `Stop` chặn dừng, tác vụ nền (`Stop` có trường `background_tasks`) | Chưa kiểm tra với Claude thật |
| S3 | Resume sang account khác | **Im lặng, không hỏi gì**, Claude nhớ nội dung cũ. Token sang chính sau khi thoát thường và sau SIGTERM; chính sang token sau khi thoát thường | Chuyển phiên đang chạy khả thi |
| S3 | Resume sau lượt đầu bị lỗi 401, và sau SIGTERM giữa lượt đầu | Đạt cả hai; câu hỏi cũ còn, phần trả lời dở bị mất | Báo người dùng gửi lại câu cuối |
| S3 | Chưa thử | API key (chưa có key thử), token sang token | Thử khi có key |
| S4 | Blood chạy, dừng, mở lại Claude trong cùng terminal | Đạt: SIGTERM, mở lại bằng `--resume`, Claude vẫn nhớ nội dung cũ | Dùng `spawn_io`, không cần script sh |
| S4 | Tín hiệu | Ctrl-C không làm chết tiến trình cha. SIGTERM cho cha: Claude dừng, mã thoát 143. Ctrl-Z rồi `fg`: cả hai dừng và chạy tiếp | Theo kế hoạch |
| S4 | Chưa thử | Đóng cửa sổ (SIGHUP), SIGKILL Claude, đổi cỡ cửa sổ | SIGHUP và SIGKILL có test đầu cuối với `claude` giả; đổi cỡ cửa sổ chưa thử |
| S6 | Lệnh do Claude chạy có đọc được Keychain không? | **Có, không hỏi gì.** `security -i` qua stdin ghi được; mục không tồn tại trả mã 44 | Người dùng chấp nhận (2026-12-28) |
| S6 | Lệnh do Claude chạy có thấy `CLAUDE_CODE_OAUTH_TOKEN` trong môi trường không? | Không, Claude Code đã ẩn biến này | Theo kế hoạch |
| S7 | Có hỏi được quota mà không mở phiên không? | **Có.** `claude -p "/usage"` với account chính: 0 token, 0 USD; giờ reset in theo biến `TZ`. Mọi câu trả lời của `claude -p --output-format stream-json --verbose` có `rate_limit_event` với `unifiedWindows`; một câu ngắn bằng haiku khoảng 0,00006 USD | `baton refresh` |
| S7 | Chưa thử | Token dài hạn thật: Claude Code ghi rằng token này chỉ có quyền `user:inference`, nên `/usage` có lẽ không chạy. Hỏi bằng câu ngắn mới thử với account chính và `claude` giả | Thử khi có token |

## Ghi chú cho người viết Blood

- `IoChild` là kiểu linear: phải tiêu thụ trên mọi nhánh. Mẫu chạy được: hàm con nhận `mut child` và trả kết quả, hàm ngoài gọi `child.close_exit()` rồi mới xử lý.
- `try f()` chỉ bọc được **một** loại lỗi thành `Result`; nhiều loại thì `let x: Option<T> = try f()`.
- `while true` không được coi là không bao giờ kết thúc: dùng biến kết quả.
- `std.json.encode` cần `Vec`, không nhận mảng cố định; literal `[...]` phải ghi kiểu `Vec<T>`.
- Thư mục chưa tin cậy: Claude hỏi trước, mặc định là "No, exit".
