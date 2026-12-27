# Claude Accounts Core Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Công cụ dòng lệnh `baton` quản lý nhiều Claude account, mở Claude đúng account, theo dõi quota, cảnh báo, và tự dùng API key cho phiên mới khi gần hết quota.

**Architecture:** `baton run` chạy `claude` là tiến trình con dùng chung terminal và gắn status line cùng hook riêng cho phiên đó qua `--settings`. Hook ghi quota và trạng thái vào file; `baton run` đọc file để theo dõi phiên. Chuyển phiên **đang chạy** nằm ở kế hoạch riêng. Kế hoạch này gồm bản A (chọn account, xem quota) và bản B (cảnh báo, phiên mới tự dùng API key). App native và MCP dùng lại các hàm này ở kế hoạch sau.

**Tech Stack:** Blood 0.0.25 (chỉ `std`), Claude Code 2.1.358 trở lên, `security` và `osascript` của macOS, sh cho test đầu cuối.

**Spec:** `docs/superpowers/specs/2026-12-27-claude-accounts-design.md`

## Bốn kế hoạch

| # | Phạm vi | Khi nào viết |
|---|---|---|
| **1. Core (file này)** | Mọi bản thử, account, chạy Claude, quota, cảnh báo, API key cho phiên mới | Bây giờ |
| 2. App native | `Baton.app` bằng SwiftUI/AppKit gọi lõi qua `--json`, biểu tượng thanh menu, chi phí API ước tính (spec 4.7, 4.8) | Sau bản A, bắt đầu bằng bản thử app gọi `baton` |
| 3. MCP | Profile, project, GitHub/Jira/Slack/Gmail/tùy chỉnh (spec 4.6) | Sau Task 2 và bản A |
| 4. Chuyển phiên đang chạy | Bản nháp: `2026-12-28-claude-accounts-switching-DRAFT.md` | Sau S3 và bản B |

Kế hoạch 2, 3 và 4 phụ thuộc kết quả bản thử, nên chưa viết để khỏi đoán.

## Bản phát hành

| Bản | Task | Dùng được gì | Bị chặn bởi |
|---|---|---|---|
| A | 3 đến 7 | Thêm account, chọn account, mở Claude, xem quota | S2, S4; S1 cho quota của token |
| B | 8, 9 | Cảnh báo; phiên **mới** tự dùng API key khi gần hết quota | S1 cho token |
| C | Kế hoạch 4 | Chuyển phiên **đang chạy** | S3, bản B |
| D | Kế hoạch 2 | App native | Bản A |
| E1, E2, E3 | Kế hoạch 3 | Profile với GitHub và Jira; rồi Slack, Notion, tùy chỉnh; rồi Gmail | Task 2, bản A |

**Thứ tự người dùng đã chốt (2026-12-28): A, rồi D (app native), rồi B.** Sau bản B, hỏi người dùng làm C hay E1 trước. Đề xuất D và E1, vì C rủi ro kỹ thuật cao nhất. Nói rõ khi hỏi: làm D trước C thì màn hình Phiên đang chạy chỉ để xem và nút Dùng chỉ áp dụng cho phiên mới; làm D trước E1 thì ẩn Project và Profile MCP.

Tiêu chí nghiệm thu:
- **D:** thấy account và quota trên một màn hình, đổi bằng một cú bấm.
- **E1 đến E3,** cho từng dịch vụ của bản đó: một lệnh đọc trả về đúng site hoặc hộp thư của client; đăng nhập bắt đầu từ một cú bấm; đổi Claude account xong vẫn kết nối; hai client không thấy công cụ của nhau, kiểm tra cả hai chiều.

**Sau Task 2, quyết định theo bảng:**

| Kết quả | Làm gì |
|---|---|
| S1 và S3 đạt | Theo kế hoạch |
| S1 hỏng, S1b đạt | Hỏi người dùng: đăng nhập đầy đủ mỗi account trong một `CLAUDE_CONFIG_DIR` thay cho token |
| S1 và S1b hỏng | Hỏi người dùng: chấp nhận token không có quota, hay dùng CCS cho account và chỉ làm phần MCP |
| S3 hỏi hoặc từ chối | Thu hẹp hoặc bỏ kế hoạch 4; A và B không đổi |
| M7 đạt | Kế hoạch 3 nạp profile lúc mở bằng `--mcp-config`; không đạt thì cài vào từng repo |
| M2 hoặc M3 hỏng | Hỏi người dùng trước khi viết kế hoạch 3 |

## Global Constraints

- Repo mới: `baton`, một package Blood, `namespace baton`. Không dùng package ngoài `std` trong kế hoạch này.
- Khóa Blood `0.0.25`. Hỏi người dùng trước khi cài.
- Tự động **chỉ** chuyển sang API key. Không có đường code nào tự chọn một subscription.
- Đổi account mặc định không đụng phiên đang chạy.
- Token và key không bao giờ nằm trong file, log, tham số dòng lệnh hay thông báo lỗi. Chỉ lưu 3 ký tự cuối.
- Không sửa `~/.claude/settings.json`, không đụng đăng nhập của account chính.
- Xóa khỏi môi trường của Claude: `ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN`, `CLAUDE_CODE_OAUTH_TOKEN`, rồi đặt nhiều nhất một biến.
- Từ chối mở, và nêu tên biến, khi môi trường có `ANTHROPIC_BASE_URL`, mọi `ANTHROPIC_*_BASE_URL`, `ANTHROPIC_CUSTOM_HEADERS`, hoặc mọi `CLAUDE_CODE_USE_*` đang bật: chúng có thể gửi token sang nơi khác.
- Mọi thứ phụ thuộc Claude Code (tên hook, trường JSON, bảng cờ, biến bị cấm, phiên bản đã thử) nằm trong `contract.blood`. Phiên bản Claude chưa thử: vẫn mở và chuyển tay được, tự động thì tạm dừng.
- Kiểm tra bí mật trong bộ nhớ **trước** khi ghi đè Keychain.
- Hàm trong `store.blood` không gọi nhau khi đang giữ khóa.
- Trước mỗi commit của Task 3 trở đi: `blood check && blood lint` không lỗi.
- Ngưỡng mặc định: còn `10`%. Ngưỡng tự chuyển riêng, mặc định còn `5`% và không lớn hơn ngưỡng cảnh báo. Tự chuyển mặc định **tắt**, chỉ theo khung 5 giờ, báo trước `30` giây.
- File cấu hình `~/.config/baton/config.json`, trạng thái `~/.local/state/baton/`, quyền `0600`, ghi qua `std.sys.AtomicFile`.
- Chữ hiện cho người dùng bằng tiếng Việt; code và commit bằng tiếng Anh.
- Trước khi viết Blood, nạp skill `blood`. Chữ ký `std` tra trong `~/.claude/skills/blood/std.sig`.

