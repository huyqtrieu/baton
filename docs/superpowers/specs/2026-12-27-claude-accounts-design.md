# Claude Accounts: bản thiết kế

Trạng thái: phần lõi đang xây; phần giao diện native (bản 10, 2026-12-28) chờ duyệt. Bản mẫu bấm được, dùng làm chuẩn bố cục: `2026-12-27-claude-accounts-mockup.html` (cùng thư mục).

**[Bạn]**: người dùng đã nói hoặc đã chốt. **[Đề xuất]**: quyết định của người viết, có thể đổi.

## 1. Mục đích
**[Bạn]** Một lập trình viên tự trả tiền cho nhiều Claude account với email khác nhau: 1 account đăng nhập sẵn trong Claude Code, nhiều token dài hạn (`claude setup-token`) và 1 API key. Cần một app macOS native (giao diện SwiftUI/AppKit, không dùng web), lõi viết bằng Blood, để thêm nhiều account rồi dùng, cảnh báo khi gần hết quota, chuyển account, và quản lý MCP Jira, GitHub, Gmail, Slack, Notion và MCP tùy chỉnh theo từng client.

**[Bạn]** Không quan tâm Claude account nào dùng cho project nào. Riêng MCP thì mỗi project dùng một profile.

Thành công: nhìn một màn hình là biết đang dùng account nào và còn bao nhiêu quota; đổi account bằng một cú bấm; đổi xong vẫn còn MCP.

## 2. Phạm vi
Có: danh sách account; một account "đang dùng"; mở Claude bằng account đó; quota 5 giờ và 7 ngày; cảnh báo; chuyển tay; tự chuyển sang API key; lịch sử chuyển; profile MCP và gắn project với profile.

Không có trong bản đầu: gắn Claude account với project, tự tạo token, chợ MCP có sẵn để tìm và cài, đồng bộ nhiều máy, App Store, Windows và Linux.

Không được xảy ra:
- **[Bạn]** Đổi account làm ảnh hưởng phiên đang chạy khi người dùng chưa đồng ý.
- Project của client này thấy Jira, Gmail hoặc Slack của client khác.
- App tự xoay vòng giữa các subscription. Tự động **chỉ** chuyển sang API key; sang subscription khác luôn do người dùng bấm.
- Token, key hoặc secret nằm trong file, log, tham số dòng lệnh, hay được lõi gửi ngược về giao diện.
- App tự tiêu tiền API khi người dùng chưa bật tự chuyển.
- App sửa `~/.claude/settings.json` hoặc đăng nhập của account chính.

## 3. Các cách đã cân nhắc
| Cách | Được | Mất |
|---|---|---|
| **1. Lõi Blood, app SwiftUI/AppKit** (chọn) | App macOS thật: Liquid Glass, thanh menu, thông báo và phím tắt của hệ thống; không cần server | Hai ngôn ngữ; cần Xcode để build |
| 1b. Lõi Blood, giao diện web chạy trên máy | Giữ nguyên bản mẫu HTML | Mở trong trình duyệt, phải bảo vệ server; người dùng đã loại ngày 2026-12-28 |
| 2. Lõi Blood, cửa sổ riêng bằng `pkg/ui` | Giống app thật | Chưa biết có vẽ được như bản mẫu không |
| 3. Proxy tráo token theo từng request | Đổi ngầm, không mở lại phiên | Token đi qua lớp trung gian; đã loại |
| 4. Mỗi account một `CLAUDE_CONFIG_DIR`, đăng nhập đầy đủ | Cách Anthropic có tài liệu, nhiều khả năng có quota | Cài đặt, lịch sử và MCP tách riêng từng account. Là phương án dự phòng nếu token không trả về quota |
| 5. Dùng CCS cho account | Có sẵn: nhiều account, quota, dashboard | Không thấy có profile MCP theo project; tự đổi account đi qua proxy. Là phương án dự phòng nếu cách 4 cũng không được |

