# Baton

Quản lý nhiều Claude account trên macOS: chọn account cho phiên mới và xem quota còn lại. Lõi viết bằng Blood, app viết bằng SwiftUI (trong `app/`).

## Cài

Cần Blood 0.0.25 và Claude Code.

```sh
blood build -o bin/baton
sh tools/install.sh
```

Mỗi phiên bản nằm trong thư mục riêng ở `~/.local/share/baton/versions`, nên cập nhật không làm hỏng phiên đang chạy. Muốn quay lại bản cũ, trỏ lại `~/.local/bin/baton` vào thư mục của bản đó.

## Dùng

```sh
claude setup-token                      # tạo token dài hạn, đăng nhập account cần thêm
baton account add "Client A" --token    # dán token, chữ không hiện
baton account add API --api-key
baton account test "Client A"           # thử xem token còn dùng được không
baton account list                      # quota còn lại của từng account
baton use "Client A"                    # chọn account cho phiên mới
baton run                               # mở Claude, nhận mọi tham số của claude
baton doctor                            # kiểm tra khi có gì không ổn
```

Muốn gõ `claude` như cũ mà vẫn qua Baton, tự thêm dòng này vào `~/.zshrc`:

```sh
eval "$(baton shell-init)"
```

## Cần biết

- Đổi account chỉ áp dụng cho phiên mở sau đó. Phiên đang chạy giữ account cũ.
- Quota chỉ cập nhật khi account có phiên đang chạy, sau câu trả lời đầu tiên.
- Token nằm trong Keychain. Chương trình chạy bằng quyền của bạn, kể cả lệnh do Claude chạy, vẫn đọc được.
- `baton run` không nhận `--settings` và từ chối mở khi có cài đặt hoặc biến môi trường ghi đè account.
- Token dài hạn không dùng được connector claude.ai và Remote Control.

## Gỡ

```sh
baton account remove TÊN     # từng account, để xóa token khỏi Keychain
rm ~/.local/bin/baton
rm -r ~/.local/share/baton ~/.config/baton ~/.local/state/baton
```

Bỏ dòng `shell-init` trong `~/.zshrc` nếu đã thêm.

## Phát triển

```sh
blood test && blood check && blood lint
sh tests/e2e.sh              # chạy với claude và security giả, HOME tạm
swift test --package-path app
```