## Review Focus

1. Người dùng bấm Ctrl-C trong Claude: Claude xử lý, `baton run` không được chết theo (Task 6).
2. Hai phiên gọi hook cùng lúc: không mất cập nhật của phiên nào (Task 3).
3. `config.json` hỏng hoặc rỗng: báo lỗi kèm đường dẫn, không ghi đè bằng cấu hình trống (Task 3).
4. `baton run` bị tắt đột ngột: phiên chết không còn hiện là đang chạy (Task 3).
5. Người dùng chọn account trong lúc hộp thoại API key đang mở: lựa chọn của họ thắng, hết giờ không được ghi đè (Task 9).

## File Structure

| File | Trách nhiệm |
|---|---|
| `package.blood` | Tên package |
| `model.blood` | Kiểu dữ liệu và quy tắc thuần: quota, ngưỡng, account hiệu lực |
| `store.blood` | Đọc, ghi, khóa file cấu hình và trạng thái |
| `vault.blood` | Keychain, qua service `Vault` |
| `contract.blood` | Hợp đồng với Claude Code |
| `launch.blood` | Môi trường, tham số, `--settings`, phát hiện cài đặt ghi đè đăng nhập |
| `supervise.blood` | Theo dõi tiến trình `claude` |
| `hook.blood` | Xử lý status line và hook |
| `notify.blood` | Thông báo và hộp thoại macOS, qua service `Notify` |
| `auto.blood` | Chọn API key dự phòng và hỏi người dùng |
| `tools/install.sh` | Cài theo phiên bản, quay lại bản trước |
| `main.blood` | Phân tích lệnh, in kết quả |
| `*_tests.blood` | Test cạnh file tương ứng |
| `tests/e2e.sh`, `tests/bin/` | Test đầu cuối với `claude`, `security`, `osascript` giả |
| `docs/spikes.md` | Kết quả bản thử |

---

### Task 1: Cài Blood và thử phần nền

Cần người dùng có mặt: đồng ý cài, và tự nhập token. Mã thử nằm ngoài repo và bỏ sau khi xong.

**Files:**
- Create: `baton/package.blood`, `baton/docs/spikes.md`, bản sao spec và plan trong `baton/docs/superpowers/`

**Interfaces:**
- Produces: `docs/spikes.md`, bảng `| Câu hỏi | Lệnh đã chạy | Kết quả | Quyết định |`

- [ ] **Step 1: Hỏi người dùng, rồi cài Blood 0.0.25 vào `~/.blood`** bằng `tools/install/install.sh` của `anomalyco/blood` (tải về, đọc, rồi chạy). Run: `blood --version`. Expected: có `0.0.25`.
- [ ] **Step 2: Tạo repo.** `blood new baton && cd baton && git init && blood test`. Expected: test mẫu PASS. Chép spec, bản mẫu và plan vào `docs/superpowers/`.
- [ ] **Step 3: Người dùng cất token thử** ở terminal riêng: `security add-generic-password -a "$USER" -s baton-spike -w`, tương tự `baton-spike-api` cho API key.
- [ ] **Step 4: S1, token dài hạn có trả `rate_limits` không.** Viết `spike.json` có `statusLine.command` ghi stdin và `BATON_SESSION` ra file, cùng hook `SessionStart`, `UserPromptSubmit`, `Stop`, `StopFailure`, `Interrupt` ghi stdin ra file. Chạy `claude --settings spike.json` với `BATON_SESSION=s1` và token thử, gửi một câu ngắn. Expected: JSON có `rate_limits.five_hour.used_percentage` và `resets_at`.
  Nếu không có, làm **S1b**: đăng nhập một account phụ trong `CLAUDE_CONFIG_DIR` tạm và kiểm tra `rate_limits` ở đó.
- [ ] **Step 5: S2, từ chính lần chạy trên.** Ghi lại: `--settings` có thay status line của người dùng không, hook người dùng có còn chạy không, `BATON_SESSION` có tới hook không, hook nào chạy khi Claude xong lượt. Ghi thứ tự hook cho từng tình huống: bấm Esc giữa lượt, từ chối quyền, `/compact`, `/clear`, tác vụ nền kết thúc, và một hook `Stop` của người dùng chặn dừng. Chốt tín hiệu "rảnh" theo bằng chứng này. **Nếu `--settings` không gắn được: dừng, hỏi người dùng.**
- [ ] **Step 6: S3, đổi account giữa phiên.** Thoát, chạy `claude --resume <session_id>` lần lượt bằng account chính, token, API key; mỗi lần hỏi lại một chi tiết của lượt đầu. `claude --help` có `--allow-account-switch`, chỉ dùng được với `--print`, nên phiên tương tác có thể bị hỏi hoặc từ chối. Thử đủ các chiều: chính sang token, token sang token, chính sang API key, API key về chính; mỗi chiều một lần sau khi thoát thường và một lần sau SIGTERM. Ghi nguyên văn mọi câu hỏi. Thử cả khi trả lời **No** ở câu hỏi dùng API key, xem Claude dùng account nào và JSON status line có `rate_limits` không.
  Kết luận một trong ba: *im lặng* thì kế hoạch 4 làm đủ; *hỏi* thì chỉ chuyển tay; *từ chối* thì bỏ kế hoạch 4. Thử thêm resume sau lượt đầu bị lỗi và sau SIGTERM giữa lượt đầu. Hai trường hợp sau phải báo người dùng. Bản A và B không bị ảnh hưởng.