**[Bạn]** Cách 1: giao diện là app native bằng SwiftUI/AppKit, không dùng web. **[Đề xuất]** Mọi quy tắc nằm trong lõi Blood; app chỉ hiển thị và gọi lõi.

## 4. Các phần
`Baton.app` (SwiftUI) và một file chạy tên `baton` (Blood) nằm sẵn trong app **[Đề xuất]**:

| Lệnh | Việc |
|---|---|
| `baton` | Mở `Baton.app` |
| `baton status --json` | Lệnh cho app: account, quota, phiên, cài đặt trong một lần đọc |
| `baton run [tham số claude]` | Chạy Claude trong thư mục hiện tại bằng account đang dùng |
| `baton mcp-header <tên>` | Lệnh nội bộ để Claude Code lấy token Jira hoặc GitHub lúc kết nối |
| `baton mcp-exec <tên>` | Lệnh nội bộ để chạy MCP tùy chỉnh kèm biến bí mật |
| `baton hook <loại>` | Lệnh nội bộ để Claude Code báo quota và trạng thái |

### 4.1 Dữ liệu
- `~/.config/baton/config.json`: account (id, tên, loại, ngày tạo token, 3 ký tự cuối), account đang dùng, API key dự phòng, ngưỡng, công tắc tự chuyển.
- `~/.config/baton/mcp.json`: profile MCP, project và profile đã chọn.
- `~/.local/state/baton/`: quota từng account, phiên đang chạy, lịch sử chuyển.
- Token và key: Keychain, tên `baton-<account>`, ghi bằng `security -i` qua stdin.
- Ghi file tạm rồi đổi tên, quyền 0600. File có số phiên bản; gặp phiên bản mới hơn thì chỉ đọc, không ghi.
- Chỉ `baton run` thực hiện việc chuyển. App và lệnh khác chỉ ghi yêu cầu.
- Bản cài nằm theo phiên bản trong `~/.local/share/baton`, có quay lại bản trước, gỡ cài đặt và `baton doctor`.

### 4.2 `baton run`
1. Kiểm tra cài đặt Claude của người dùng và thư mục hiện tại có `apiKeyHelper` hoặc biến đăng nhập trong `env` không. Nếu có thì không mở và chỉ rõ file, để tránh dùng nhầm account.
2. Xóa `ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN`, `CLAUDE_CODE_OAUTH_TOKEN` khỏi môi trường. Token dài hạn đặt `CLAUDE_CODE_OAUTH_TOKEN`; API key đặt `ANTHROPIC_API_KEY`; account chính không đặt gì. Từ chối mở khi môi trường có biến đổi địa chỉ hoặc nhà cung cấp, như `ANTHROPIC_BASE_URL`, vì token có thể bị gửi sang nơi khác.
3. Chạy `claude` là tiến trình con dùng chung terminal, kèm `--settings` để gắn status line và hook cho riêng phiên này.
4. Khi có yêu cầu chuyển và phiên đã rảnh: dừng Claude, chạy lại với account mới và `--resume <session id>` trong cùng cửa sổ. Giữ mọi giới hạn quyền của phiên cũ; gặp cờ lạ thì không chuyển. Mở lại không được thì quay về account cũ và báo.
5. Người dùng tự thoát Claude thì thoát theo, trả đúng mã thoát.

### 4.3 `baton hook`
- **Status line:** lưu `rate_limits` và `session_id`, rồi chạy script status line sẵn có của người dùng với cùng đầu vào và in lại kết quả.
- **Bận/rảnh:** `UserPromptSubmit` là bận, `Stop` là rảnh, `Interrupt` (bấm Esc) là rảnh, `StopFailure` là rảnh kèm lỗi và không bao giờ được tính là "key dùng được".
- Lỗi trong hook không được làm hỏng phiên Claude.

