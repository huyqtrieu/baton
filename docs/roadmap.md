# Hướng phát triển

## Đã có thiết kế, chưa xây

| Việc | Trạng thái |
|---|---|
| Profile MCP: Slack, Gmail, API token Jira, MCP chạy bằng lệnh | Bản đầu đã có Jira, GitHub, Notion và địa chỉ tùy chỉnh: [thiết kế](design/mcp-profiles.md) |
| Phiên mở trong Orca Chat | [Thiết kế, mục Orca](design/mcp-profiles.md#orca) |
| Chuyển phiên đang chạy sang account khác | [Bản nháp](design/moving-sessions.md). Resume giữa account chính và token đã thử được |
| Ước tính chi phí API | Chưa bắt đầu |
| Lệnh quay lại bản trước và gỡ cài đặt | Hiện làm tay theo README |

## Ý tưởng mới

Tra cứu trên web ngày 28/12/2026, chưa chạy thử công cụ nào.

Nhãn nguồn:
- **[TL]**: có trong tài liệu chính thức của Anthropic.
- **[ND]**: người dùng hoặc tác giả công cụ khác nói, chưa ai kiểm chứng.
- **[SL]**: suy luận của người viết.

### Bảng ý tưởng, xếp theo giá trị

| # | Tính năng | Vấn đề giải quyết | Bằng chứng | Cách làm | Công sức | Rủi ro, điều khoản |
|---|---|---|---|---|---|---|
| 1 | **Danh sách "Đang chờ bạn"** trên menu bar: phiên nào chờ duyệt quyền, chờ trả lời, đã xong; bấm để mở đúng chỗ | Mở nhiều phiên thì không biết phiên nào đang đứng chờ | [ND] [#36885](https://github.com/anthropics/claude-code/issues/36885): phải tự đi kiểm tra từng phiên, đã đóng "not planned". [ND] [Bài trên dev.to](https://dev.to/anjalisinggh/how-i-get-notified-when-claude-code-finishes-and-which-session-it-was-a8h): phiên dừng ở câu hỏi quyền mà không ai để ý. [claude-status](https://github.com/gmr/claude-status) đã làm phần trạng thái và nhảy tới cửa sổ | [TL] `claude agents --json --all` trả về `status`, `waitingFor`, `cwd`, `name`, `sessionId` ([agent-view](https://code.claude.com/docs/en/agent-view)). [TL] Hook `Notification` có loại `permission_prompt`, `idle_prompt`, `agent_needs_input`, `agent_completed` ([hooks](https://code.claude.com/docs/en/hooks)). [SL] Dùng hook để báo ngay, dùng lệnh JSON để đối chiếu | Vừa | Agent view còn là bản xem trước, có thể đổi. Phải thêm hook vào settings: cần hỏi trước, giữ hook cũ, gỡ sạch được. Claude Code 2.1.353 đã tự ghi tên phiên trong thông báo ([changelog](https://code.claude.com/docs/en/changelog)), nên giá trị nằm ở danh sách gộp, không ở thông báo lẻ |
| 2 | **Giữ lịch sử phiên**: cảnh báo phiên sắp bị xoá, chỉnh thời hạn giữ, lưu bản sao phiên quan trọng | Claude Code tự xoá bản ghi phiên sau 30 ngày | [TL] Mặc định 30 ngày ([claude-directory](https://code.claude.com/docs/en/claude-directory)). [ND] [#99817](https://github.com/anthropics/claude-code/issues/99817) (đang mở): mất 76/97 phiên. [ND] [#82084](https://github.com/anthropics/claude-code/issues/82084): mất khoảng 3 tháng, đóng vì trùng | [TL] Đọc và sửa `cleanupPeriodDays` trong `settings.json`; bản ghi nằm ở `projects/<project>/<session>.jsonl` ([sessions](https://code.claude.com/docs/en/sessions)). [SL] Làm riêng cho từng thư mục cấu hình; sao chép nguyên file, không phân tích nội dung | Nhỏ | Bản ghi có thể chứa mã nguồn và bí mật: chỉ lưu trên máy, có nút xoá. Giữ lâu thì tốn ổ đĩa. Không cứu được phiên đã xoá |
| 3 | **Sức khoẻ phiên**: % context, cache còn ấm hay đã nguội, chi phí ước tính; nhắc trước khi mở lại hoặc chuyển một phiên nặng | Phiên dài âm thầm ăn quota | [ND] [#99568](https://github.com/anthropics/claude-code/issues/99568): phiên giữ khoảng 780k token, quota tuần từ 41% lên 92% trong một ngày; xin hiện context từng phiên. [ND] [#41930](https://github.com/anthropics/claude-code/issues/41930) (85 👍): than phiền về cache và `--resume`; Anthropic nói đã sửa | [TL] Status line nhận `context_window.*`, `prompt_cache.warm`, `expires_at`, `cost.total_cost_usd`, `rate_limits` ([statusline](https://code.claude.com/docs/en/statusline)). [TL] Cache hết hạn thì lượt sau phải xử lý lại toàn bộ đầu vào ([prompt-caching](https://code.claude.com/docs/en/prompt-caching)). [SL] Baton đặt lệnh trung gian: ghi JSON ra file rồi gọi tiếp status line cũ | Vừa | Không được làm hỏng status line sẵn có. Chi phí chỉ là ước tính, không phải hoá đơn. Chỉ có số liệu khi phiên hiện status line |
| 4 | **Tài khoản mặc định theo thư mục**: người dùng tự gán, ví dụ dự án công ty dùng tài khoản công ty | Mở phiên bằng nhầm tài khoản | [ND] [#113091](https://github.com/anthropics/claude-code/issues/113091) (đang mở, 30/11/2026): đổi bằng tay dễ sai. Tài liệu CCS cũng ghi nhầm tài khoản là lỗi hay gặp ([CCS](https://docs.ccs.kaitran.ca/providers/oauth/claude)) | [TL] Mỗi tài khoản một `CLAUDE_CONFIG_DIR` ([authentication](https://code.claude.com/docs/en/authentication)). [SL] Gộp luôn vào hồ sơ MCP theo thư mục đang lên kế hoạch | Nhỏ đến vừa | Phải là luật cố định do người dùng đặt. Không đổi theo quota, không gợi ý tài khoản khác khi hết |
| 5 | **Tình trạng đăng nhập**: ngày hết hạn, loại đăng nhập, việc gì tài khoản này không làm được | Phiên hỏng vì hết hạn; MCP hoặc Remote Control không chạy mà không rõ lý do | [TL] Token `setup-token` có hạn một năm, không dùng được Remote Control và không lấy được connector của claude.ai ([authentication](https://code.claude.com/docs/en/authentication)) | [TL] `claude auth status` có `loginExpiresAt` ([cli-reference](https://code.claude.com/docs/en/cli-reference)). [SL] Với token dài hạn, Baton tự nhớ ngày tạo | Nhỏ | Không hiện token. Nên làm trước hồ sơ MCP: Gmail, Slack, Notion qua connector claude.ai sẽ không chạy với token; MCP cấu hình trên máy vẫn chạy |
| 6 | **Usage theo dự án, phiên và tài khoản** | Biết còn bao nhiêu nhưng không biết cái gì đã dùng | [ND] [ccusage #2742](https://github.com/ccusage/ccusage/issues/2742): xin nhóm theo dự án cho báo cáo tuần/tháng. [ND] [Usage-Monitor #158](https://github.com/Maciek-roboblog/Claude-Code-Usage-Monitor/issues/158): đọc file phiên cho số sai khi mở lại phiên | [TL] OpenTelemetry gửi token, chi phí ước tính, `session.id`, `user.account_uuid` về máy ([monitoring-usage](https://code.claude.com/docs/en/monitoring-usage)). [SL] Ghép `session.id` với thư mục Baton đã biết | Lớn | Để tắt mặc định, không ghi nội dung prompt. Chỉ tính từ lúc bật. `/usage` đã có phân tích theo skill, subagent, MCP ([costs](https://code.claude.com/docs/en/costs)), đừng làm lại |
| 7 | **Dọn worktree**: liệt kê, dung lượng, còn việc chưa commit không | Worktree cũ chiếm ổ đĩa | [ND] [#26725](https://github.com/anthropics/claude-code/issues/26725) (đang mở, 36 👍): có người đếm 287 worktree, 54 GB. [ND] [#63087](https://github.com/anthropics/claude-code/issues/63087): 27 worktree, 80 GB | [TL] Vị trí và quy tắc dọn ở [worktrees](https://code.claude.com/docs/en/worktrees). [SL] Dùng `git worktree list` và `git worktree remove`, không ép xoá | Vừa | Dễ mất việc: file bị git bỏ qua như `.env` không được tính là thay đổi. Bản mới đã tự dọn nhiều hơn |
| 8 | **Bảng phiên đang chờ quota**: phiên nào dừng vì hết quota, khi nào chạy lại | Không biết phiên nào sẽ tự tiếp tục | [TL] Claude Code đã tự tiếp tục sau khi quota reset, tối đa 3 lần liên tiếp ([interactive-mode](https://code.claude.com/docs/en/interactive-mode)) | [TL] Hook `StopFailure` loại `rate_limit` và các loại `quota_auto_resume_*` ([hooks](https://code.claude.com/docs/en/hooks)). Baton chỉ hiển thị | Nhỏ | Không tự chạy lại, không gợi ý đổi tài khoản. Nên gộp vào ý 1 |

### Nên làm trước

1. **Danh sách "Đang chờ bạn".** Dùng được mỗi ngày, hợp với menu bar, và có lệnh JSON chính thức. Phần khác biệt của Baton là gộp phiên của nhiều tài khoản: mỗi `CLAUDE_CONFIG_DIR` là một nhóm phiên nền riêng [TL].
2. **Giữ lịch sử phiên.** Ít việc nhất trong ba ý và tránh mất dữ liệu không lấy lại được. Nhiều thư mục cấu hình thì phải chỉnh ở nhiều nơi, dễ sót [SL].
3. **Sức khoẻ phiên.** Trả lời "vì sao quota tụt nhanh". Cũng cần cho việc chuyển phiên sang tài khoản khác: có lẽ cache không đi theo tài khoản, nên lượt đầu sau khi chuyển sẽ đọc lại cả lịch sử [SL, cần đo].

Ý 5 nhỏ và nên làm kèm hồ sơ MCP, dù không nằm trong top 3.

### Ý tưởng đã loại

- **Tự đổi subscription khi hết quota, gộp quota nhiều tài khoản:** trái giới hạn của Baton. CCS có chế độ chia vòng tài khoản ([CCS](https://github.com/kaitranntt/ccs)); không nên làm theo.
- **Tự tiếp tục khi quota reset:** Claude Code đã có sẵn [TL].
- **Điều khiển từ điện thoại:** Remote Control đã làm ([remote-control](https://code.claude.com/docs/en/remote-control)).
- **Trình quản lý nhiều agent, xem diff, merge:** quá lớn, trùng với agent view, Claude Desktop và [Conductor](https://www.conductor.build/).
- **Tìm kiếm phiên đơn thuần:** `/resume` đã tìm được và mở rộng ra mọi dự án ([sessions](https://code.claude.com/docs/en/sessions)). Có thể xem lại sau khi có ý 2.
- **Tự tính quota từ file JSONL:** tài liệu nói định dạng này là nội bộ và thay đổi giữa các bản ([sessions](https://code.claude.com/docs/en/sessions)).
- **Thêm nhà cung cấp khác (Codex, GLM...):** được xin nhiều ở [CCS](https://github.com/kaitranntt/ccs/issues). Baton đã xem được quota của Codex và Antigravity; mở phiên hay đổi account của chúng thì vẫn loại.

## Cần xem lại trong Baton hiện tại

- **Điều khoản về token.** [Trang pháp lý](https://code.claude.com/docs/en/legal-and-compliance) viết: "developers may not collect, store, or intermediate Claude.ai credentials or session tokens". Baton đang giữ token từ `setup-token`. Tự dùng với tài khoản của chính mình có thể khác với phát hành cho người khác, nhưng chưa kết luận được. Nên hỏi Anthropic trước khi phát hành. Hướng ít rủi ro hơn [SL]: để Claude Code tự đăng nhập và tự giữ thông tin trong từng `CLAUDE_CONFIG_DIR`.
- **Gói Ultra.** [TL] Tài khoản Ultra đã xác minh không có giới hạn 5 giờ; Max và Ultra có thêm giới hạn tuần riêng cho Fable ([Help Center](https://support.claude.com/en/articles/11145838-using-claude-code-with-your-pro-or-max-plan)). Baton phải chịu được trường hợp thiếu ô 5 giờ.

## Chưa kiểm chứng được

- `claude agents --json` có liệt kê phiên tương tác ở terminal khác không. Tài liệu có giá trị `interactive`, nhưng cũng nói phiên đó không hiện trong agent view cho đến khi đưa vào nền. Cần thử trước khi làm ý 1; nếu không có thì dựa vào hook.
- Các trường riêng của hook `Notification`, `StopFailure`, `SessionEnd` và nghĩa chính xác của `quota_auto_resume_*`: phần này của trang bị cắt khi tải.
- Changelog chỉ đọc được bản 2.1.347 đến 2.1.358.
- Không đọc được thảo luận Reddit. Phần than phiền chủ yếu từ GitHub, nên nghiêng về người gặp lỗi. Trang issue của các công cụ chỉ đọc danh sách, trừ các issue có link riêng ở trên.