- [ ] **Step 7: S4, Blood giữ terminal.** Chương trình Blood tạm gọi `std.sys.spawn_io` với stdin, stdout, stderr `Inherit`, `own_group: false`; sau 20 giây gửi SIGTERM bằng `std.sys.Process.kill`, rồi mở lại `claude --resume`. Kiểm tra gõ phím, Ctrl-C, Ctrl-Z rồi `fg`, đổi cỡ cửa sổ, đóng cửa sổ, `kill` chính chương trình Blood, buộc dừng bằng SIGKILL, và terminal sau khi thoát hẳn. Expected: bình thường. Nếu hỏng: dùng script sh cho phần này, ghi vào `spikes.md`, và sửa Task 6 trước khi làm.
- [ ] **Step 7b: S6, ai đọc được token.** Với một mục Keychain giả `baton-dummy`, nhờ Claude chạy `security find-generic-password -s baton-dummy -w` và `env` qua công cụ Bash. Ghi lại có đọc được không. **Báo kết quả để người dùng quyết định chấp nhận hay không.**
- [ ] **Step 8: S5, server web.** Theo mục "HTTP/1.1 server" trong README của `pkg/http`, chạy server ở `127.0.0.1` trả một JSON; `curl` được. Nếu không được: hỏi người dùng trước khi viết kế hoạch 2; kế hoạch này vẫn tiếp tục.
- [ ] **Step 9: Xóa token thử** (`security delete-generic-password -s baton-spike`, và `baton-spike-api`), kiểm tra `spikes.md` không khớp `sk-ant|gh[a-z]_|github_pat_|Bearer `, rồi commit: `chore: scaffold baton and record core spikes`.

### Task 2: Thử MCP

Làm sớm vì kết quả có thể đổi thiết kế profile. Dùng `CLAUDE_CONFIG_DIR` tạm cho mọi lệnh, không đụng cấu hình thật.

**Files:**
- Modify: `baton/docs/spikes.md`

- [ ] **Step 1: M1, đăng nhập không cần Terminal.** Thêm `jira-a` (`https://mcp.atlassian.com/v2/mcp`), chạy `claude mcp login jira-a </dev/null`. Expected: trình duyệt tự mở, lệnh thoát 0 sau khi người dùng cho phép.
- [ ] **Step 2: M2, hai Jira tách nhau.** Thêm `jira-b` cùng địa chỉ, đăng nhập tài khoản khác, rồi cho Claude gọi công cụ liệt kê site của từng cái. Expected: hai kết quả khác nhau. **Nếu lẫn: dừng, hỏi người dùng.**
- [ ] **Step 3: M3, đăng nhập dùng chung giữa các repo.** Thêm `jira-a` phạm vi `local` ở repo thứ hai, không đăng nhập lại. Expected: `claude mcp list` báo đã kết nối. **Nếu phải đăng nhập lại: dừng, hỏi người dùng.**
- [ ] **Step 4: M4, đổi Claude account.** Lặp lại kiểm tra M3 khi chạy bằng token dài hạn và API key. Expected: vẫn kết nối.
- [ ] **Step 5: M5, GitHub qua `gh`.** Hỏi người dùng trước. Cài server có `headersHelper` in `{"Authorization":"Bearer <token>"}` với token lấy từ `gh auth token --hostname github.com --user <tên>`. Thử thêm `https://copilot-api.<tên>.ghe.com/mcp`. Expected: kết nối được, và `.claude.json` tạm không chứa token. Thử thêm ở repo chưa được tin cậy, và ở repo con của thư mục đã tin cậy: `headersHelper` chỉ chạy khi đúng thư mục đó được tin cậy.
- [ ] **Step 6: M6, Slack** với `--client-id 1601185624273.8899143856786 --callback-port 3118`. Expected: đăng nhập xong và gọi được một công cụ đọc, hoặc ghi "admin chặn".
- [ ] **Step 6b: M7, nạp profile lúc mở.** Đưa cả bộ MCP qua `--mcp-config` kèm `--strict-mcp-config`, xem đăng nhập OAuth, `headersHelper` và `--resume` có chạy cùng nhau không; MCP dùng chung phải tự thêm vào vì chế độ strict bỏ qua cấu hình chung. Nếu được, kế hoạch 3 không phải cài vào từng repo và cách ly client chắc hơn.
- [ ] **Step 6c: M8, Jira bằng API token** từ một mục Keychain thử qua `headersHelper`. Hỏng thì chỉ hỗ trợ OAuth.
- [ ] **Step 6d: M9, MCP tùy chỉnh.** Chạy một server stdio qua script bọc nạp một biến bí mật giả. Expected: server nhận được biến, cấu hình không chứa giá trị.
- [ ] **Step 6e: M10, Gmail** với OAuth client của người dùng: hai hộp thư, liệt kê nhãn từng hộp. Được hoãn đến trước bản E3; nếu hoãn, ghi rõ trong `spikes.md`.
- [ ] **Step 7:** `claude mcp logout` từng server, xóa thư mục cấu hình tạm, commit: `docs: record MCP spikes`. Báo kết quả cho người dùng.

### Task 3: Kiểu dữ liệu và lưu trữ

**Files:**
- Create: `model.blood`, `store.blood`
- Test: `model_tests.blood`, `store_tests.blood`

