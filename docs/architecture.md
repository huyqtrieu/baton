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

Quota còn được dùng ở nơi Baton không thấy, nên app gọi `baton refresh` theo lịch. Account chính hỏi bằng `claude -p "/usage"`, không tốn quota. Token dài hạn không dùng được lệnh này, nên hỏi một câu rất ngắn và đọc `rate_limit_event`.

## Cây thư mục

```text
core/                   lõi và lệnh baton (Blood)
├── package.blood
├── src/
│   ├── cli/            đọc lệnh, in kết quả
│   ├── accounts/       account và Keychain
│   ├── quota/          cảnh báo, API key dự phòng
│   ├── claude/         mọi thứ chạm vào Claude Code
│   ├── mcp/            profile MCP, project, đăng nhập
│   ├── tools/          gói của Antigravity và Codex, chỉ để xem
│   └── state/          kiểu dữ liệu, đọc và ghi file
└── tests/e2e/          chạy lệnh thật với claude, security, osascript giả
app/                    app macOS (SwiftUI)
├── Sources/BatonKit/   gọi lõi, không có giao diện
│   ├── Client/         chạy lệnh, theo dõi file
│   ├── Models/         dữ liệu từ status --json
│   └── Mock/           lõi giả cho test và xem trước
├── Sources/Baton/
│   ├── App/            khởi động, trạng thái chung, cửa sổ chính
│   ├── Features/       mỗi màn hình một thư mục
│   ├── Shared/         thành phần nhiều màn hình dùng
│   └── Preview/        dữ liệu mẫu khi BATON_PREVIEW=1
└── Tests/
scripts/                build app, cài đặt, vẽ icon
docs/
```

Test của Blood nằm cạnh file nó kiểm tra, tên `*_tests.blood`.

## Mã nguồn lõi

| Thư mục | File | Trách nhiệm |
|---|---|---|
| `cli` | `main` | Đọc lệnh, in kết quả, đổi lỗi thành câu dễ hiểu |
| | `status` | Dữ liệu cho `baton status --json` |
| | `shell`, `shell_setup`, `doctor` | Hàm zsh; cài lệnh và sửa `.zshrc`; tự kiểm tra |
| `accounts` | `account` | Thêm, đổi tên, thay bí mật, xóa, chọn account |
| | `vault` | Keychain, qua service `Vault` |
| | `probe` | Thử một account bằng một câu ngắn |
| `quota` | `refresh` | Khi nào hỏi lại quota, và hỏi account nào |
| | `auto` | API key dự phòng: khi nào hỏi, dùng đến lúc nào |
| | `notify` | Thông báo và hộp thoại macOS, qua service `Notify` |
| `claude` | `contract` | Mọi điều Baton giả định về Claude Code |
| | `launch` | Môi trường, tham số, `--settings`, phát hiện cài đặt ghi đè |
| | `supervise` | Chạy và theo dõi tiến trình `claude` |
| | `usage` | Đọc quota từ `/usage` và từ câu trả lời của `claude -p` |
| | `hook` | Xử lý status line và hook |
| | `identity` | Ai đang đăng nhập Claude Code; tách số khi đổi account |
| `mcp` | `model`, `store` | Profile, project; đọc và ghi `mcp.json` |
| | `launch` | Phiên trong một thư mục được thấy MCP nào |
| | `login` | Đăng nhập, kiểm tra, xóa kết nối; token của `gh` |
| `tools` | `login` | Danh sách các gói đang hoặc từng đăng nhập |
| | `agy`, `codex` | Đọc câu trả lời của từng công cụ |
| | `ask`, `refresh_tools` | Chạy lệnh của công cụ, lưu số và cảnh báo |
| `state` | `model` | Kiểu dữ liệu và quy tắc thuần: quota, ngưỡng, account hiệu lực |
| | `store` | Đọc, ghi và khóa file cấu hình, trạng thái |

## Dữ liệu

| Nơi | Nội dung |
|---|---|
| `~/.config/baton/config.json` | Account (id, tên, loại, ngày tạo, 3 ký tự cuối), account đang chọn, ngưỡng |
| `~/.config/baton/mcp.json` | Profile MCP, project, MCP dùng chung |
| `~/.local/share/baton/` | Các bản của lệnh `baton`, và lệnh `claude` đứng trước Claude Code trong PATH |
| `~/.local/state/baton/` | Quota, phiên đang chạy, lịch sử, email của các gói (`logins.json`), kết quả kiểm tra MCP, file `.zshrc` đang dùng, `--settings` của phiên do chương trình khác mở |
| Keychain | Token và API key |

File ghi qua file tạm rồi đổi tên, quyền `0600`. `config.json` hỏng hoặc của phiên bản mới hơn thì báo lỗi, không ghi đè. File trạng thái hỏng thì coi như chưa có số liệu.

## Quy tắc phải giữ

- Tự động chỉ được chuyển sang API key, không bao giờ sang subscription khác. Mặc định tắt.
- Trong project có profile, MCP của client khác không được hiện. Không đọc được danh sách MCP của Claude Code thì không mở phiên.
- Gói của công cụ khác nằm riêng trong `logins.json`, không bao giờ thành account để mở phiên Claude.
- Chỉ chạy lệnh chính thức của công cụ khác, không đọc thông tin đăng nhập của chúng.
- Số của account này không được ghi vào account khác: hỏi lại ai đang đăng nhập sau khi có số, và bỏ số từ phiên mở trước khi đổi account.
- Hỏi quota theo lịch không được dùng API key và không được tự mở khung 5 giờ mới của token.
- Đổi account không đụng phiên đang chạy.
- Người dùng tự chọn account thì lựa chọn đó thắng mọi thay thế tự động.
- Khi phiên mới đang dùng API key tính tiền, app phải hiện rõ.
- Token và key không nằm trong file, log, tham số dòng lệnh hay thông báo lỗi. Lõi chỉ trả về 3 ký tự cuối.
- Không sửa `~/.claude/settings.json`, không đụng đăng nhập của account chính.
- Lỗi trong hook không được làm hỏng phiên Claude.
- API key chỉ được coi là dùng được sau khi một phiên thật chạy xong một lượt với nó.

## Chưa kiểm tra với hệ thống thật

Test tự động dùng `claude`, `security` và `osascript` giả. Những phần sau chưa thử thật: phiên chạy bằng API key và câu hỏi xác nhận lần đầu của Claude, token dài hạn đi qua `baton run` và `baton account test`, thông báo và hộp thoại macOS, VoiceOver, Keychain đang khóa, đổi cỡ cửa sổ, `/compact`, quota Codex với gói ChatGPT, và đổi account thật ở cả ba công cụ.

## Lỗi nhỏ đã biết

- Bảng trên thanh menu chỉ mở bằng chuột. Lệnh bấm qua Trợ năng (AXPress) không mở được, nên VoiceOver có thể không dùng được bảng này; cửa sổ chính có đủ các thao tác đó.
- Phiên mở trước khi thay token có thể báo kết quả của token cũ cho account.
- Status line bị hủy giữa chừng có thể để script của người dùng chạy thêm tối đa 5 giây.
- Thông báo macOS chậm làm status line chậm theo.
- Bị `SIGTERM` đúng lúc đang nhập token thì terminal không hiện chữ gõ. Chạy `stty echo` để sửa.
