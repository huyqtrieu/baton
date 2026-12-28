# Chuyển phiên đang chạy (bản C): BẢN NHÁP, chưa được thực hiện

Phải viết lại trước khi làm. Kết quả S3 đã có trong [spikes.md](../spikes.md) và đạt mức *im lặng*. Bản B (cảnh báo, API key cho phiên mới) đã xây. Số task và số ca e2e bên dưới là của kế hoạch cũ; các file `.blood` nay nằm trong `core/src/`, test đầu cuối trong `core/tests/e2e/`.

## Phải giải quyết khi viết lại (từ hai vòng soát)

1. **Đồng ý riêng.** Chuyển phiên đang chạy cần công tắc riêng `auto_running` (`baton auto on --running`). Người đã bật tự chuyển ở bản B không bị tự động áp dụng.
2. **Chỉ chuyển phiên có hook hoạt động:** `started_generation == generation`. Không thì từ chối, kể cả `--now`. `--bare` và `--safe-mode` tắt hook nên bị chặn. Quy tắc "quay về account cũ" chỉ áp dụng ngay sau một lần chuyển.
3. **Không mất cuộc trò chuyện.** Có câu hỏi đầu tiên (`UserPromptSubmit`) là đã phải resume theo id, kể cả khi lượt đó lỗi hoặc bị bấm Esc. `fresh` chỉ khi `SessionStart` báo `source == "clear"`; `/resume` trong phiên không phải `fresh`.
4. **Hộp thoại không chặn.** Cần `ask_start`, `ask_poll`, `ask_close` để đóng khi người dùng gửi câu mới và để `baton run` vẫn nhận tín hiệu.
5. **Một câu hỏi cho mỗi account.** Bản ghi `Offer` dùng chung có khóa; Hủy thắng hết giờ; kiểm tra lại trong cùng khóa tăng `generation`.
6. **Hook đến muộn** từ tiến trình cũ phải bị bỏ qua bằng `BATON_GENERATION`.
7. Thêm vào `Session`: `generation`, `started_generation`, `resume_from`, `pending`, `switch_state`, `ask_deadline_ms`, `last_error`; thêm kiểu `Switch`. `return_at` dùng lại của Task 9.
8. S3 phải thử cả resume sau lượt đầu bị lỗi và sau SIGTERM giữa lượt đầu.


### Task 10: Chuyển phiên đang chạy

Chỉ làm khi S3 là *im lặng* hoặc *hỏi*.

**Files:**
- Create: `resume.blood`
- Modify: `supervise.blood`, `main.blood`, `tests/bin/claude`, `tests/e2e.sh`
- Test: `resume_tests.blood`, `supervise_tests.blood`

**Interfaces:**
- Consumes: Task 3 đến 7
- Produces:
  - `enum ResumeFrom { Id { id: str }, Original, Fresh }`, `fn resume_from(s: Session) -> ResumeFrom`
  - `@derive(Eq) enum ResumeArgs { Ready { args: Vec<str> }, Blocked { flag: str } }`, `fn resume_args(l: LaunchPlan, from: ResumeFrom) -> ResumeArgs`
  - `@derive(Eq) enum Step { Keep, Drop, Ask, Restart { to: str } }`, `fn next_step(s: Session, c: Config, declined: bool, now_ms: i64) -> Step`
  - `fn request_switch(session: str, to: str, force: bool)` (`auto: false`, `until: 0`; `force` đặt `busy = false`), `fn cancel_switch(session: str)`

- [ ] **Step 1: Viết test cho tham số**