**Interfaces:**
- Produces (`model.blood`, tất cả `pub`, `@derive(std.Json, Eq)`):
  - `struct Account { id: str, name: str, kind: str, created_ms: i64, tail: str, proven: bool = false, error: str = "" }`, `kind` là `"login"`, `"token"` hoặc `"api_key"`
  - `struct Config { version: u64 = 1, active: str, backup_key: str = "", threshold_left: u64 = 10, auto_left: u64 = 5, auto_switch: bool = false, choice_rev: u64 = 0, accepted_claude: Vec<str> = [], accounts: Vec<Account> }`; `choice_rev` tăng mỗi khi người dùng chọn account hoặc đổi tự chuyển
  - `struct Window { left: u64, resets_at: i64 }` (giây Unix); `struct Quota { five_hour: Option<Window>, seven_day: Option<Window>, updated_ms: i64 }`
  - `struct Override { from: str, to: str, until: i64 }`
  - `struct Session { version: u64 = 1, id: str, pid: u64, cwd: str, account: str, claude_id: str = "", busy: bool = false, idle_since_ms: i64 = 0, saw_limits: bool = false, last_hook_ms: i64 = 0, claude_version: str = "", return_to: str = "", return_at: i64 = 0 }`
  - `struct Event { at_ms: i64, kind: str, session: str = "", from: str = "", to: str = "", cause: str = "", result: str = "" }`, `kind` là `"use"`, `"switch"`, `"error"`; `cause` là `"user"` hoặc `"auto"`
  - `fn Config.initial() -> Config`: một account `{ id: "main", name: "Account chính", kind: "login" }` đang dùng
  - `fn Quota.live(q: Quota, now_s: i64) -> Quota`, `fn days_left(a: Account, now_ms: i64) -> Option<i64>` (chỉ `"token"`, hạn 365 ngày)
  - `fn effective_account(c: Config, all: Vec<Override>, now_s: i64) -> str`: chỉ theo override khi `auto_switch` bật, còn hạn, và đích tồn tại với `kind == "api_key"`
- Quy tắc phiên bản: thêm trường nào vào `Config` thì tăng `version`. Lần ghi đầu của bản mới lưu bản cũ thành `config.v<N>.json`. File trạng thái phiên bản lạ thì bỏ qua như không có.
- Produces (`store.blood`, mọi hàm `needs { std.sys.Fs, std.sys.Env, std.sys.Clock } fails { StoreError }`):
  - `enum StoreError { Corrupt { path: str }, TooNew { path: str, found: u64 }, Busy { path: str }, Io { path: str } }`
  - `load_config() -> Config`, `update_config<E>(f: (mut Config) -> () fails E) fails { StoreError, E }`: `f` lỗi thì không ghi
  - `load_sessions() -> Vec<Session>`, `update_session(id: str, f: (mut Session) -> ()) -> Option<Session>` (`.None` khi không có phiên, và không tạo mới), `put_session(s: Session)`, `remove_session(id: str)`, `prune_sessions(alive: (u64) -> bool)`
  - `load_quota(account: str) -> Option<Quota>`, `save_quota(account: str, q: Quota)`
  - `load_overrides() -> Vec<Override>`, `put_override(o: Override)` (mỗi `from` một bản), `clear_overrides()`
  - `decline(account: str, resets_at: i64)`, `is_declined(account: str, resets_at: i64) -> bool`
  - `first_alert(account: str, window: str, resets_at: i64) -> bool`: `true` đúng một lần cho mỗi bộ ba
  - `log_event(e: Event)`, `events(limit: u64) -> Vec<Event>`, mới nhất trước

- [ ] **Step 1: Viết test cho model**

```blood
test "a window past its reset is dropped" {
    let q = Quota { five_hour: .Some(Window { left: 8, resets_at: 100 }), seven_day: .Some(Window { left: 59, resets_at: 900 }), updated_ms: 0 }
    let live = Quota.live(q, 100)
    assert live.five_hour.is_none()
    assert live.seven_day.is_some()
}

test "an override needs auto switch, time left and an api key" {
    let main = Account { id: "main", name: "main", kind: "login", created_ms: 0, tail: "" }
    let c = Config { active: "main", auto_switch: true, accounts: [main, Account { id: "key", kind: "api_key", ..main }, Account { id: "sub", kind: "token", ..main }] }
    let o = [Override { from: "main", to: "key", until: 100 }]
    assert effective_account(c, o, 99) == "key"
    assert effective_account(c, o, 100) == "main"
    assert effective_account(Config { auto_switch: false, ..c }, o, 99) == "main"
    assert effective_account(c, [Override { from: "main", to: "sub", until: 100 }], 99) == "main"
    assert effective_account(c, [Override { from: "main", to: "gone", until: 100 }], 99) == "main"
}

test "only tokens expire, one year after creation" {
    let day: i64 = 86_400_000
    let a = Account { id: "a", name: "a", kind: "token", created_ms: 0, tail: "7Qx" }
    assert days_left(a, 353 * day) == .Some(12)
    assert days_left(Account { kind: "api_key", ..a }, 0).is_none()
}
```

- [ ] **Step 2: Viết test cho store** với `std.sys.MemFs` và `std.sys.Env.Fixed` (`HOME=/h`). Tên và khẳng định:
  - `"a missing config is the initial config"`: `load_config()? == Config.initial()`
  - `"a corrupt config is reported and kept"`: ghi `"{"` vào `/h/.config/baton/config.json`; `load_config()` và `update_config` đều lỗi `Corrupt` với đúng đường dẫn; nội dung file vẫn là `"{"`. Lặp lại với file rỗng.
  - `"unknown fields survive reading"`: JSON có thêm `"future": 1` vẫn đọc được; JSON thiếu `threshold_left` nhận giá trị `10` (kiểm tra `@std.Json(default)`)
  - `"dead sessions are pruned"`: hai phiên pid 1 và 2, `prune_sessions({ p => p == 2 })` còn đúng phiên pid 2
  - `"an alert fires once per reset"`: `first_alert("a", "5h", 100)` là `true` rồi `false`; với `200` là `true`
  - `"a newer config is readable but never written"`: `version: 2` thì `load_config` đọc được, `update_config` lỗi `TooNew`, file không đổi
  - `"a failing update writes nothing"`; `"updating a missing session returns none and creates nothing"`
  - `"a corrupt quota file is treated as absent"`
- [ ] **Step 3: Chạy.** Run: `blood test model_tests.blood store_tests.blood`. Expected: FAIL vì chưa có định nghĩa.
- [ ] **Step 4: Viết `model.blood` và `store.blood`.** Mọi hàm đọc-sửa-ghi giữ khóa `std.sys.Fs.lock_path_within` trên `~/.local/state/baton/lock`, chờ tối đa 1 giây rồi lỗi `Busy`. Ghi bằng `std.sys.AtomicFile.create(path, 0o600)` rồi `commit`; thư mục tạo với `0o700`. Lịch sử là `history.jsonl`, giữ 500 dòng cuối.
- [ ] **Step 5: Chạy lại.** Expected: PASS. Test `"state files are private"`: trên thư mục tạm, file `0600` và thư mục `0700`.
- [ ] **Step 6: Thêm test khóa thật** `"parallel updates are all kept"` trên `std.r#test.TempDir`: 20 tác vụ song song, mỗi tác vụ gọi `update_config` thêm một account; cuối cùng `accounts.len() == 21`. Run: `blood test store_tests.blood`. Expected: PASS.
- [ ] **Step 7: Commit** `feat: add account model and locked store`