### 4.4 Chuyển account
**[Đề xuất]** Làm theo hai bước: đổi account cho phiên mới trước; chuyển phiên đang chạy là kế hoạch riêng, sau khi bản thử cho thấy Claude Code cho phép.
- **[Bạn]** Bấm "Dùng" chỉ đổi account cho phiên mở **sau đó**. Phiên đang chạy giữ nguyên account cũ.
- Nếu có phiên đang chạy, app hỏi: "Chuyển cả N phiên" hoặc "Chỉ dùng cho phiên mới". Đóng hộp thoại nghĩa là chỉ dùng cho phiên mới.
- Phiên được chuyển luôn chờ xong lượt hiện tại. Hộp thoại nói trước: chữ đang gõ dở sẽ mất, lệnh chạy nền có thể dừng.
- Nhiều phiên có thể chạy cùng lúc bằng các account khác nhau.

### 4.5 Cảnh báo và tự chuyển
- Ngưỡng **cảnh báo** mặc định là còn 10%, ngưỡng **tự chuyển** riêng mặc định là còn 5% và không lớn hơn ngưỡng cảnh báo. Cảnh báo tính cho cả khung 5 giờ và 7 ngày; mỗi khung báo một lần cho đến khi reset. Thông báo macOS gửi từ hook nên vẫn chạy khi đã đóng app.
- **Tự chuyển mặc định tắt**, chỉ theo khung **5 giờ**. Khi bật có hai mức: (1) phiên **mở mới** dùng API key dự phòng đến giờ reset; (2) phiên **đang chạy** cũng chuyển sau khi xong lượt, có công tắc riêng, mặc định tắt, chỉ khi bản thử cho thấy Claude Code cho phép êm. Khung 7 ngày chỉ cảnh báo, vì tự chuyển có thể tốn tiền nhiều ngày liền. **[Đề xuất]**
- Người dùng chọn account trong lúc đang hỏi thì lựa chọn đó thắng.
- Mức (2): khi phiên **rảnh**, hiện hộp thoại 30 giây có Hủy và Chuyển ngay, nói rõ sẽ tốn tiền và mất chữ đang gõ. Người dùng gửi thêm yêu cầu thì đợi hết lượt mới. Hủy áp dụng cho mọi phiên của account đó đến lúc reset.
- Quota đã reset trước khi kịp chuyển thì không chuyển nữa. Tắt tự chuyển, hoặc tự chọn một account, thì mọi thay thế tạm thời hết hiệu lực ngay.
- Khi quota reset, nhắc phiên còn đang dùng API key và cho chuyển lại.
- Tự chuyển là tạm thời: phiên mở mới dùng API key đến giờ reset, rồi trở lại account cũ. Phiên đang chạy không bị đổi ngược.
- Nhiều API key: chọn một key dự phòng, mặc định là key đầu tiên. Chưa có key thì khóa công tắc và nói lý do.

### 4.6 MCP theo profile
**[Bạn]** Quản lý MCP Jira, GitHub, Gmail, Slack, Notion và MCP tùy chỉnh như Google Chrome; nhiều client thì mỗi project dùng một bộ riêng.

- **Profile** là một bộ kết nối của một client: tối đa một Jira, một GitHub, một Gmail, một Slack, một Notion, cộng số MCP tùy chỉnh bất kỳ. Ví dụ "Client A", "Cá nhân".
- **Project** là một thư mục trên máy và chọn **một** profile, hoặc không chọn. Nhiều project dùng chung một profile được.
- **Dùng chung** là MCP mọi project đều thấy, ví dụ Notion cá nhân.
- Profile MCP độc lập với Claude account: đổi account không đổi MCP, và ngược lại.
- Đổi profile của project chỉ áp dụng cho phiên Claude mở sau đó. Phiên cũ đang giữ profile trước thì không cho chuyển account, vì mở lại sẽ nạp profile mới; app nói rõ và để người dùng tự mở phiên mới.
- Thư mục chưa được Claude Code tin cậy thì token Jira và GitHub không được nạp. App hiện "Cần tin cậy thư mục", không báo nhầm là lỗi đăng nhập.
- Dữ liệu MCP nằm ở file riêng `mcp.json`, để thao tác account không bao giờ ghi đè.

