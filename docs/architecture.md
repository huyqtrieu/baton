# Kiến trúc

Tài liệu này mô tả những gì đã xây. Phần chưa xây nằm trong [hướng phát triển](roadmap.md).

```mermaid
flowchart LR
    App["Baton.app (SwiftUI)"] -->|"chạy lệnh, bí mật qua stdin"| Core["baton (Blood)"]
    Term["Terminal: baton run"] --> Core
    Core -->|"tiến trình con"| Claude["Claude Code"]
    Claude -->|"status line và hook"| Core
    Core --> Files["~/.config/baton\n~/.local/state/baton"]
    Core --> Keychain
    Files -->|"FSEvents"| App
```

Mọi quy tắc nằm trong lõi. App chỉ hiển thị và gọi lõi theo [hợp đồng](app-contract.md). Không có server và không mở cổng mạng.

## Một phiên chạy thế nào

1. `baton run` kiểm tra cài đặt và biến môi trường có ghi đè account không. Có thì từ chối và chỉ rõ chỗ.
2. Baton xóa các biến đăng nhập khỏi môi trường, rồi đặt nhiều nhất một biến cho account đang chọn. Account chính không cần biến nào.
3. Claude chạy là tiến trình con, dùng chung terminal. `--settings` gắn status line và hook cho riêng phiên này.
4. Status line gửi quota, hook gửi trạng thái bận, rảnh hoặc lỗi. Lõi ghi vào thư mục trạng thái, rồi chạy tiếp status line sẵn có của người dùng.
5. App thấy file đổi thì gọi lại `baton status --json`.

## Mã nguồn lõi

| File trong `src/` | Trách nhiệm |
|---|---|
| `main.blood` | Đọc lệnh, in kết quả, đổi lỗi thành câu dễ hiểu |
| `model.blood` | Kiểu dữ liệu và quy tắc thuần: quota, ngưỡng, account hiệu lực |
| `store.blood` | Đọc, ghi và khóa file cấu hình, trạng thái |
| `vault.blood` | Keychain, qua service `Vault` |
| `account.blood` | Thêm, đổi tên, thay bí mật, xóa, chọn account |
| `contract.blood` | Mọi điều Baton giả định về Claude Code |
| `launch.blood` | Môi trường, tham số, `--settings`, phát hiện cài đặt ghi đè |
| `supervise.blood` | Chạy và theo dõi tiến trình `claude` |
| `hook.blood` | Xử lý status line và hook |
| `auto.blood` | API key dự phòng: khi nào hỏi, dùng đến lúc nào |
| `notify.blood` | Thông báo và hộp thoại macOS, qua service `Notify` |
| `probe.blood` | Thử một account bằng một câu ngắn |
| `status.blood` | Dữ liệu cho `baton status --json` |
| `shell.blood`, `doctor.blood` | Hàm zsh, tự kiểm tra |

## Dữ liệu

| Nơi | Nội dung |
|---|---|
| `~/.config/baton/config.json` | Account (id, tên, loại, ngày tạo, 3 ký tự cuối), account đang chọn, ngưỡng |
| `~/.local/state/baton/` | Quota, phiên đang chạy, lịch sử |
| Keychain | Token và API key |

File ghi qua file tạm rồi đổi tên, quyền `0600`. `config.json` hỏng hoặc của phiên bản mới hơn thì báo lỗi, không ghi đè. File trạng thái hỏng thì coi như chưa có số liệu.

## Quy tắc phải giữ

- Tự động chỉ được chuyển sang API key, không bao giờ sang subscription khác. Mặc định tắt.
- Đổi account không đụng phiên đang chạy.
- Người dùng tự chọn account thì lựa chọn đó thắng mọi thay thế tự động.
- Khi phiên mới đang dùng API key tính tiền, app phải hiện rõ.
- Token và key không nằm trong file, log, tham số dòng lệnh hay thông báo lỗi. Lõi chỉ trả về 3 ký tự cuối.
- Không sửa `~/.claude/settings.json`, không đụng đăng nhập của account chính.
- Lỗi trong hook không được làm hỏng phiên Claude.
- API key chỉ được coi là dùng được sau khi một phiên thật chạy xong một lượt với nó.

## Chưa kiểm tra với hệ thống thật

Test tự động dùng `claude`, `security` và `osascript` giả. Những phần sau chưa thử thật: phiên chạy bằng API key và câu hỏi xác nhận lần đầu của Claude, token dài hạn đi qua `baton run` và `baton account test`, thông báo và hộp thoại macOS, VoiceOver, Keychain đang khóa, đổi cỡ cửa sổ, `/compact`.

## Lỗi nhỏ đã biết

- Phiên mở trước khi thay token có thể báo kết quả của token cũ cho account.
- Status line bị hủy giữa chừng có thể để script của người dùng chạy thêm tối đa 5 giây.
- Thông báo macOS chậm làm status line chậm theo.
- Bị `SIGTERM` đúng lúc đang nhập token thì terminal không hiện chữ gõ. Chạy `stty echo` để sửa.