### Task 4: Keychain và lệnh account

**Files:**
- Create: `vault.blood`, `main.blood`, `tests/bin/security`
- Test: `vault_tests.blood`, `main_tests.blood`

**Interfaces:**
- Consumes: Task 3
- Produces:
  - `service Vault { fn write(id: str, secret: str) fails { VaultError }; fn read(id: str) -> str fails { VaultError }; fn remove(id: str) fails { VaultError } }`
  - `enum VaultError { Missing { id: str }, Denied { id: str }, WrongKind { expected: str }, BadCharacters }`; không biến thể nào chứa giá trị bí mật
  - `layer Vault.Keychain`, `layer Vault.Memory(items: Vec<(str, str)>)` cho test
  - `fn check_secret(kind: str, secret: str) -> str fails { VaultError }`: trả 3 ký tự cuối
  - `fn add_account(name: str, kind: str, now_ms: i64) -> Account`, `remove_account(id: str)`, `rename_account(id: str, name: str)`, `use_account(id: str)`, `find_account(c: Config, key: str) -> Account` (khớp id hoặc tên), lỗi `AccountError { NotFound, NameTaken, InUse, IsMain }`

- [ ] **Step 1: Viết test**

```blood
test "a secret is checked against its kind and only its tail is kept" {
    assert check_secret("token", "sk-ant-oat01-abc7Qx")? == "7Qx"
    assert (try check_secret("token", "sk-ant-api03-abc9fK")).is_err()
    assert (try check_secret("api_key", "sk-ant-oat01-abc7Qx")).is_err()
    assert (try check_secret("token", "sk-ant-oat01-a\"b")).is_err()
}
```

  Và, với `Vault.Memory`: `"the first api key becomes the backup"` (`backup_key` bằng id mới); `"removing the backup key turns auto switch off"` (`backup_key == ""`, `auto_switch == false`); `"the active account cannot be removed"` (`InUse`); `"the main account cannot be removed"` (`IsMain`); `"a duplicate name is refused"` (`NameTaken`); `"a rejected secret leaves no account and no keychain item"`; `"a rejected replacement keeps the old secret"`; `"a replaced secret must be proven again"` (`proven == false`, `error == ""`).
- [ ] **Step 2: Chạy.** Run: `blood test vault_tests.blood main_tests.blood`. Expected: FAIL.
- [ ] **Step 3: Viết `vault.blood`.**
  - Hỏi bí mật bằng `std.sys.Tty.prompt_no_echo`, `check_secret` xong mới gọi `Vault.write`.
  - `write`: chạy `security -i`, gửi lệnh `add-generic-password -U` qua stdin, không qua tham số. App ở kế hoạch 2 dùng lại hàm này.
  - `read`: `security find-generic-password -a $USER -s baton-<id> -w`, mã thoát 44 là `Missing`, khác 0 là `Denied`.
  - `check_secret`: tiền tố `sk-ant-oat` cho token, `sk-ant-api` cho API key; chỉ nhận `A-Z a-z 0-9 _ -`, nên an toàn khi đưa vào `security -i`.
- [ ] **Step 4: Viết các hàm account và lệnh** trong `main.blood` bằng `cli.Command`:

  | Lệnh | Kết quả |
  |---|---|
  | `baton account add TÊN --token` hoặc `--api-key` | Hỏi token, in `Đã thêm TÊN (…7Qx)`. `--created YYYY-MM-DD` cho token tạo từ trước, mặc định hôm nay |
  | `baton account list` | Một dòng mỗi account, `*` ở account đang dùng, kèm quota còn lại, giờ cập nhật, số ngày còn lại của token; từ 30 ngày trở xuống thêm `nên tạo lại` |
  | `baton account token TÊN` | Thay token hoặc key, đặt lại ngày tạo |
  | `baton account rename CŨ MỚI`, `baton account remove TÊN` | Lỗi thì thoát 1, in lý do |
  | `baton use TÊN` | `Đang dùng TÊN. Phiên đang chạy giữ account cũ.` |

- [ ] **Step 5: Chạy lại.** Expected: PASS.
- [ ] **Step 6: Commit** `feat: manage accounts with secrets in keychain`

### Task 5: Chuẩn bị lần chạy Claude

**Files:**
- Create: `contract.blood`, `launch.blood`
- Test: `launch_tests.blood`

**Interfaces:**
- Consumes: `Account`, `Session`
- Produces:
  - `fn child_env(base: std.sys.EnvMap, a: Account, secret: str, s: Session) -> std.sys.EnvMap fails { std.Malformed }`
  - `fn env_list(e: std.sys.EnvMap) -> Vec<str>`: dạng `K=V` cho `std.sys.Command.env`
  - `fn refused_env(base: std.sys.EnvMap) -> Option<str>`: tên biến đầu tiên bị cấm
  - `fn settings_json(self_path: str) -> str`
  - `fn credential_override(paths: Vec<str>) -> Option<str>`: `<file>: <khóa>`, không kèm giá trị
  - `struct LaunchPlan { user: Vec<str>, injected: Vec<str>, settings: str }`, `fn first_args(l: LaunchPlan) -> Vec<str>`: `--settings`, rồi `injected`, rồi `user`. `injected` không rỗng thì phải kết thúc bằng cờ không nhận giá trị, để câu hỏi của người dùng không bị đọc thành file cấu hình. `injected` để trống ở kế hoạch này; kế hoạch 3 đưa `--mcp-config` vào đây
  - `contract.blood`: `TESTED_CLAUDE = "2.1.358"`, tên hook, `SUBCOMMANDS` (mọi lệnh con và bí danh trong mục Commands của `claude --help`), `fn is_refused_var(name: str, value: str) -> bool`
  - `fn is_print(user: Vec<str>) -> bool`, `fn has_settings_flag(user: Vec<str>) -> bool`