| MCP | Địa chỉ | Đăng nhập |
|---|---|---|
| Jira | `https://mcp.atlassian.com/v2/mcp` | OAuth một nút (mặc định), hoặc API token nếu admin của client đã bật |
| GitHub | `https://api.githubcopilot.com/mcp`; với ghe.com là `https://copilot-api.<tên>.ghe.com/mcp` | Chọn account đã đăng nhập trong `gh`. Token lấy lúc kết nối bằng `gh auth token --user`, không lưu thêm bản nào. Account mới đăng nhập qua `gh auth login --web` |
| Gmail | `https://gmailmcp.googleapis.com/mcp/v1` | Chỉ OAuth. Lần đầu cần Google Cloud project và OAuth client; Google chưa có hướng dẫn cho Claude Code |
| Slack | `https://mcp.slack.com/mcp` | OAuth một nút, dùng client ID Slack công bố cho Claude Code (`slackapi/slack-mcp-plugin`), cổng 3118; workspace có thể đòi admin duyệt |
| Notion | `https://mcp.notion.com/mcp` | OAuth, không cần chuẩn bị |
| Google Chrome | Lệnh `npx -y chrome-devtools-mcp@<phiên bản> --isolated --no-usage-statistics` | Không cần. Mở một Chrome riêng, không dùng tab và đăng nhập hiện tại |
| Tùy chỉnh | Địa chỉ web hoặc lệnh do người dùng nhập | OAuth, token hoặc biến bí mật cất trong Keychain |

**Phiên Claude nhận MCP bằng cách nào**
- App ghi sẵn vào cấu hình của Claude Code (`~/.claude.json`) qua lệnh chính thức. Claude tự đọc theo thư mục lúc khởi động; không cần app đang mở, không cần viết hướng dẫn trong `CLAUDE.md`.
- Agent con dùng MCP của phiên cha, trừ khi file agent đó tự giới hạn công cụ. Công cụ khác Claude Code (Codex, Cursor) không đọc cấu hình này.
- Đã thử với Claude Code 2.1.358, cấu hình tạm: MCP cài ở gốc một repo git thấy được từ thư mục con và worktree của repo đó, không thấy từ thư mục khác.
- Cũng đã thử: MCP cài ở thư mục cha **không phải repo** thì thư mục con và repo bên trong **không thấy**. Vì vậy khi project là thư mục cha chứa nhiều repo (như client-api), app tìm các repo bên trong và áp dụng profile cho từng repo.
- Repo mới clone: `baton run` kiểm tra và bổ sung MCP trước khi mở Claude; app cũng quét lại khi mở. Gõ thẳng `claude` trong repo chưa quét thì chưa có MCP của profile.
- Đổi profile thì gỡ kết nối cũ khỏi mọi repo của project rồi thêm kết nối mới. Chỉ gỡ kết nối do app tạo.