```blood
fn plan_of(user: Vec<str>) -> LaunchPlan { LaunchPlan { user, injected: ["--strict-mcp-config"], settings: "{}" } }

test "a resumed session keeps every restriction and drops the prompt" {
    let l = plan_of(["fix the bug", "--continue", "--dangerously-skip-permissions", "--disallowedTools", "Bash(git push *)", "Write", "--model=opus"])
    assert resume_args(l, .Id { id: "id9" }) == .Ready { args: ["--settings", "{}", "--strict-mcp-config", "--resume", "id9", "--dangerously-skip-permissions", "--disallowedTools", "Bash(git push *)", "Write", "--model=opus"] }
}

test "the original choice is kept before the first turn and dropped after a clear" {
    let l = plan_of(["--resume", "old", "hello"])
    assert resume_args(l, .Original) == .Ready { args: ["--settings", "{}", "--strict-mcp-config", "--resume", "old"] }
    assert resume_args(l, .Fresh) == .Ready { args: ["--settings", "{}", "--strict-mcp-config"] }
}

test "unknown and session creating flags block the switch" {
    assert resume_args(plan_of(["--brand-new"]), .Fresh) == .Blocked { flag: "--brand-new" }
    assert resume_args(plan_of(["--worktree", "fix"]), .Id { id: "id9" }) == .Blocked { flag: "--worktree" }
}
```

- [ ] **Step 2: Viết test cho quyết định:** `"a manual switch waits only for the turn"`; `"a busy session is kept"`; `"no pending keeps"`; `"a target that no longer exists is dropped"`.
- [ ] **Step 3: Thêm ca e2e.** `claude` giả gọi `hook start` khi mở, trừ khi `FAKE_REFUSE` được đặt; `FAKE_REFUSE=<mã>:<giây>` chỉ từ chối **lần mở lại đầu tiên**. (12) `baton use` không mở lại phiên đang chạy sau 2 giây; `baton switch` thì có, với `--resume`, `gen=2`, cùng pid `baton`. (13) Từ chối ngay với mã 1, và từ chối sau 6 giây với mã 0: cả hai đều quay về account cũ với `gen=3`, in lý do, có ghi sự kiện. (14) Hook của `gen=1` đến muộn không đổi quota account mới.
- [ ] **Step 4: Chạy.** Run: `blood test resume_tests.blood supervise_tests.blood; sh tests/e2e.sh`. Expected: FAIL.
- [ ] **Step 5: Viết `resume.blood`.** Bảng cờ trong `contract.blood` chép từ `claude --help`: `<x>` nhận một giá trị, `<x...>` nhận mọi giá trị đến cờ kế tiếp, `[x]` có thể trống, còn lại không có giá trị; hiểu dạng `--cờ=giá-trị`. Luôn bỏ câu hỏi. Cờ chọn phiên (`-c`, `--continue`, `-r`, `--resume`, `--session-id`, `--fork-session`) chỉ giữ khi `Original`. Chặn chuyển với cờ lạ và `--worktree`, `--tmux`, `--from-pr`, `--teleport`, `--bg`, `--cloud`. Giữ mọi cờ còn lại.
- [ ] **Step 6: Viết phần mở lại trong `run`.**
  - Trước khi dừng: lấy token mới và tính `resume_args`; hỏng cái nào thì bỏ `pending`, báo lý do, giữ phiên cũ.
  - Trong một lần giữ khóa: đọc lại phiên, chắc chắn còn rảnh và còn `pending`, tăng `generation`, đổi `account`, xóa `pending`. Sau đó mới SIGTERM, chờ 5 giây, quá hạn thì `abort` và khôi phục terminal.
  - **Chuyển xong** nghĩa là `started_generation == generation`. Thoát trước đó, dù mã nào hay sau bao lâu, thì mở lại bằng account cũ đúng một lần, `switch_state = "failed"` và `last_error` nêu lý do.
  - `Drop` xóa `pending` trong khóa. `is_print` thì không bao giờ chuyển. Phiên có `profile_rev` khác hiện tại thì không chuyển (kế hoạch 3).