- [ ] **Step 1: Viết test**

```blood
test "exactly one credential reaches claude" {
    let base = std.sys.EnvMap.from([("ANTHROPIC_API_KEY", "x"), ("ANTHROPIC_AUTH_TOKEN", "y"), ("CLAUDE_CODE_OAUTH_TOKEN", "z"), ("PATH", "/bin")])?
    let a = Account { id: "a", name: "a", kind: "token", created_ms: 0, tail: "" }
    let s = Session { id: "s1", pid: 1, cwd: "/", account: "a" }
    let e = child_env(base, a, "tok", s)?
    assert e.get("CLAUDE_CODE_OAUTH_TOKEN") == .Some("tok")
    assert e.get("ANTHROPIC_API_KEY").is_none()
    assert e.get("ANTHROPIC_AUTH_TOKEN").is_none()
    assert e.get("BATON_SESSION") == .Some("s1")
    assert e.get("BATON_ACCOUNT") == .Some("a")
    assert env_list(e).contains("PATH=/bin")
}
```

  Thêm: `"the main account sets no credential"`; `"an api key account sets only ANTHROPIC_API_KEY"`; `"each endpoint and provider variable is refused by name"` (theo Global Constraints, gồm một biến `CLAUDE_CODE_USE_*` chưa từng biết; giá trị `0` và trống được cho qua); `"a credential in settings is reported by file and key"` với `MemFs`: `apiKeyHelper`, và trong `env` là ba biến đăng nhập cùng các biến bị cấm; `"the report never contains the value"`; `"a quote in the binary path is escaped"`; `"print mode is detected"`.
- [ ] **Step 2: Chạy.** Run: `blood test launch_tests.blood`. Expected: FAIL.
- [ ] **Step 3: Viết `launch.blood`.**
  - `settings_json`: `statusLine` gọi `'<self>' hook statusline`; `SessionStart` gọi `hook start`, `UserPromptSubmit` gọi `hook busy`, `Stop` gọi `hook idle`, `StopFailure` gọi `hook failed`, `Interrupt` gọi `hook interrupted`. Nếu người dùng đặt `disableAllHooks`, không ghi đè: báo `Không theo dõi được quota vì hook đang tắt` rồi vẫn mở. Tên hook theo `docs/spikes.md` nếu khác.
  - `credential_override` nhận `settings.json` trong `$CLAUDE_CONFIG_DIR`, hoặc `~/.claude` khi biến đó trống, rồi `.claude/settings.json` và `.claude/settings.local.json` ở thư mục hiện tại và gốc repo git.
- [ ] **Step 4: Chạy lại.** Expected: PASS.
- [ ] **Step 5: Commit** `feat: prepare claude environment and settings`

### Task 6: `baton run`

**Files:**
- Create: `supervise.blood`, `tests/bin/claude`, `tests/e2e.sh`
- Modify: `main.blood`
- Test: `tests/e2e.sh`

**Interfaces:**
- Consumes: Task 3, 4, 5
- Produces: `fn run(args: Vec<str>) -> u8`: mã thoát của Claude, hoặc `128 + n` khi chết vì tín hiệu `n`

- [ ] **Step 1: Viết `claude` giả.** `tests/bin/claude` (sh) ghi `cred=<tên biến hoặc none> args=<tham số>` vào `$FAKE_LOG`, chờ file `$FAKE_EXIT` rồi thoát với mã trong đó. SIGTERM: thoát 143. SIGINT: ghi `int` rồi chạy tiếp. `security` và `osascript` giả ghi mọi tham số nhận được vào `$ARGV_LOG`.
- [ ] **Step 2: Viết `tests/e2e.sh`.** Dòng đầu `blood build -o bin/baton || exit 1`, sau đó luôn gọi `$ROOT/bin/baton` bằng đường dẫn tuyệt đối. Dùng `HOME` tạm, `umask 000`, `PATH=tests/bin:$PATH`, chạy `baton` trong pty bằng `script -q /dev/null`. Mọi token giả chứa chuỗi `CANARY`. Các ca:
  1. Account token: `cred=CLAUDE_CODE_OAUTH_TOKEN`; mã thoát 7 được trả nguyên.
  2. SIGINT cho cả nhóm tiến trình: log có `int`, `baton` còn sống.
  3. SIGTERM cho riêng `baton`: `claude` giả cũng dừng, mã thoát 143, không còn file phiên.
  4. `settings.json` có `apiKeyHelper`, hoặc môi trường có `ANTHROPIC_BASE_URL`, hoặc người dùng truyền `--settings`: thoát 1, nêu đúng nguyên nhân, `claude` không được gọi.
  5. Token không còn trong Keychain: thoát 1, in `Không tìm thấy token của <tên>. Thêm lại bằng: baton account token <tên>`.
  6. Kiểm tra chung, chạy sau mọi ca: `CANARY` không có trong stdout, stderr, `$ARGV_LOG`, `.config`, `.local`; `~/.claude/settings.json` có mã băm không đổi; file `0600`, thư mục `0700`.
- [ ] **Step 3: Chạy.** Run: `sh tests/e2e.sh`. Expected: FAIL.
- [ ] **Step 4: Viết `run`.**
  - `prune_sessions`, kiểm tra `refused_env`, `credential_override`, `has_settings_flag`; chọn account bằng `effective_account`; in một dòng `Account: <tên>` ra stderr.
  - `std.sys.spawn_io`, cả ba luồng `Inherit`, `own_group: false`. Lặp `wait_within` 500 ms.
  - `std.sys.Signals`: SIGINT thì bỏ qua; SIGTERM, SIGHUP, SIGQUIT thì chuyển cho Claude, chờ 5 giây, dọn phiên, thoát `128 + n`.
  - Lưu chế độ terminal lúc đầu và khôi phục khi thoát.
- [ ] **Step 5: Chạy lại.** Expected: `6 passed`.
- [ ] **Step 6: Commit** `feat: run claude under the chosen account`

### Task 7: Hook, quota, và bản A

**Files:**
- Create: `hook.blood`, `tools/install.sh`, `README.md`
- Modify: `main.blood`, `tests/e2e.sh`
- Test: `hook_tests.blood`

