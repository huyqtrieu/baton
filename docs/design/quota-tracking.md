# Theo dõi quota nhiều công cụ

Trạng thái (2026-12-28): chờ duyệt, chưa xây.

## Mục đích

Mở app là thấy quota của mọi gói đang dùng trên máy: Claude, Antigravity (`agy`) và Codex. Người dùng dùng mỗi công cụ cho việc riêng và bàn giao bằng file, nên không cần chuyển qua lại tự động.

## Người dùng đã chốt

- Khi mở, app tự kiểm tra các account subscription **đang đăng nhập trên máy**.
- Token và API key chỉ được kiểm tra khi người dùng **thêm vào**.
- Làm theo dõi quota trước, các việc khác sau.

## Cách đã cân nhắc

| Cách | Được | Mất |
|---|---|---|
| **Hỏi account đang đăng nhập** (người dùng chọn) | Không phải cài gì; Baton không giữ thêm token | Mỗi công cụ chỉ có một account có số mới |
| Mỗi account một thư mục riêng | Mọi account luôn có số mới | Đăng nhập lại từng account; với agy phải đổi `HOME`, không chính thức |
| Lấy token rồi tự gọi server | Nhanh | Trái điều khoản của Google; đã loại |

## Hỏi từng công cụ

| Công cụ | Ai đang đăng nhập | Quota | Đã thử |
|---|---|---|---|
| Claude | `claude auth status` | `claude -p "/usage"` | Có, không tốn quota |
| Antigravity | `agy login --status` | `agy -p "/usage" --output-format json` | Có, 0 token |
| Codex | `codex app-server`, `account/read` | `account/rateLimits/read` | Mới thử tới bước báo "cần đăng nhập ChatGPT", vì máy đang dùng API key |

- Hỏi khi mở app, rồi theo lịch cập nhật quota đang có (mặc định 5 phút). Nút "Cập nhật quota ngay" hỏi tất cả.
- Chỉ chạy lệnh chính thức. Không đọc file đăng nhập hay Keychain của công cụ khác.
- Công cụ không cài thì không hiện. Cài mà chưa đăng nhập, bị lỗi, hoặc đăng nhập bằng API key thì hiện một dòng nói rõ lý do.
- App mở từ Finder có PATH rất ngắn, trong khi `codex` có thể nằm trong thư mục của nvm. Phải tìm được nó như trong Terminal.

## Nhiều account của cùng một công cụ

Nhận biết account bằng email. Người dùng đăng nhập account khác thì account cũ vẫn còn trong danh sách với số cuối cùng, ghi "Không còn đăng nhập" và giờ cập nhật. Khung nào đã qua giờ reset thì không hiện số cũ. Có nút "Bỏ khỏi danh sách".

## Token và API key của Claude

- Bấm Thêm hoặc Thay là app lưu rồi kiểm tra ngay, không cần bấm "Kiểm tra kết nối".
- Kiểm tra không đạt thì vẫn giữ account và hiện lý do, vì có thể chỉ do mất mạng.
- Baton không tự dò token hay API key có sẵn trên máy.
- Sau khi thêm, token tiếp tục được cập nhật theo lịch như hiện nay. API key không bao giờ bị hỏi theo lịch.

## Giao diện

Màn hình Tài khoản giữ nguyên phần Claude, thêm phần "Công cụ khác" bên dưới:

```text
Công cụ khác
  Antigravity   a@example.com                     2 phút trước
                Gemini       5 giờ 100%   7 ngày 100%
                Claude/GPT   5 giờ 100%   7 ngày 100%
  Antigravity   b@example.com   Không còn đăng nhập    hôm qua
                Gemini       7 ngày 40%
  Codex         Đang dùng API key, không có quota
```

- Các dòng này không có nút "Dùng": app chỉ xem, không đổi account của agy hay Codex.
- Cảnh báo quota thấp dùng chung ngưỡng hiện có, mỗi khung báo một lần cho đến khi reset.
- Thanh menu vẫn hiện quota của account Claude đang dùng; mở menu ra thì thấy thêm các công cụ khác.

## Quy tắc

- Lưu tách khỏi danh sách account của Claude, để `baton run`, `baton use` và tự chuyển không bao giờ chọn nhầm account của công cụ khác.
- Email chỉ lưu trong thư mục trạng thái trên máy, quyền `0600`, không ghi vào lịch sử hay lỗi.
- Số khung và độ dài khung theo đúng công cụ trả về, không ép vào 5 giờ và 7 ngày.
- Một công cụ hỏng hoặc chậm không làm các công cụ khác mất số.

## Không làm trong bản này

Đổi hoặc mở phiên agy, Codex; tự chuyển giữa các công cụ; danh sách phiên đang chờ; chi phí API; công cụ khác ngoài ba công cụ trên.

## Để người xây quyết

Tên file, cấu trúc JSON trong `baton status`, cách tìm lệnh trong PATH, chạy lần lượt hay song song, thời gian chờ từng lệnh.
