<p align="center"><img src="docs/images/icon.png" width="112" alt="Biểu tượng Baton"></p>
<h1 align="center">Baton</h1>
<p align="center">Quản lý nhiều Claude account trên macOS: xem quota, chọn account cho phiên mới, cảnh báo khi sắp hết. Xem được cả quota Antigravity và Codex.</p>

![Màn hình Tài khoản, dữ liệu mẫu](docs/images/accounts.png)

Baton gồm một app SwiftUI và lệnh `baton` viết bằng [Blood](https://github.com/anomalyco/blood). Cả hai chạy trên máy bạn, không có server.

## Tính năng

- **Nhiều account:** account đã đăng nhập trong Claude Code, token dài hạn và API key.
- **Quota còn lại** của khung 5 giờ và 7 ngày, trong cửa sổ chính và trên thanh menu.
- **Quota của công cụ khác:** app tự nhận ra gói Antigravity và Codex đang đăng nhập trên máy. Chỉ xem, không đổi account của các công cụ đó.
- **Nhận ra khi bạn đăng nhập account khác**, và không trộn số của hai account.
- **Tự cập nhật quota** mỗi 5 phút khi app đang mở. Chọn được từ 1 đến 60 phút, hoặc tắt.
- **Đổi account bằng một cú bấm.** Chỉ áp dụng cho phiên mở sau đó, phiên đang chạy giữ nguyên.
- **Cảnh báo** khi quota xuống dưới ngưỡng bạn đặt.
- **API key dự phòng** cho phiên mới khi gần hết quota. Mặc định tắt vì tốn tiền. Baton không bao giờ tự chuyển sang subscription khác.
- **Kiểm tra kết nối** ngay khi thêm token hoặc API key, và bất cứ lúc nào bạn muốn.
- **Chạy nền trên thanh menu.** Đóng cửa sổ hoặc ⌘Q thì icon Dock biến mất, phần trên thanh menu vẫn theo dõi quota. Có thể bật tự mở khi đăng nhập Mac. Muốn tắt hẳn, bấm nút nguồn trong bảng hoặc ⌥⌘Q.
- **MCP theo từng client.** Mỗi thư mục chọn một profile với Jira, GitHub, Notion hoặc MCP riêng. Claude mở trong thư mục đó chỉ thấy MCP của client đó. Không cài gì vào repo.
- **Bí mật nằm trong Keychain.** App chỉ hiện phần đầu và 3 ký tự cuối, và chặn chụp màn hình cửa sổ nhập.

## Cài

Cần macOS 26, Xcode có Swift 6.2, [Claude Code](https://code.claude.com/docs) và Blood 0.0.25.

```sh
make install        # build, chép Baton.app vào /Applications rồi mở
make install-cli    # chỉ cài lệnh baton vào ~/.local/bin
```

Lần mở đầu tiên, app tự cài lệnh `baton` và thêm một đoạn có đánh dấu vào cuối file `.zshrc` mà zsh đang đọc, để lệnh `claude` trong Warp, iTerm, Terminal và Orca đi qua Baton. App báo khi đã làm và có nút tắt ngay. Tắt rồi thì app không tự bật lại.

App được ký để chạy trên máy đã build, chưa dùng để phát cho người khác.

Mỗi phiên bản của lệnh `baton` nằm riêng trong `~/.local/share/baton/versions`, nên cập nhật không làm hỏng phiên đang chạy. Muốn quay lại bản cũ, trỏ lại `~/.local/bin/baton` vào thư mục của bản đó.

## Dùng

```sh
claude setup-token                      # tạo token dài hạn, đăng nhập account cần thêm
baton account add "Client A" --token    # dán token, chữ không hiện
baton account add API --api-key
baton account test "Client A"           # thử xem token còn dùng được không
baton account list                      # quota còn lại của từng account
baton use "Client A"                    # chọn account cho phiên mới
baton run                               # mở Claude, nhận mọi tham số của claude
baton refresh --now                     # hỏi quota mới ngay
baton refresh-every 5                   # app tự hỏi mỗi 5 phút, 0 là tắt
baton warn-at 10                        # cảnh báo khi còn 10%
baton auto on --at 5                    # phiên mới dùng API key khi còn 5%, tốn tiền
baton mcp profile-add "Client A"        # bộ kết nối của một client
baton mcp add "Client A" jira           # hoặc github, notion, custom
baton mcp login jira-client-a           # mở trang đăng nhập
baton project set ~/work/a "Client A"   # thư mục này dùng profile đó
baton doctor                            # kiểm tra khi có gì không ổn
```

Sau khi app chạy lần đầu, cứ gõ `claude` như cũ là đã qua Baton. Bật hoặc tắt trong Cài đặt, hoặc bằng `baton shell on` và `baton shell off`. Khi đang tắt, mở phiên bằng `~/.local/bin/baton run`. App có bản mới thì lệnh `baton` tự được cập nhật theo. Chỉ hỗ trợ zsh.

## Cần biết

- Baton chỉ thấy phiên mở bằng `baton run`. Quota cập nhật sau mỗi câu trả lời của phiên đó, và theo lịch khi app đang mở.
- Hỏi quota theo lịch miễn phí với account chính. Với token dài hạn, mỗi lần tốn một câu rất ngắn, và chỉ hỏi khi khung 5 giờ đang chạy để không tự mở khung mới. API key không bao giờ bị hỏi.
- Chương trình chạy bằng quyền của bạn, kể cả lệnh do Claude chạy, vẫn đọc được token trong Keychain.
- **Orca** dùng được luôn, cả terminal lẫn chat, sau khi mở lại Orca. Để account Claude của Orca ở System default. [Chi tiết](docs/design/mcp-profiles.md#orca).
- `baton run` từ chối mở khi có cài đặt hoặc biến môi trường ghi đè account.
- Claude Code lên bản mới thì tự dùng API key tạm dừng, vì Baton chưa thử với bản đó. Muốn dùng tiếp: `baton auto accept`, hoặc bấm trong Cài đặt.
- `shell-init` gỡ alias `claude` nếu bạn đang có, nên các tham số trong alias đó không còn áp dụng.
- Quota của Antigravity lấy bằng `agy -p "/usage"`, của Codex bằng `codex app-server`. Baton không đọc thông tin đăng nhập của hai công cụ này. Codex đăng nhập bằng API key thì không có quota.
- Email của các gói chỉ lưu trên máy, trong `~/.local/state/baton`.
- Trong thư mục có profile MCP, MCP cài sẵn của Claude Code và connector claude.ai bị ẩn, trừ những cái bạn bật ở màn hình Profile MCP. MCP của plugin và `.mcp.json` trong repo vẫn hiện.
- Token dài hạn không dùng được connector claude.ai và Remote Control.
- Đây là dự án cá nhân, không phải sản phẩm của Anthropic. [Điều khoản của Anthropic](https://code.claude.com/docs/en/legal-and-compliance) giới hạn việc công cụ bên thứ ba giữ token Claude.ai. Hãy đọc trước khi dùng hoặc chia sẻ.

## Phát triển

```sh
make check      # kiểm tra kiểu và lint mã Blood
make test       # toàn bộ test: Blood, đầu cuối, Swift
```

| Thư mục | Nội dung |
|---|---|
| `core/` | Lõi và lệnh `baton`, viết bằng Blood |
| `app/` | App SwiftUI: `BatonKit` gọi lõi, `Baton` là giao diện |
| `scripts/` | Script build app, cài đặt, vẽ icon |
| `docs/` | Tài liệu bên dưới |

- [Kiến trúc](docs/architecture.md): các phần, cây thư mục, dữ liệu và những quy tắc phải giữ
- [Hợp đồng giữa app và lõi](docs/app-contract.md)
- [Kết quả thử với Claude Code](docs/spikes.md)
- [Hướng phát triển](docs/roadmap.md)
- Thiết kế: [account](docs/design/accounts.md), [MCP theo project](docs/design/mcp-profiles.md), [quota nhiều công cụ](docs/design/quota-tracking.md), [chuyển phiên đang chạy](docs/design/moving-sessions.md) (bản nháp)

## Gỡ

Làm theo thứ tự này, vì các bước đầu cần lệnh `baton`:

```sh
baton shell off                  # xóa đoạn của Baton trong .zshrc
baton mcp profile-remove TÊN     # từng profile, để xóa đăng nhập MCP khỏi Keychain
baton account remove TÊN         # từng account, để xóa token khỏi Keychain
rm ~/.local/bin/baton
rm -r ~/.local/share/baton ~/.config/baton ~/.local/state/baton
```

Cuối cùng, thoát hẳn Baton rồi xóa `/Applications/Baton.app`. Cài lại thì app thiết lập như lần đầu.