**Interfaces:**
- Consumes: Task 3
- Produces:
  - `fn parse_quota(input: str, now_ms: i64) -> Option<Quota>`
  - `struct HookFrom { session: str, account: str }`, đọc từ `BATON_SESSION`, `BATON_ACCOUNT`
  - `fn on_statusline(h: HookFrom, input: str, now_ms: i64) -> Option<Quota>`, `on_start`, `on_busy`, `on_idle`, `on_failed`, `on_interrupted` cùng dạng `(h: HookFrom, input: str, now_ms: i64)`

- [ ] **Step 1: Viết test**

```blood
test "used percentage becomes what is left" {
    let q = parse_quota(r#"{"session_id":"c","rate_limits":{"five_hour":{"used_percentage":91.6,"resets_at":100}}}"#, 5)
    let .Some(got) = q else { assert false; return }
    assert got.five_hour == .Some(Window { left: 8, resets_at: 100 })
    assert got.seven_day.is_none()
}

test "no rate limits means no quota, not zero" {
    assert parse_quota(r#"{"session_id":"c"}"#, 5).is_none()
    assert parse_quota("not json", 5).is_none()
}
```

  Thêm:
  - `"usage above 100 leaves zero"`; `"input without rate limits keeps the last quota"`; `"an unknown session is ignored"`
  - `"a new claude session id replaces the old one"` (sau `/clear` và `/resume`)
  - `"the claude version is recorded"`: từ trường `version` của status line; vắng thì để trống và coi như chưa thử
  - `"an interrupted turn is idle and proves nothing"`
  - `"a finished turn proves the account"`; `"a failed turn is idle, records an error and proves nothing"`; `"a rate limit failure is not an account error"`; `"a good turn clears the error"`
  - `"an api key session that shows rate limits is not proven"`: người dùng đã từ chối key và Claude dùng account chính; đặt `error`
- [ ] **Step 2: Chạy.** Run: `blood test hook_tests.blood`. Expected: FAIL.
- [ ] **Step 3: Viết `hook.blood`.** `left` là 100 trừ phần đã dùng làm tròn, kẹp trong 0..100. Quota lưu theo `BATON_ACCOUNT`. `on_idle`, `on_failed`, `on_interrupted` đều đặt `busy = false` và `idle_since_ms`; chỉ `on_idle` đặt `proven`. `baton hook ...` **luôn thoát 0** và chờ khóa tối đa 1 giây. `hook statusline` chạy `statusLine.command` của người dùng bằng `sh -c` với đúng stdin gốc, in lại stdout, giới hạn 5 giây.
- [ ] **Step 4: Thêm `baton shell-init`.** In hàm zsh để người dùng **tự** thêm vào `~/.zshrc`. Tham số đầu nằm trong `SUBCOMMANDS` thì gọi `command claude "$@"`; **mọi trường hợp khác**, kể cả `claude "sửa lỗi này"`, gọi `baton run "$@"`. Không tìm thấy `baton` thì in `Chưa có baton. Dùng tạm: command claude` và trả về 1. `baton` không tự sửa `.zshrc`.
- [ ] **Step 5: Thêm ca e2e 7 và 8.** (7) Status line của người dùng in `HELLO`: kết quả đúng `HELLO`, kể cả khi thư mục trạng thái không ghi được. (8) `baton account list` hiện `còn 8%` và giờ cập nhật; account có `error` hiện `cần kiểm tra`.
- [ ] **Step 6: Chạy.** Run: `blood test && blood check && blood lint && blood build -o bin/baton && sh tests/e2e.sh`. Expected: `8 passed`.
- [ ] **Step 7: Cài đặt và gỡ.** `tools/install.sh`: chép vào `~/.local/share/baton/versions/<phiên bản>/baton`, đổi symlink `~/.local/bin/baton` bằng một lần rename, giữ bản trước để quay lại. Hook của phiên đang chạy dùng đường dẫn có phiên bản. `baton rollback`: trỏ về bản trước, và khôi phục `config.v<N>.json` nếu cấu hình hiện tại mới hơn bản đó đọc được. `baton uninstall`: từ chối khi còn phiên chạy, hỏi riêng trước khi xóa Keychain và cấu hình, nhắc bỏ hàm trong `.zshrc`. `baton doctor`: phiên bản Claude so với `TESTED_CLAUDE`, hook có bị tắt không, lần hook gần nhất, Keychain đọc được không. Thêm ca e2e 9: cài bản mới khi phiên cũ đang chạy, hook của phiên cũ vẫn chạy; `baton rollback` với cấu hình `version: 2` giả thì `baton use` chạy lại được. Ca e2e 10: hàm trong zsh, `claude "hello"` và `claude -c` đi qua `baton`, `claude mcp list` thì không. `baton doctor --accept-claude`: chấp nhận phiên bản Claude hiện tại sau khi đã thấy đủ hook bắt đầu, bận, rảnh và `rate_limits`; lưu vào `accepted_claude`.
- [ ] **Step 8: Chạy `sh tests/e2e.sh`.** Expected: `10 passed`. Viết `README.md` bằng tiếng Việt: cài, thêm account, dùng, quay lại bản cũ, gỡ, giới hạn (spec mục 5). Commit `feat: record quota from claude hooks and add installer`.
- [ ] **Step 9: Dùng thử bản A năm ngày làm việc.** Trước đó, kiểm tra bằng account thật: `/status` đúng account, quota lệch `/usage` không quá 2 điểm, MCP có sẵn vẫn chạy bằng token và API key.

  | Kết quả | Điều kiện |
  |---|---|
  | **Đi tiếp** | Người dùng xác nhận ít nhất 8 trên 10 phiên mở qua `baton`; không lần nào nhầm account, lộ bí mật hay hỏng terminal; đã đổi account ít nhất 2 lần |
  | **Thêm 5 ngày, một lần** | Mọi thứ đạt nhưng chưa đủ 2 lần đổi. Lặp lại thì hỏi có nên bỏ bản B và làm E1 không |
  | **Dừng và hỏi** | Lộ bí mật, tính tiền nhầm account, Blood gây lỗi không sửa được, hoặc người dùng quay về `claude` hay `ccs` |