Cách làm:
- Mỗi kết nối có tên riêng, ví dụ `jira-client-a`. Kết nối của profile được cài ở phạm vi `local` của từng repo trong project; MCP dùng chung ở phạm vi `user`.
- Chỉ dùng lệnh chính thức `claude mcp add`, `add-json`, `login`, `logout`, `remove`. Không tự sửa file cấu hình.
- **Jira API token** nằm trong Keychain. Cấu hình dùng `headersHelper` gọi `baton mcp-header <tên>` để lấy lúc kết nối, nên token không nằm trong file.
- **[Bạn]** Bấm kết nối là mở thẳng trang đăng nhập. App chạy `claude mcp login <tên>` ở nền, lệnh này tự mở trình duyệt và nhận kết quả. App hiện màn hình chờ, có Hủy và Mở lại trang, rồi tự đóng khi xong.
- Trước khi mở trang, nhắc chọn đúng tài khoản của client, vì trình duyệt có thể đang đăng nhập client khác. Xong thì hiện site hoặc email vừa kết nối nếu đọc được; nếu không thì hỏi người dùng tên hiển thị.
- Mỗi lúc chỉ một lần đăng nhập, vì Slack dùng cổng cố định 3118.
- Riêng Gmail: client secret nhập một lần trong Terminal để Claude Code tự hỏi; app không nhận hay lưu.
- Token Jira không gắn với một site. App hiện site của từng kết nối và cảnh báo khi hai profile dùng cùng email Jira.
- Connector claude.ai của account chính thấy ở mọi project nên có thể lẫn client. **[Đề xuất]** `baton run` tắt chúng cho phiên nằm trong project có profile; đổi được trong Cài đặt.
- MCP tùy chỉnh chạy với quyền của người dùng: hiện nguyên lệnh hoặc địa chỉ để xác nhận trước khi thêm. Biến bí mật không ghi thẳng vào cấu hình; app bọc lệnh bằng `baton mcp-exec <tên>` để nạp từ Keychain.
- **Cách ly client:** trước khi bật profile đầu tiên, app liệt kê Jira, GitHub, Gmail, Slack đang thấy ở mọi project và bắt người dùng chọn cho từng cái: chuyển vào profile, hay cố ý dùng chung. Chưa chọn xong thì project hiện "Chưa tách riêng". Chỉ bảo đảm cách ly cho phiên mở qua `baton`.
- **Nhiều repo:** hiện danh sách repo tìm được để chọn, tiến độ, và lỗi từng repo kèm Thử lại. Gỡ hết kết nối cũ trước khi thêm mới; repo đổi dở thì `baton run` không mở. Nếu bản thử M7 đạt, dùng `--mcp-config` lúc mở thay cho cài từng repo.
- Bí mật của MCP gắn với đúng địa chỉ hoặc lệnh đã xác nhận; sửa địa chỉ hoặc lệnh thì phải xác nhận lại.
- Thứ tự làm: GitHub và Jira trước, rồi Slack, Notion, tùy chỉnh; Gmail cuối cùng.
- MCP có sẵn trên máy (ví dụ `jira`, `notion`) hiện ở mục Dùng chung và được giữ nguyên. App chỉ chuyển vào profile khi người dùng đồng ý.
- Ngắt kết nối hoặc xóa profile đang được dùng phải xác nhận, kèm tên các project bị ảnh hưởng.
- Client chặn kết nối thì app hiện lỗi, không tìm cách vượt qua.

### 4.7 Giao diện
**[Bạn]** App native bằng SwiftUI/AppKit, theo ngôn ngữ thiết kế mới nhất của Apple, dễ dùng. Bản mẫu là chuẩn về bố cục và nội dung, còn nút, danh sách, sidebar, bảng chọn dùng thành phần của hệ thống; trang `2026-12-27-claude-accounts-review.html` gom mọi màn hình để duyệt.

| Màn hình | Việc chính |
|---|---|
| Tài khoản | Xem account đang dùng, quota còn lại, đổi account |
| Phiên đang chạy | Đổi account cho đúng một phiên |
| Project | Chọn profile MCP cho từng thư mục |
| Profile MCP | Kết nối Jira, GitHub, Gmail, Slack của từng client; thêm MCP tùy chỉnh |
| Lịch sử | Các lần chuyển, do bạn hay tự động |
| Cài đặt | Ngưỡng cảnh báo, tự chuyển, connector claude.ai, sáng/tối |

