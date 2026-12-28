# Theo dõi quota nhiều công cụ

Trạng thái (2026-12-28): đã duyệt và đã xây. Chưa thử với gói ChatGPT của Codex và với việc đổi account thật.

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

- Theo lịch cập nhật quota đang có, mặc định 5 phút. Nút "Cập nhật quota ngay" hỏi tất cả.
- Chỉ chạy lệnh chính thức. Không đọc file đăng nhập hay Keychain của công cụ khác.
- Công cụ không cài thì không hiện. Cài mà chưa đăng nhập, bị lỗi, hoặc đăng nhập bằng API key thì hiện một dòng nói rõ lý do.
- App mở từ Finder có PATH rất ngắn, trong khi `codex` có thể nằm trong thư mục của nvm. Phải tìm được nó như trong Terminal.

## Nhiều account của cùng một công cụ

Nhận biết account bằng email. Account không còn đăng nhập vẫn ở trong danh sách kèm giờ cập nhật. Khung nào đã qua giờ reset thì không hiện số cũ. Có nút "Bỏ khỏi danh sách".

## Khi người dùng đăng nhập account khác

Áp dụng cho cả ba công cụ, gồm cả account chính của Claude.

- Mỗi lần hỏi quota, app hỏi luôn email đang đăng nhập. Hỏi khi mở app, khi cửa sổ được đưa lên trước, khi bấm "Cập nhật quota ngay", và theo lịch.
- Email đổi từ A sang B: B thành account đang đăng nhập và bắt đầu với số của chính nó. A giữ số cuối cùng và ghi "Không còn đăng nhập". Đăng nhập lại A thì dùng lại đúng dòng cũ.
- Hỏi email trước và sau khi hỏi quota. Hai lần khác nhau thì bỏ kết quả, để số của A không bao giờ ghi vào B.
- Account chính của Claude hiện thêm email. Nó vẫn là một lựa chọn duy nhất cho `baton run`, luôn dùng account Claude đang đăng nhập. A chỉ còn để xem, không chọn được.
- Đổi account chính thì lịch sử ghi một dòng, không kèm email.
- Phiên Claude mở từ trước khi đổi có thể vẫn gửi quota của A. Phiên ghi lại account lúc mở, và số từ phiên không khớp thì bỏ qua. Cách này an toàn dù phiên đang chạy giữ A hay chuyển sang B sau `/login`; nếu chuyển sang B thì số mới đến từ lần hỏi theo lịch.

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
```

- Chỉ hiện công cụ có account. Công cụ chưa cài, chưa đăng nhập, dùng API key hoặc không trả lời được thì ẩn; không có công cụ nào thì ẩn cả phần này. Account đã biết mà tạm thời không hỏi được thì vẫn hiện số cũ.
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