- [ ] **Step 7: Thêm lệnh.**

  | Lệnh | Việc |
  |---|---|
  | `baton sessions` | Id ngắn, thư mục, account, `đang trả lời` hoặc `đang rảnh`, lần chuyển đang chờ |
  | `baton switch PHIÊN TÊN` | Chuyển khi xong lượt, nhắc chữ đang gõ dở sẽ mất. `--now` cho phiên kẹt: hỏi xác nhận rồi chuyển ngay |
  | `baton use TÊN --move-running` | Đổi account và chuyển cả phiên đang chạy bằng account cũ |
  | `baton cancel PHIÊN` | Hủy lần chuyển đang chờ |

- [ ] **Step 8: Chạy lại.** Expected: `14 passed`. Commit `feat: move a running session to another account`

### Task 11: Tự chuyển phiên đang chạy

Chỉ làm khi S3 là *im lặng*.

**Files:**
- Modify: `auto.blood`, `supervise.blood`, `hook.blood`, `tests/e2e.sh`
- Test: `auto_tests.blood`, `supervise_tests.blood`

**Interfaces:**
- Consumes: `fallback_target`, `Notify.ask` (Task 9); `next_step`, `request_switch` (Task 10)
- Produces: `fn schedule_auto(session: str, sw: Switch, now_s: i64)`

- [ ] **Step 1: Viết test**
  - `"every session on the account is scheduled, even after the alert was sent"`
  - `"a live pending switch is not replaced"`; `"an expired automatic switch can be scheduled again in the next window"`
  - `"auto asks once the session is idle"` là `Ask`, đang bận là `Keep`
  - `"auto is dropped when quota has reset, auto is off, or the user declined"` là `Drop` cho cả ba
  - `"turning auto off clears pending automatic switches and keeps manual ones"`
  - `"cancel declines for every session on that account until reset"`; `"cancelling a manual switch declines nothing"`
  - `"the reset reminder is sent once"`; `"a manual switch clears the reminder"`
- [ ] **Step 2: Chạy.** Run: `blood test auto_tests.blood supervise_tests.blood`. Expected: FAIL.
- [ ] **Step 3: Viết.**
  - `Ask`: đặt `switch_state = "asking"` và `ask_deadline_ms` là lúc rảnh cộng 30 giây, rồi hỏi `Chuyển sang <key>?` / `<account> còn N%. Phiên này sẽ dùng API key và tính tiền. Chữ đang gõ dở sẽ mất.`, nút `Hủy` (mặc định) và `Chuyển ngay`. Hết giờ coi như đồng ý. Người dùng gửi câu mới thì đóng hộp thoại, chờ lượt sau.
  - Chỉ sau khi **chuyển xong** mới đặt `return_to`, `return_at`. Khi bản này bật, một lần hỏi cho cả phiên đang chạy và phiên mới, không hỏi hai lần.
  - Qua `return_at`: xóa `return_to`, `return_at` trong khóa, rồi gửi `Quota của <account> đã reset` / `Phiên này vẫn dùng API key. Chuyển lại: baton switch <phiên> <account>`.
- [ ] **Step 4: Thêm ca e2e.** (15) Hết giờ: phiên được mở lại bằng `ANTHROPIC_API_KEY`. (16) `Hủy` ở phiên một: phiên hai cũng không chuyển, không có override. (17) Mở lại bị từ chối: về account cũ, không có override.
- [ ] **Step 5: Chạy.** Run: `blood test; sh tests/e2e.sh`. Expected: PASS, `17 passed`. Commit `feat: move running sessions to an api key automatically`

### Task 12: Nghiệm thu bản C

**Files:**
- Modify: `README.md`

- [ ] **Step 1:** `blood test && blood check && blood lint && blood build -o bin/baton && sh tests/e2e.sh`. Expected: không lỗi, số ca theo các task đã làm (`17 passed` khi đủ).
- [ ] **Step 2: Cùng người dùng, account thật:** chuyển một phiên sang token khác rồi sang API key, kiểm tra lịch sử trò chuyện và `/status`; bấm `Hủy` trong hộp thoại; tắt tự chuyển và chắc chắn phiên mới không dùng key.
- [ ] **Step 3:** Cập nhật `README.md`, commit `docs: describe switching`, báo người dùng.