### Task 8: Cảnh báo (bản B)

**Files:**
- Create: `notify.blood`
- Modify: `hook.blood`, `main.blood`
- Test: `notify_tests.blood`

**Interfaces:**
- Consumes: Task 3, 7
- Produces: `service Notify { fn send(title: str, body: str) }`, `layer Notify.Mac`, `layer Notify.Capture`; `fn warn_low(account: Account, q: Quota, now_ms: i64)`, được `hook statusline` gọi sau khi lưu

- [ ] **Step 1: Viết test** với `Notify.Capture`: `"ten percent left warns once"` (`left: 10` gửi `Account chính sắp hết quota` / `Còn 10% trong 5 giờ, reset lúc HH:MM.`, lần hai không gửi, `left: 11` không gửi); `"each window warns on its own"`; `"a new reset warns again"`.
- [ ] **Step 2: Chạy.** Run: `blood test notify_tests.blood`. Expected: FAIL.
- [ ] **Step 3: Viết.** `osascript` với `on run argv`, nội dung là tham số, không ghép vào script. Lỗi gửi thì bỏ qua. Nội dung thêm dòng `Xem các account: baton account list`; không gợi ý một subscription cụ thể. Thêm `baton warn-at N` (`threshold_left`, 1 đến 50, không nhỏ hơn `auto_left`).
- [ ] **Step 4: Chạy lại.** Expected: PASS. Commit `feat: warn when quota runs low`

### Task 9: Phiên mới tự dùng API key

Không phụ thuộc S3: chỉ quyết định account cho phiên **mở sau đó**.

**Files:**
- Create: `auto.blood`
- Modify: `hook.blood`, `notify.blood`, `main.blood`, `tests/e2e.sh`
- Test: `auto_tests.blood`

**Interfaces:**
- Consumes: Task 3, 7, 8
- Produces:
  - `Notify` thêm `fn ask(title: str, body: str, ok: str, seconds: u64) -> Answer` (`ok` là chữ trên nút đồng ý), `enum Answer { Now, Cancel, TimedOut }`
  - `fn set_auto(on: bool, at: Option<u64>) fails { AutoError }`, `enum AutoError { NoBackup, NotProven { name: str }, AboveWarning }`
  - `fn fallback_target(c: Config, a: Account, q: Quota, claude_version: str, now_s: i64) -> Option<Override>`: hàm thuần, là nơi **duy nhất** chọn đích tự động
  - `fn offer_new_sessions(o: Override)`: hỏi một lần mỗi lần reset (khóa `first_alert(o.from, "offer", o.until)`); đồng ý hoặc hết giờ thì `put_override`, nhưng chỉ khi `choice_rev` vẫn như lúc hỏi, kiểm tra trong cùng khóa

- [ ] **Step 1: Viết test**
  - `"the fallback is the backup key for the five hour window only"`; `"the fallback is never a subscription"`, kể cả khi `backup_key` bị sửa tay
  - `"raising the warning threshold does not start spending earlier"`: `threshold_left: 30`, `auto_left: 5`, còn 20 thì `.None`
  - `"no fallback when off, on an api key, unproven, or on an untested claude version"`
  - `"no fallback for an account that is not the active one"`; `"an accepted claude version is allowed"`
  - `"choosing an account while the offer is open wins"`
  - `"a session opened on the fallback key is reminded once after reset"`
  - `"the offer is made once per reset"`; `"cancel declines until reset"`
  - `"turning auto off clears overrides"`; `"choosing an account clears overrides"`: sau `use_account("main")`, `effective_account` là `main`
- [ ] **Step 2: Chạy.** Run: `blood test auto_tests.blood`. Expected: FAIL.
- [ ] **Step 3: Viết.** Hook gọi `offer_new_sessions` ở tiến trình tách riêng để không làm chậm Claude. Hộp thoại: `Dùng <key> cho phiên mới?` / `<account> còn N%. Phiên mới sẽ tính tiền API đến HH:MM. Phiên đang chạy không đổi.`, nút `Hủy` (mặc định) và `Đồng ý`, tự đóng sau 30 giây và coi như đồng ý vì người dùng đã bật tự chuyển. Phiên mở nhờ override lưu `return_to` và `return_at`; qua giờ đó `baton run` xóa hai trường trong khóa rồi báo một lần: `Quota của <account> đã reset` / `Phiên này vẫn tính tiền API. Mở phiên mới để dùng lại <account>.` Phiên bản Claude chưa thử thì báo một lần `Tự chuyển đang tạm dừng. Chạy: baton doctor`.
- [ ] **Step 4: Thêm `baton auto on [--at N]` và `baton auto off`.** `on` in cảnh báo tốn tiền và nhắc đặt trần chi tiêu trong Claude Console. `NotProven` in `Mở Claude bằng <tên> một lần trước: baton use <tên> && baton run`. `baton run` in `Tạm dùng <key> đến HH:MM` khi có override.
- [ ] **Step 5: Thêm ca e2e.** `osascript` giả trả lời theo `$FAKE_ANSWER`, sau `$FAKE_DELAY` giây. (11) Hết giờ: phiên mới dùng `ANTHROPIC_API_KEY`, phiên đang chạy không mở lại. (12) `Hủy`: phiên mới vẫn dùng account cũ. (13) `baton use main` khi hộp thoại đang mở: hết giờ không ghi override. (14) `return_at` đã qua: đúng một thông báo.
- [ ] **Step 6: Chạy.** Run: `blood test && blood check && blood lint && sh tests/e2e.sh`. Expected: `14 passed`. Cập nhật `README.md`. Commit `feat: use an api key for new sessions when quota runs out`.
- [ ] **Step 7: Nghiệm thu bản B bằng account thật.** Cài bản mới. Tạm đặt `baton warn-at 50` và `baton auto on --at 50` khi quota còn dưới mức đó. Thấy cảnh báo; bấm `Hủy` thì phiên mới vẫn dùng subscription; đồng ý ở lần sau thì `/status` của phiên mới là API key; `baton auto off` thì trở lại ngay. Đặt lại ngưỡng cũ.
- [ ] **Step 8:** Hỏi người dùng làm tiếp D và E1, hay C.
