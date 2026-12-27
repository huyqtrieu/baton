# Kết quả bản thử

Môi trường: macOS 27.2.1 arm64, Blood 0.0.25, Claude Code 2.1.358. Mã thử nằm ngoài repo và đã bỏ.

| Mã | Câu hỏi | Kết quả | Quyết định |
|---|---|---|---|
| 0 | Blood 0.0.25 có đúng bản chính thức không? | `.archive-sha256` khớp `SHA256SUMS.txt` | Dùng bản có sẵn trong `~/.blood` |
| S1 | Token dài hạn có trả `rate_limits` không? | **Chờ người dùng nhập token.** Account chính: có đủ `five_hour` và `seven_day` | |
| S2 | `--settings` gắn được status line và hook cho một phiên không? | Được. Status line thay cái của người dùng; `BATON_SESSION` tới được hook và status line | Theo kế hoạch |
| S2 | Tín hiệu bận và rảnh | `UserPromptSubmit` là bận. `Stop` khi xong lượt. Bấm Esc: chỉ có `Interrupt`, không có `Stop` | Theo kế hoạch |
| S2 | `/clear` | `SessionEnd` (`reason: clear`) rồi `SessionStart` (`source: clear`), `session_id` mới | `on_start` cập nhật `claude_id` |
| S2 | Phiên bản Claude | Trường `version` trong JSON status line | Dùng cho `claude_version` |
| S2 | Chưa thử | `StopFailure`, `/compact`, từ chối quyền, hook `Stop` chặn dừng, tác vụ nền (`Stop` có trường `background_tasks`) | Kiểm tra ở Task 7 |
| S3 | Resume sang account khác | **Chờ người dùng nhập token** | |
| S4 | Blood chạy, dừng, mở lại Claude trong cùng terminal | Đạt: SIGTERM, mở lại bằng `--resume`, Claude vẫn nhớ nội dung cũ | Dùng `spawn_io`, không cần script sh |
| S4 | Tín hiệu | Ctrl-C không làm chết tiến trình cha. SIGTERM cho cha: Claude dừng, mã thoát 143. Ctrl-Z rồi `fg`: cả hai dừng và chạy tiếp | Theo kế hoạch |
| S4 | Chưa thử | Đóng cửa sổ (SIGHUP), SIGKILL Claude, đổi cỡ cửa sổ | Kiểm tra ở Task 6 |
| S5 | Server web bằng `pkg/http` | Đạt: chỉ nghe ở `127.0.0.1`, trả JSON, file chạy khoảng 700 KB | Kế hoạch 2 khả thi |
| S6 | Lệnh do Claude chạy có đọc được Keychain không? | **Có, không hỏi gì.** `security -i` qua stdin ghi được; mục không tồn tại trả mã 44 | Người dùng chấp nhận (2026-12-28) |

## Ghi chú cho người viết Blood

- `IoChild` là kiểu linear: phải tiêu thụ trên mọi nhánh. Mẫu chạy được: hàm con nhận `mut child` và trả kết quả, hàm ngoài gọi `child.close_exit()` rồi mới xử lý.
- `try f()` chỉ bọc được **một** loại lỗi thành `Result`; nhiều loại thì `let x: Option<T> = try f()`.
- `while true` không được coi là không bao giờ kết thúc: dùng biến kết quả.
- `std.json.encode` cần `Vec`, không nhận mảng cố định; literal `[...]` phải ghi kiểu `Vec<T>`.
- Thư mục chưa tin cậy: Claude hỏi trước, mặc định là "No, exit".