- Quota hiển thị là phần **còn lại**. Vòng ngoài 5 giờ, vòng trong 7 ngày. Xanh khi còn nhiều, cam từ 40% trở xuống, đỏ khi chạm ngưỡng. Luôn kèm con số, không chỉ dựa vào màu.
- Sidebar sát mép, toolbar liền khối. Hiệu ứng trong mờ chỉ dùng cho điều hướng, không dùng cho nội dung.
- Sáng/tối theo macOS, dùng được bằng bàn phím, tôn trọng cài đặt giảm chuyển động và giảm trong suốt.
- **[Đề xuất]** SwiftUI cho mọi màn hình. AppKit chỉ dùng khi SwiftUI không làm được, ví dụ chỉnh cửa sổ hoặc thanh menu.
- **[Đề xuất]** Thêm biểu tượng trên thanh menu: quota còn lại của account đang dùng, bấm vào để đổi account.
- **[Đề xuất]** Yêu cầu macOS 26 trở lên, là bản đầu có Liquid Glass.
- Account chưa có số liệu thì ghi rõ. Số cũ kèm giờ cập nhật; qua giờ reset thì không hiện số cũ nữa.
- Token dài hạn: hỏi ngày tạo, tính hạn 1 năm, nhắc khi còn 30 ngày.
- Đổi tên, thay token, xóa account. Không xóa được account đang dùng trước khi chọn account khác.
- Chi phí API là ước tính từ các phiên chạy qua app.

**Bản mẫu còn thiếu, app phải có:**
- Cảnh báo cho mọi account đang có phiên chạy, không chỉ account đang chọn, kèm tên phiên.
- Phiên: đang chờ chuyển (có Hủy), kẹt giữa lượt (có Chuyển ngay), chuyển lỗi; hỏi xác nhận trước khi đổi account của một phiên; "Tạm dùng API key đến 15:40".
- Account: Đổi tên, Thay token, Xóa; token sắp hết hạn được làm nổi bật; token bị từ chối.
- Cài đặt: ngưỡng tự chuyển riêng. Profile: thêm Notion.
- MCP: cần đăng nhập lại, đăng nhập quá hạn, chờ admin duyệt, sai tài khoản; hướng dẫn từng bước cho Gmail.
- Ghi rõ account đang chọn chỉ áp dụng cho phiên mở qua `baton`, kèm lệnh `baton run` và cách bật hàm `claude` trong shell.
- Giữ vị trí con trỏ bàn phím sau mỗi thao tác, đặt tên cho hộp thoại, không đọc đếm ngược mỗi giây.

### 4.8 App nói chuyện với lõi
**[Đề xuất]** Không có server và không mở cổng mạng nào.
- App chạy file `baton` nằm trong chính nó, với tham số riêng lẻ, không qua shell. Kết quả đọc bằng `--json`, có số phiên bản; lệnh lỗi trả mã lỗi và một câu tiếng Việt.
- Token và key chỉ đi một chiều qua stdin của `baton`, không qua tham số. Lõi chỉ trả về 3 ký tự cuối. App không tự đọc Keychain và không giữ token sau khi gửi.
- App theo dõi thư mục trạng thái để cập nhật ngay khi quota hoặc phiên đổi, rồi gọi lại `baton status --json`. App không tự đọc hay ghi các file đó.
- App không chạy trong sandbox, vì phải gọi `claude`, `gh` và `security`. Ký để chạy trên máy này; phát hành cho người khác cần ký và công chứng riêng.
- Đăng nhập MCP vẫn mở trang của Jira, Slack... trong trình duyệt, vì đó là cách các dịch vụ này cho đăng nhập.

## 5. Giới hạn đã biết
- Claude Code chỉ báo quota của phiên đang chạy, sau phản hồi đầu tiên. Account nghỉ chỉ có số lần cuối.
- Chỉ theo dõi và chuyển được phiên mở qua `baton`.
- Token dài hạn không có Remote Control và connector claude.ai.
- Hết quota giữa lượt: phiên có thể không báo rảnh; vẫn chuyển tay được, có hỏi xác nhận.
- **Chương trình chạy bằng quyền của bạn, kể cả lệnh do Claude chạy, có thể đọc được token** qua lệnh `security` hoặc môi trường. Keychain ở đây chống lộ ra file, không chống phần mềm đang chạy trên máy. Bản thử S6 đo mức độ, người dùng quyết định chấp nhận hay không.
- Gõ thẳng `claude` sẽ dùng account chính, trừ khi người dùng bật hàm `baton shell-init`. Claude mở từ IDE hoặc app desktop không được quản lý.
- Trần chi tiêu thật phải đặt trong Claude Console.
- Blood còn pre-alpha: khóa một phiên bản compiler.
- Claude Code cập nhật có thể đổi hook hoặc trường dữ liệu. Phiên bản chưa thử thì tạm dừng phần tự động và báo cho người dùng.

## 6. Phải thử trước khi xây
| Câu hỏi | Nếu không được |
|---|---|
| Token dài hạn có trả về `rate_limits` không? | Hỏi người dùng: cảnh báo chỉ còn chạy cho account chính |
| `--resume` có chạy khi đổi account và đổi sang API key không? | Claude Code có chặn đổi account khi resume (`--allow-account-switch` chỉ chạy với `--print`). Bị hỏi: chỉ chuyển tay. Bị từ chối: bỏ chuyển phiên đang chạy, giữ đổi cho phiên mới. Hỏi người dùng ở cả hai trường hợp |
| MCP đã đăng nhập có dùng được ở mọi account không? | Đăng nhập lại theo account |
| Hai Jira hoặc hai Gmail cùng địa chỉ, khác tên, có giữ đăng nhập tách nhau không? | Hỏi người dùng: đây là nền của profile |
| `claude mcp login` có chạy được ở nền, không cần Terminal không? | Mở Terminal cho bước đăng nhập, trình duyệt vẫn tự mở |
| Token của `gh` có dùng được với GitHub MCP, cả github.com và ghe.com không? | Dùng personal access token, cất trong Keychain |
| Đăng nhập một lần có dùng chung cho cùng một tên MCP ở nhiều repo không? | Hỏi người dùng: đăng nhập từng repo là không chấp nhận được với client nhiều repo |
| `headersHelper` lấy được Jira token từ Keychain không? | Dùng OAuth cho Jira |
| Gmail và Slack có đăng nhập được từ Claude Code không? | Bản đầu chỉ có Jira và Notion, hỏi người dùng về hai cái còn lại |
| Claude có hỏi xác nhận khi gặp API key lần đầu không? | Hướng dẫn xác nhận khi thêm key; chưa xong thì chưa cho bật tự chuyển |
| `--settings` có gắn được status line và hook cho riêng một phiên không? | Hỏi người dùng trước khi sửa cài đặt chung |
| Blood có chạy được `claude` dùng chung terminal, dừng và mở lại không? | Dùng script shell nhỏ cho phần này |
| App SwiftUI có gọi được `baton` nằm trong app, đọc JSON và gửi token qua stdin không? | Hỏi người dùng trước khi đổi cách nối |

Bản thử dùng xong bỏ. Compiler Blood chưa có trong PATH; hỏi người dùng trước khi cài.

## 7. Kiểm thử
- Tự động với `claude` giả: chọn biến môi trường, không đụng phiên đang chạy khi đổi account, ngưỡng và báo một lần, chuyển tạm rồi trở lại, JSON thiếu trường, lệnh MCP được gọi đúng thư mục và đúng profile, token không lọt ra file, log hay JSON trả cho app.
- Thử tay với account và MCP thật: người dùng tự nhập token và đăng nhập.

## 8. Để người xây quyết
Cách chia module, API nội bộ, cách cập nhật giao diện, thư viện Blood cụ thể, cách mở Terminal (mặc định Terminal.app).
