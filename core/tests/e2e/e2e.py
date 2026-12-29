"""End-to-end tests: the real baton binary in a real terminal, with fake helpers."""
import hashlib, json, os, pty, re, select, shutil, signal, stat, subprocess, sys, tempfile, termios, threading, time

ROOT = sys.argv[1]
ONLY = sys.argv[2] if len(sys.argv) > 2 else ""
BATON = ROOT + "/bin/baton"
TOKEN = "sk-ant-oat01-CANARYabc7Qx"
KEY = "sk-ant-api03-CANARYabc9fK"
os.umask(0)


class Term:
    """One program running in its own pseudo-terminal."""

    def __init__(self, box, args, env=None, cwd=None, program=None):
        self.out = b""
        self.code = None
        env = dict(box.env, **(env or {}))
        self.pid, self.fd = pty.fork()
        if self.pid == 0:
            os.chdir(cwd or box.work)
            os.execve(program or BATON, [program or BATON] + args, env)

    def pump(self, seconds=0.05):
        ready, _, _ = select.select([self.fd], [], [], seconds)
        if ready:
            try:
                self.out += os.read(self.fd, 65536)
            except OSError:
                pass

    def until(self, check, what, seconds=10):
        end = time.time() + seconds
        while time.time() < end:
            self.pump()
            if check():
                return
        raise AssertionError("timed out waiting for " + what + "; output: " + self.text())

    def text(self):
        return self.out.decode(errors="replace").replace("\r", "")

    def poll(self):
        if self.code is None:
            pid, status = os.waitpid(self.pid, os.WNOHANG)
            if pid:
                self.code = os.waitstatus_to_exitcode(status)
        return self.code

    def wait(self, seconds=10):
        self.until(lambda: self.poll() is not None, "exit", seconds)
        self.pump(0)
        return self.code


class Box:
    """A temporary home with one main account."""

    def __init__(self):
        self.dir = os.path.realpath(tempfile.mkdtemp(prefix="baton-e2e-"))
        self.home = self.dir + "/home"
        self.work = self.dir + "/work"
        self.fake = self.dir + "/fake"
        self.log = self.fake + "/claude.log"
        self.exit = self.fake + "/exit"
        for d in (self.home + "/.claude", self.work, self.fake):
            os.makedirs(d, 0o755)
        self.settings = self.home + "/.claude/settings.json"
        self.write(self.settings, "{}")
        clean = {k: v for k, v in os.environ.items() if not k.startswith(("ANTHROPIC_", "CLAUDE", "BATON_"))}
        self.env = dict(clean, HOME=self.home, PATH=ROOT + "/core/tests/e2e/fakes:" + os.environ["PATH"], TERM="xterm-256color",
                        BATON_FAKE_DIR=self.fake, FAKE_LOG=self.log, FAKE_EXIT=self.exit)
        self.shown = b""

    def write(self, path, text):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)

    def term(self, *args, **kw):
        t = Term(self, list(args), **kw)
        self.last = t
        return t

    def call(self, *args, code=0, **kw):
        t = self.term(*args, **kw)
        got = t.wait()
        self.shown += t.out
        assert got == code, "%s exited %s, wanted %s: %s" % (args, got, code, t.text())
        return t.text()

    def add(self, name, kind, secret):
        t = self.term("account", "add", name, "--" + kind)
        t.until(lambda: "Enter" in t.text(), "prompt")
        time.sleep(0.1)
        os.write(t.fd, secret.encode() + b"\r")
        assert t.wait() == 0, t.text()
        self.shown += t.out

    def lines(self):
        return open(self.log).read().splitlines() if os.path.exists(self.log) else []

    def started(self, t, count=1):
        t.until(lambda: sum(l.startswith("pid=") for l in self.lines()) >= count, "claude to start")
        return [l for l in self.lines() if l.startswith("pid=")][-1]

    def finish(self, t, code=0):
        self.write(self.exit, str(code))
        got = t.wait()
        os.remove(self.exit)
        self.shown += t.out
        return got

    def sessions(self):
        d = self.home + "/.local/state/baton/sessions"
        return [f for f in os.listdir(d) if f.endswith(".json")] if os.path.isdir(d) else []

    def check_private(self):
        """No secret anywhere it could be read, private modes, the user's settings untouched."""
        assert b"CANARY" not in self.shown, "secret shown on screen"
        args = self.fake + "/security-args.log"
        assert not os.path.exists(args) or "CANARY" not in open(args).read(), "secret in arguments"
        assert not any("CANARY" in l for l in self.lines()), "secret in claude's arguments"
        for base in (self.home + "/.config/baton", self.home + "/.local/state/baton"):
            for root, _, files in os.walk(base):
                assert stat.S_IMODE(os.stat(root).st_mode) == 0o700, root + " is not 0700"
                for f in files:
                    path = os.path.join(root, f)
                    if f == ".lock.lock":
                        assert os.path.getsize(path) == 0, "the lock file must stay empty"
                        continue
                    assert stat.S_IMODE(os.stat(path).st_mode) == 0o600, path + " is not 0600"
                    assert b"CANARY" not in open(path, "rb").read(), "secret in " + path


def alive(pid):
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False


def token_account_and_exit_code(b):
    b.add("Work", "token", TOKEN)
    b.call("use", "Work")
    t = b.term("run", "-c", "fix it")
    line = b.started(t)
    assert " cred= CLAUDE_CODE_OAUTH_TOKEN account=a" in line, line
    assert line.endswith(" -c fix it"), line
    assert "args=--settings {" in line, line
    assert "Account: Work" in t.text(), t.text()
    assert len(b.sessions()) == 1
    assert b.finish(t, 7) == 7
    assert b.sessions() == []


def main_account_and_api_key(b):
    t = b.term("run", env={"CLAUDE_CODE_OAUTH_TOKEN": "x", "ANTHROPIC_AUTH_TOKEN": "y", "ANTHROPIC_API_KEY": "z"})
    assert " cred= none account=main" in b.started(t)
    assert "Account: main@x.io" in t.text(), t.text()
    assert b.finish(t) == 0
    b.write(b.fake + "/claude_login", "out")
    t = b.term("run")
    b.started(t, 2)
    assert "Account: the Claude Code sign-in" in t.text(), t.text()
    assert b.finish(t) == 0
    b.add("Key", "api-key", KEY)
    b.call("use", "Key")
    t = b.term("run")
    assert " cred= ANTHROPIC_API_KEY account=a" in b.started(t, 3)
    assert b.finish(t) == 0


def interrupt_reaches_only_claude(b):
    t = b.term("run")
    b.started(t)
    time.sleep(0.2)
    os.write(t.fd, b"\x03")
    t.until(lambda: "int" in b.lines(), "claude to see Ctrl-C")
    time.sleep(0.8)
    assert t.poll() is None, "baton died on Ctrl-C"
    assert b.finish(t) == 0


def signals_stop_claude(b):
    for n, (sig, word, code) in enumerate([(signal.SIGTERM, "term", 143), (signal.SIGHUP, "hup", 129)]):
        t = b.term("run")
        pid = int(re.match(r"pid=(\d+)", b.started(t, n + 1)).group(1))
        time.sleep(0.2)
        os.kill(t.pid, sig)
        assert t.wait() == code, t.code
        assert word in b.lines()
        assert not alive(pid), "claude is still running"
        assert b.sessions() == []


def killed_claude_leaves_a_sane_terminal(b):
    t = b.term("run", env={"FAKE_RAW": "1"})
    pid = int(re.match(r"pid=(\d+)", b.started(t)).group(1))
    t.until(lambda: not termios.tcgetattr(t.fd)[3] & termios.ICANON, "raw mode")
    os.kill(pid, signal.SIGKILL)
    keep = os.dup(t.fd)
    assert t.wait() == 137, t.code
    assert termios.tcgetattr(keep)[3] & termios.ICANON, "terminal left in raw mode"
    os.close(keep)


def overrides_are_refused(b):
    b.write(b.settings, '{"apiKeyHelper":"CANARY"}')
    out = b.call("run", code=1)
    assert b.settings + ": apiKeyHelper" in out, out
    b.write(b.settings, "{}")
    b.write(b.work + "/.claude/settings.local.json", '{"env":{"ANTHROPIC_API_KEY":"CANARY"}}')
    out = b.call("run", code=1)
    assert "settings.local.json: env.ANTHROPIC_API_KEY" in out, out
    os.remove(b.work + "/.claude/settings.local.json")
    out = b.call("run", code=1, env={"ANTHROPIC_BASE_URL": "http://CANARY"})
    assert "ANTHROPIC_BASE_URL" in out, out
    for bad in ("x", "{", "[]", '{"apiKeyHelper":"CANARY"}', '{"env":{"ANTHROPIC_API_KEY":"CANARY"}}'):
        out = b.call("run", "--settings", bad, code=1)
        assert "--settings" in out, out
    assert b.lines() == [], "claude was started"


def missing_token_is_explained(b):
    b.add("Work", "token", TOKEN)
    b.call("use", "Work")
    shutil.rmtree(b.fake + "/keychain")
    out = b.call("run", code=1)
    assert "The token of Work was not found. Add it again: baton account token Work" in out, out
    assert b.lines() == []


def disabled_hooks_only_warn(b):
    b.write(b.settings, '{"disableAllHooks":true}')
    t = b.term("run")
    b.started(t)
    assert "The quota cannot be tracked because hooks are turned off" in t.text(), t.text()
    assert b.finish(t) == 0


def dead_sessions_are_forgotten(b):
    t = b.term("run")
    b.started(t)
    os.kill(t.pid, signal.SIGKILL)
    t.wait()
    assert len(b.sessions()) == 1
    b.write(b.exit, "0")
    time.sleep(0.3)
    os.remove(b.exit)
    t = b.term("run")
    b.started(t, 2)
    assert len(b.sessions()) == 1
    assert b.finish(t) == 0
    assert b.sessions() == []


STATUS = json.dumps({"session_id": "c1", "version": "2.1.358", "rate_limits": {
    "five_hour": {"used_percentage": 92, "resets_at": 4000000000}, "seven_day": {"used_percentage": 40, "resets_at": 4000000000}}})


def hook(b, line, event, text, cwd=None, env=None):
    """Runs a hook the way Claude does: the command from --settings, with the session's variables."""
    settings = json.loads(re.search(r"args=--settings (\{.*\})", line).group(1))
    command = settings["statusLine"]["command"] if event == "statusLine" else settings["hooks"][event][0]["hooks"][0]["command"]
    found = dict(re.findall(r"(account|session)=(\S+)", line))
    full = dict(b.env, BATON_ACCOUNT=found["account"], BATON_SESSION=found["session"], **(env or {}))
    r = subprocess.run(["sh", "-c", command], input=text, capture_output=True, text=True, env=full, cwd=cwd or b.work, timeout=20)
    b.shown += (r.stdout + r.stderr).encode()
    return r


def users_status_line_is_kept(b):
    b.write(b.settings, '{"statusLine":{"type":"command","command":"printf HELLO; grep -c c1"}}')
    t = b.term("run")
    line = b.started(t)
    r = hook(b, line, "statusLine", STATUS)
    assert (r.returncode, r.stdout) == (0, "HELLO1\n"), r
    state = b.home + "/.local/state/baton"
    os.chmod(state, 0o500)
    r = hook(b, line, "statusLine", STATUS)
    os.chmod(state, 0o700)
    assert (r.returncode, r.stdout) == (0, "HELLO1\n"), r
    b.write(b.settings, '{"statusLine":{"type":"command","command":"sleep 30"}}')
    begin = time.time()
    r = hook(b, line, "statusLine", STATUS)
    assert r.returncode == 0 and time.time() - begin < 8, "a slow status line was not stopped"
    assert b.finish(t) == 0


def quota_and_errors_are_listed(b):
    t = b.term("run")
    line = b.started(t)
    assert hook(b, line, "UserPromptSubmit", '{"session_id":"c1"}').returncode == 0
    assert hook(b, line, "statusLine", STATUS).returncode == 0
    out = b.call("account", "list")
    assert "8% of 5 hours left, 60% of 7 days left  updated just now" in out, out
    assert hook(b, line, "StopFailure", '{"session_id":"c1","error":"authentication_failed"}').returncode == 0
    out = b.call("account", "list")
    assert "needs a check: sign-in refused" in out, out
    assert b.finish(t) == 0


def hooks_never_fail(b):
    for event in ("statusline", "start", "busy", "idle", "failed", "interrupted", "unknown"):
        for text in ("", "{", STATUS):
            r = subprocess.run([BATON, "hook", event], input=text, capture_output=True, text=True, env=b.env, cwd=b.work, timeout=20)
            assert (r.returncode, r.stdout, r.stderr) == (0, "", ""), (event, r)


def installed_hooks_survive_an_update(b):
    def install(version):
        r = subprocess.run(["sh", ROOT + "/scripts/install.sh", version], env=b.env, capture_output=True, text=True)
        assert r.returncode == 0, r.stderr
    install("0.0.1")
    link = b.home + "/.local/bin/baton"
    t = b.term("run", program=link)
    line = b.started(t)
    assert "/versions/0.0.1/baton" in line, line
    install("0.0.2")
    assert os.path.realpath(link).endswith("/versions/0.0.2/baton")
    assert hook(b, line, "statusLine", STATUS).returncode == 0
    assert "8% of 5 hours left" in b.call("account", "list", program=link)
    assert b.finish(t) == 0


def the_shell_function_routes_commands(b):
    if not os.path.exists("/bin/zsh"):
        return
    os.symlink(BATON, b.fake + "/baton")
    init = subprocess.run([BATON, "shell-init"], env=b.env, capture_output=True, text=True).stdout
    b.write(b.fake + "/init.zsh", init)
    # An alias of the same name must neither break the function nor win over it.
    b.write(b.fake + "/rc.zsh", 'setopt aliases\nalias claude="echo ALIAS"\neval "$(cat %s/init.zsh)"\nwhence -w claude\n' % b.fake)
    r = subprocess.run(["/bin/zsh", "-f", b.fake + "/rc.zsh"], env=b.env, capture_output=True, text=True)
    assert (r.stdout, r.stderr) == ("claude: function\n", ""), r
    b.write(b.exit, "0")
    env = dict(b.env, PATH=b.fake + ":" + b.env["PATH"])
    for words, through in (('"hello world"', True), ("-c", True), ("", True), ("mcp list", False), ("setup-token", False)):
        subprocess.run(["/bin/zsh", "-f", "-c", "source %s/init.zsh; claude %s" % (b.fake, words)], env=env, cwd=b.work, stdin=subprocess.DEVNULL, capture_output=True)
        last = b.lines()[-1]
        assert ("--settings" in last) == through, (words, last)
        assert last.endswith(words.strip('"')), (words, last)
    env["PATH"] = ROOT + "/core/tests/e2e/fakes:/usr/bin:/bin"
    r = subprocess.run(["/bin/zsh", "-f", "-c", "source %s/init.zsh; claude hi" % b.fake], env=env, capture_output=True, text=True)
    assert r.returncode == 0 and "baton was not found" in r.stderr and b.lines()[-1].endswith("args=hi"), r


def doctor_reports(b):
    b.add("Work", "token", TOKEN)
    b.write(b.exit, "0")
    out = b.call("doctor")
    assert "Claude Code 2.1.358" in out and "Work: the Keychain can be read" in out and "Hook: on" in out, out
    out = b.call("doctor", code=1, env={"ANTHROPIC_BASE_URL": "http://x"})
    assert "ANTHROPIC_BASE_URL" in out, out
    os.remove(b.exit)
    shutil.rmtree(b.fake + "/keychain")
    b.write(b.settings, '{"disableAllHooks":true}')
    out = b.call("doctor", code=1)
    assert "Work: the token cannot be read" in out and "Hook: off" in out, out


def the_app_can_drive_the_core(b):
    def app(*args, secret=None, code=0):
        r = subprocess.run([BATON, *args], input=secret, capture_output=True, text=True, env=b.env, cwd=b.work, timeout=20)
        b.shown += (r.stdout + r.stderr).encode()
        assert r.returncode == code, (args, r)
        return r
    app("account", "add", "--token", "--stdin", "--created", "2026-12-01", "--", "-odd name", secret=TOKEN + "\n")
    app("account", "add", "Key", "--api-key", "--stdin", secret=KEY)
    r = app("account", "add", "Bad", "--token", "--stdin", secret=KEY, code=1)
    assert r.stderr.strip() == "Wrong kind or missing characters: it must start with sk-ant-oat", r
    status = json.loads(app("status", "--json").stdout)
    assert [a["name"] for a in status["accounts"]] == ["Main account", "-odd name", "Key"], status
    odd = status["accounts"][1]["id"]
    app("account", "token", odd, "--stdin", secret="sk-ant-oat01-CANARYnew123\n")
    app("account", "rename", odd, "Client A")
    app("use", odd)
    status = json.loads(app("status", "--json").stdout)
    assert (status["active"], status["accounts"][1]["tail"], status["accounts"][1]["name"]) == (odd, "123", "Client A"), status
    assert status["backup_key"] == status["accounts"][2]["id"]
    app("use", "main")
    app("account", "remove", odd)


def low(left, resets_at=4000000000, version="2.1.358"):
    return json.dumps({"session_id": "c1", "version": version, "rate_limits": {
        "five_hour": {"used_percentage": 100 - left, "resets_at": resets_at}}})


def asked(b):
    path = b.fake + "/osascript.log"
    return open(path).read().splitlines() if os.path.exists(path) else []


def ready_for_auto(b):
    """A proven API key, automatic switching on, and one session of the main account."""
    b.add("Key", "api-key", KEY)
    out = b.call("auto", "on", code=1)
    assert "baton use Key && baton run" in out, out
    b.call("use", "Key")
    t = b.term("run")
    assert hook(b, b.started(t), "Stop", '{"session_id":"c1"}').returncode == 0
    assert b.finish(t) == 0
    b.call("use", "main")
    assert "new sessions use the API key, which costs money" in b.call("auto", "on")
    t = b.term("run")
    return t, b.started(t, 2)


def until(check, what, seconds=8):
    end = time.time() + seconds
    while time.time() < end:
        if check():
            return
        time.sleep(0.05)
    raise AssertionError("timed out waiting for " + what)


def overrides(b):
    path = b.home + "/.local/state/baton/overrides.json"
    return json.load(open(path)) if os.path.exists(path) else []


def low_quota_warns_once(b):
    t = b.term("run")
    line = b.started(t)
    for _ in range(2):
        hook(b, line, "statusLine", low(9))
    shown = asked(b)
    assert len(shown) == 1 and "main@x.io is almost out of quota" in shown[0] and "9% left in the 5-hour window" in shown[0], shown
    assert b.call("warn-at", "99", code=1).strip() == "The limit must be from 1 to 50"
    assert b.finish(t) == 0


def silence_uses_the_api_key_for_new_sessions(b):
    t, line = ready_for_auto(b)
    begin = time.time()
    hook(b, line, "statusLine", low(4), env={"FAKE_ANSWER": "timeout", "FAKE_DELAY": "1"})
    assert time.time() - begin < 0.9, "the dialog held up Claude"
    until(lambda: overrides(b), "the override")
    assert t.poll() is None
    new = b.term("run")
    assert " cred= ANTHROPIC_API_KEY " in b.started(new, 3)
    assert "Using Key until" in new.text(), new.text()
    assert len([l for l in b.lines() if l.startswith("pid=")]) == 3, "a running session was restarted"
    b.write(b.exit, "0")
    assert new.wait() == 0 and t.wait() == 0
    os.remove(b.exit)
    key = [a["id"] for a in json.loads(b.call("status", "--json"))["accounts"] if a["name"] == "Key"][0]
    assert json.loads(b.call("status", "--json"))["fallback"]["to"] == key
    b.call("auto", "stop")
    status = json.loads(b.call("status", "--json"))
    assert "fallback" not in status and status["auto_switch"], status
    t = b.term("run")
    assert " cred= none " in b.started(t, 4)
    assert b.finish(t) == 0
    b.call("auto", "off")
    t = b.term("run")
    assert " cred= none " in b.started(t, 5)
    assert b.finish(t) == 0


def cancel_keeps_the_account(b):
    t, line = ready_for_auto(b)
    for _ in range(2):
        hook(b, line, "statusLine", low(4), env={"FAKE_ANSWER": "cancel"})
        time.sleep(0.6)
    assert len([l for l in asked(b) if "display dialog" in l]) == 1, asked(b)
    assert overrides(b) == []
    assert b.finish(t) == 0


def a_choice_during_the_dialog_wins(b):
    t, line = ready_for_auto(b)
    hook(b, line, "statusLine", low(4), env={"FAKE_ANSWER": "timeout", "FAKE_DELAY": "1"})
    until(lambda: any("display dialog" in l for l in asked(b)), "the dialog")
    b.call("use", "main")
    time.sleep(1.8)
    assert overrides(b) == []
    assert b.finish(t) == 0


def an_api_session_is_reminded_after_reset(b):
    t, line = ready_for_auto(b)
    reset = int(time.time()) + 4
    hook(b, line, "statusLine", low(4, reset), env={"FAKE_ANSWER": "now"})
    until(lambda: overrides(b), "the override")
    new = b.term("run")
    assert " cred= ANTHROPIC_API_KEY " in b.started(new, 3)
    seen = lambda: [l for l in asked(b) if "The quota has reset" in l]
    until(seen, "the reminder")
    time.sleep(0.8)
    assert len(seen()) == 1
    b.write(b.exit, "0")
    assert new.wait() == 0 and t.wait() == 0


def an_untested_claude_pauses_auto(b):
    t, line = ready_for_auto(b)
    for _ in range(2):
        hook(b, line, "statusLine", low(4, version="9.9.9"), env={"FAKE_ANSWER": "now"})
    time.sleep(0.5)
    assert len([l for l in asked(b) if "Automatic switching is paused" in l]) == 1, asked(b)
    assert overrides(b) == []
    assert json.loads(b.call("status", "--json"))["paused_claude"] == "9.9.9"
    b.call("auto", "accept", "9.9.9")
    assert "paused_claude" not in json.loads(b.call("status", "--json"))
    hook(b, line, "statusLine", low(4, version="9.9.9"), env={"FAKE_ANSWER": "now"})
    until(lambda: overrides(b), "the override after accepting the version")
    assert "2.1.358" in b.call("auto", "accept")
    assert b.finish(t) == 0


def quota_can_be_refreshed(b):
    b.add("Work", "token", TOKEN)
    b.add("Key", "api-key", KEY)

    def left():
        found = {}
        for a in json.loads(b.call("status", "--json"))["accounts"]:
            found[a["name"]] = a.get("quota", {}).get("five_hour", {}).get("left")
        return found

    asked_as = lambda: [l.split(" cred= ")[1].split()[0] for l in b.lines() if "args=-p" in l]
    assert "the quota of 1 account\n" in b.call("refresh")
    assert asked_as() == ["none"], "a token without an open window was asked"
    assert left() == {"Main account": 70, "Work": None, "Key": None}, left()
    assert "the quota of 0 accounts\n" in b.call("refresh"), "a fresh number was asked for again"
    b.call("account", "test", "Work")
    assert left()["Work"] == 60, left()
    assert "the quota of 2 accounts\n" in b.call("refresh", "--now", env={"FAKE_USED": "95", "FAKE_SHARE": "0.5", "FAKE_ANSWER": "now"})
    assert left() == {"Main account": 5, "Work": 50, "Key": None}, left()
    assert "ANTHROPIC_API_KEY" not in asked_as(), "an api key costs money"
    assert len([l for l in asked(b) if "main@x.io is almost out of quota" in l]) == 1, asked(b)
    b.call("refresh", "--now", env={"FAKE_PROBE": "401"})
    assert "needs a check" in b.call("account", "list")
    assert json.loads(b.call("status", "--json"))["refresh_min"] == 5
    b.call("refresh-every", "15")
    assert json.loads(b.call("status", "--json"))["refresh_min"] == 15
    b.call("refresh-every", "61", code=1)


def other_tools_are_watched(b):
    logins = lambda: json.loads(b.call("status", "--json"))["logins"]
    rows = lambda tool: [(l["email"], l["current"], l["limits"][0]["left"] if l["limits"] else None) for l in logins() if l["tool"] == tool]
    b.write(b.fake + "/agy", "a@x.io")
    b.call("refresh")
    assert rows("antigravity") == [("a@x.io", True, 80)], logins()
    assert rows("codex") == [("", True, None)], logins()
    assert rows("claude") == [("main@x.io", True, None)], logins()
    b.write(b.fake + "/agy", "b@x.io")
    b.write(b.fake + "/codex", "c@x.io")
    b.call("refresh", env={"FAKE_AGY_LEFT": "0.05", "FAKE_ANSWER": "now"})
    assert rows("antigravity") == [("a@x.io", False, 80), ("b@x.io", True, 5)], logins()
    assert rows("codex") == [("c@x.io", True, 75)], logins()
    assert len([l for l in asked(b) if "Antigravity is almost out of quota" in l]) == 1, asked(b)
    asked_agy = len(open(b.fake + "/tools.log").readlines())
    b.call("refresh")
    assert len(open(b.fake + "/tools.log").readlines()) == asked_agy, "a fresh number was asked for again"
    b.call("forget", "antigravity", "b@x.io", code=1)
    b.call("forget", "antigravity", "a@x.io")
    assert rows("antigravity") == [("b@x.io", True, 5)], logins()
    names = [a["name"] for a in json.loads(b.call("status", "--json"))["accounts"]]
    assert names == ["Main account"], "another tool's account became a Claude account"


def another_claude_sign_in_is_noticed(b):
    main = lambda: json.loads(b.call("status", "--json"))["accounts"][0].get("quota", {}).get("five_hour", {}).get("left")
    b.call("refresh")
    assert main() == 70
    t = b.term("run")
    line = b.started(t, len([l for l in b.lines() if l.startswith("pid=")]) + 1)
    b.write(b.fake + "/claude_login", "b@x.io")
    b.call("refresh", env={"FAKE_USED": "10"})
    assert main() == 90, "the new account shows the old number"
    old = [l for l in json.loads(b.call("status", "--json"))["logins"] if l["tool"] == "claude" and not l["current"]]
    assert [(l["email"], l["limits"][0]["left"]) for l in old] == [("main@x.io", 70)], old
    hook(b, line, "statusLine", low(4), env={"FAKE_ANSWER": "now"})
    assert main() == 90, "an older session wrote into the new account"
    assert b.finish(t) == 0


def main_left(b):
    return json.loads(b.call("status", "--json"))["accounts"][0].get("quota", {}).get("five_hour", {}).get("left")


def signed_in(b, who):
    b.write(b.fake + "/claude_login", who)


def a_sign_in_during_the_dialog_spends_nothing(b):
    t, line = ready_for_auto(b)
    b.call("refresh")
    hook(b, line, "statusLine", low(4), env={"FAKE_ANSWER": "timeout", "FAKE_DELAY": "2"})
    until(lambda: any("display dialog" in l for l in asked(b)), "the dialog")
    signed_in(b, "b@x.io")
    b.call("refresh", env={"FAKE_USED": "10"})
    time.sleep(2.5)
    assert overrides(b) == [], "the new account's sessions would cost money"
    assert main_left(b) == 90
    assert b.finish(t) == 0


def numbers_never_mix_through_a_signed_out_state(b):
    b.call("refresh")
    t = b.term("run")
    line = b.started(t, 2)
    signed_in(b, "out")
    b.call("refresh")
    hook(b, line, "statusLine", low(4), env={"FAKE_ANSWER": "now"})
    assert main_left(b) is None, "a number without an owner was kept"
    signed_in(b, "b@x.io")
    b.call("refresh", env={"FAKE_USED": "10"})
    assert main_left(b) == 90
    hook(b, line, "StopFailure", '{"session_id":"c1","error":"authentication_failed"}')
    assert json.loads(b.call("status", "--json"))["accounts"][0]["error"] == "", "an older session spoke for the new account"
    assert b.finish(t) == 0


def a_sign_in_during_the_dialog_is_noticed_without_a_refresh(b):
    t, line = ready_for_auto(b)
    hook(b, line, "statusLine", low(4), env={"FAKE_ANSWER": "timeout", "FAKE_DELAY": "1"})
    until(lambda: any("display dialog" in l for l in asked(b)), "the dialog")
    signed_in(b, "b@x.io")
    time.sleep(2.5)
    assert overrides(b) == [], "the new account's sessions would cost money"
    assert b.finish(t) == 0


def a_fallback_ends_when_another_account_signs_in(b):
    t, line = ready_for_auto(b)
    hook(b, line, "statusLine", low(4), env={"FAKE_ANSWER": "now"})
    until(lambda: overrides(b), "the override")
    signed_in(b, "b@x.io")
    new = b.term("run")
    assert " cred= none " in b.started(new, 3), "the earlier account's fallback was used"
    b.write(b.exit, "0")
    assert new.wait() == 0 and t.wait() == 0


def a_session_of_an_unknown_account_writes_no_number(b):
    b.call("refresh")
    signed_in(b, "hang")
    t = b.term("run")
    line = b.started(t, 2)
    signed_in(b, "b@x.io")
    b.call("refresh", env={"FAKE_USED": "10"})
    hook(b, line, "statusLine", low(4), env={"FAKE_ANSWER": "now"})
    assert main_left(b) == 90
    assert b.finish(t) == 0


def sessions_alone_keep_two_accounts_apart(b):
    first = b.term("run")
    old = b.started(first)
    signed_in(b, "b@x.io")
    second = b.term("run")
    new = b.started(second, 2)
    hook(b, new, "statusLine", low(90))
    hook(b, old, "statusLine", low(4), env={"FAKE_ANSWER": "now"})
    assert main_left(b) == 90
    b.write(b.exit, "0")
    assert first.wait() == 0 and second.wait() == 0


def a_test_of_the_main_account_knows_whose_number_it_is(b):
    b.call("refresh")
    signed_in(b, "b@x.io")
    b.call("account", "test", "main")
    assert main_left(b) == 60
    rows = {l["email"]: l["limits"][0]["left"] for l in json.loads(b.call("status", "--json"))["logins"] if l["tool"] == "claude" and l["limits"]}
    assert rows == {"main@x.io": 70}, rows


def a_switch_wins_over_status_lines_in_flight(b):
    b.call("refresh")
    t = b.term("run")
    line = b.started(t, 2)
    busy = [True]

    def send():
        while busy[0]:
            hook(b, line, "statusLine", low(44))
    senders = [threading.Thread(target=send) for _ in range(3)]
    for s in senders:
        s.start()
    try:
        for _ in range(8):
            signed_in(b, "main@x.io")
            b.call("refresh")
            signed_in(b, "b@x.io")
            b.call("refresh", "--now", env={"FAKE_USED": "10"})
            time.sleep(0.1)
            assert main_left(b) == 90, "a status line of the earlier account got through"
    finally:
        busy[0] = False
        for s in senders:
            s.join()
    assert b.finish(t) == 0


def a_replaced_token_starts_without_numbers(b):
    b.add("Work", "token", TOKEN)
    b.call("account", "test", "Work")
    r = subprocess.run([BATON, "account", "token", "Work", "--stdin"], input="sk-ant-oat01-CANARYnew123", capture_output=True, text=True, env=b.env)
    assert r.returncode == 0, r
    assert "quota" not in json.loads(b.call("status", "--json"))["accounts"][1]
    count = len([l for l in b.lines() if "Reply with only" in l])
    b.call("refresh", "--now")
    assert len([l for l in b.lines() if "Reply with only" in l]) == count, "a token without a window of its own was asked"


def an_unreadable_sign_in_saves_no_number(b):
    b.call("refresh")
    signed_in(b, "broken")
    b.call("refresh", "--now", env={"FAKE_USED": "10"})
    assert main_left(b) == 70, "a number of an unknown account was saved"


def a_claude_that_never_tells_who_is_signed_in_still_has_quota(b):
    signed_in(b, "broken")
    b.call("refresh")
    assert main_left(b) == 70


def a_refused_sign_in_recovers_by_itself(b):
    error = lambda: json.loads(b.call("status", "--json"))["accounts"][0]["error"]
    t = b.term("run")
    line = b.started(t)
    hook(b, line, "StopFailure", '{"session_id":"c1","error":"authentication_failed"}')
    assert error() != ""
    b.call("refresh")
    assert main_left(b) == 70 and error() == "", error()
    assert b.finish(t) == 0


def a_slow_sign_in_answer_does_not_hold_up_claude(b):
    signed_in(b, "hang")
    begin = time.time()
    t = b.term("run")
    b.started(t)
    assert time.time() - begin < 6, "claude waited for the sign-in"
    assert b.finish(t) == 0


def a_tool_only_the_shell_knows_is_found_and_stays(b):
    if not os.path.exists("/bin/zsh") or any(os.path.exists(p + "/codex") for p in ("/opt/homebrew/bin", "/usr/local/bin")):
        return
    fakes = ROOT + "/core/tests/e2e/fakes/"
    os.makedirs(b.fake + "/bin")
    os.makedirs(b.home + "/nvm")
    for name in ("claude", "security", "osascript", "agy"):
        os.symlink(fakes + name, b.fake + "/bin/" + name)
    os.symlink(fakes + "codex", b.home + "/nvm/codex")
    b.write(b.home + "/.zshrc", 'export PATH="$HOME/nvm:$PATH"\n')
    b.write(b.fake + "/codex", "c@x.io")
    env = {"PATH": b.fake + "/bin:/usr/bin:/bin", "SHELL": "/bin/zsh"}
    codex = lambda: [(l["email"], l["current"]) for l in json.load(open(b.home + "/.local/state/baton/logins.json")) if l["tool"] == "codex"]
    # In a terminal, where an interactive shell would fight for control of it.
    b.term("refresh", env=env).wait(9)
    assert codex() == [("c@x.io", True)], codex()
    t = b.term("refresh", "--now", env=env)
    while t.poll() is None:
        t.pump(0.005)
        assert codex() == [("c@x.io", True)], "codex vanished during a refresh"
    # The kept PATH is too old and the shell hangs this once.
    kept = b.home + "/.local/state/baton/shell_path.json"
    b.write(kept, json.dumps(dict(json.load(open(kept)), at_ms=0)))
    b.write(b.home + "/.zshrc", "sleep 30\n")
    b.term("refresh", env=env).wait(20)
    assert codex() == [("c@x.io", True)], "a slow shell signed codex out"


def started_with(b, cwd, *args):
    """Starts a session in a folder and answers its arguments, what Baton said, and the parsed flags."""
    count = len([l for l in b.lines() if l.startswith("pid=")]) + 1
    t = b.term("run", *args, cwd=cwd)
    line = b.started(t, count).split(" args=", 1)[1]
    assert b.finish(t) == 0
    servers = re.search(r"--mcp-config (\{.*?\}\}\}?) --settings ", line)
    settings = json.JSONDecoder().raw_decode(line.split("--settings ", 1)[1])[0]
    return line, t.text(), json.loads(servers.group(1))["mcpServers"] if servers else {}, settings


def each_client_gets_its_own_servers(b):
    mcp = lambda: json.loads(b.call("status", "--json"))["mcp"]
    b.write(b.home + "/.claude.json", '{"mcpServers":{"notion":{"type":"http","url":"https://n"},"atlassian":{"type":"http","url":"https://a"}}}')
    for d in ("a/deep", "b", "free"):
        os.makedirs(b.work + "/" + d)
    b.call("mcp", "profile-add", "Client A")
    b.call("mcp", "profile-add", "Client B")
    b.call("mcp", "profile-add", "Client A", code=1)
    b.call("mcp", "add", "Client A", "jira")
    b.call("mcp", "add", "Client B", "jira")
    b.call("mcp", "add", "Client B", "custom", "--name", "My Tool", "--url", "https://t.io/mcp")
    b.call("mcp", "add", "Client B", "custom", "--name", "x", "--url", "http://t.io/mcp", code=1)
    b.call("project", "set", b.work + "/a", "Client A")
    b.call("project", "set", b.work + "/b", "Client B")
    b.call("project", "set", b.work + "/none", "Client B", code=1)
    b.call("mcp", "share", "notion")

    line, text, servers, settings = started_with(b, b.work + "/a/deep", "fix it")
    assert servers == {"jira-client-a": {"type": "http", "url": "https://mcp.atlassian.com/v2/mcp"}}, servers
    assert settings["deniedMcpServers"] == [{"serverName": "atlassian"}] and settings["disableClaudeAiConnectors"] and settings["hooks"], settings
    assert line.endswith(" fix it") and "MCP: Client A (jira-client-a). Hidden: atlassian" in text, text
    _, _, servers, _ = started_with(b, b.work + "/b")
    assert sorted(servers) == ["jira-client-b", "my-tool-client-b"], servers
    line, text, servers, settings = started_with(b, b.work + "/free")
    assert servers == {} and "deniedMcpServers" not in settings and "MCP" not in text, line

    subprocess.run("git init -q a && cd a && git -c user.name=x -c user.email=x@x commit -q --allow-empty -m x && git worktree add -q ../../tree", shell=True, cwd=b.work, check=True, env=b.env)
    _, _, servers, _ = started_with(b, b.dir + "/tree")
    assert list(servers) == ["jira-client-a"], "a worktree lost its project"

    b.write(b.home + "/.claude.json", "{")
    count = len(b.lines())
    assert "cannot be kept separate" in b.call("run", code=1, cwd=b.work + "/a")
    assert len(b.lines()) == count, "claude started although nothing could be hidden"
    b.write(b.home + "/.claude.json", "{}")
    b.call("project", "clear", b.work + "/a")
    assert [p["path"] for p in mcp()["projects"]] == [b.work + "/b"]


def servers_are_signed_in_to_and_removed(b):
    state = lambda: {s["name"]: s["state"] for p in json.loads(b.call("status", "--json"))["mcp"]["profiles"] for s in p["servers"]}
    log = lambda: open(b.fake + "/mcp.log").read()
    b.call("mcp", "profile-add", "A")
    b.call("mcp", "add", "A", "jira")
    assert state() == {"jira-a": ""}
    # As the app calls it, without a terminal.
    call = lambda *a: subprocess.run([BATON, *a], stdin=subprocess.DEVNULL, capture_output=True, text=True, env=b.env, timeout=20)
    r = call("mcp", "login", "jira-a")
    assert r.returncode == 0 and state() == {"jira-a": "ok"}, r
    assert b.home + "/.local/state/baton/mcp" in log(), log()
    assert json.load(open(b.fake + "/mcp/jira-a")) == {"type": "http", "url": "https://mcp.atlassian.com/v2/mcp"}
    os.remove(b.fake + "/mcp/jira-a.in")
    b.call("mcp", "check", "jira-a")
    assert state() == {"jira-a": "sign_in"}
    b.write(b.fake + "/mcp_refuse", "")
    r = call("mcp", "login", "jira-a")
    assert r.returncode == 1 and "Could not sign in to jira-a" in r.stderr, r
    os.remove(b.fake + "/mcp_refuse")
    b.write(b.fake + "/mcp_hang", "")
    p = subprocess.Popen([BATON, "mcp", "login", "jira-a"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=b.env)
    until(lambda: log().count("mcp login") == 3, "the sign-in to start")
    p.terminate()
    assert p.wait(5) == 1
    until(lambda: "hup" in log(), "claude to stop when the sign-in is cancelled")
    os.remove(b.fake + "/mcp_hang")
    b.call("project", "set", b.work, "A")
    b.call("mcp", "profile-remove", "A")
    assert os.listdir(b.fake + "/mcp") == [], "a sign-in was left behind"
    mcp = json.loads(b.call("status", "--json"))["mcp"]
    assert mcp["profiles"] == [] and mcp["projects"] == [], mcp


def github_uses_the_chosen_gh_account(b):
    b.call("mcp", "profile-add", "A")
    b.call("mcp", "add", "A", "github", "--account", "example.com/me", code=1)
    b.call("mcp", "add", "A", "github", "--account", "github.com/me")
    b.call("project", "set", b.work, "A")
    assert json.loads(b.call("mcp", "gh-accounts")) == ["github.com/me"]
    _, _, servers, _ = started_with(b, b.work)
    helper = servers["github-a"]["headersHelper"]
    r = subprocess.run(["sh", "-c", helper], capture_output=True, text=True, env=dict(b.env, GH_TOKEN="other"))
    assert json.loads(r.stdout) == {"Authorization": "Bearer gho_CANARYtoken"}, r
    b.call("mcp", "check", "github-a")
    assert "  connected" in b.call("mcp", "list")


def the_app_can_set_up_the_shell(b):
    if not os.path.exists("/bin/zsh"):
        return
    state = lambda: json.loads(b.call("status", "--json"))["shell"]
    rc, real = b.home + "/.zshrc", b.home + "/dotfiles/zshrc"
    before = 'alias claude="echo ALIAS"\nexport MINE=1\n'
    b.write(real, before)
    os.chmod(real, 0o600)
    os.symlink(real, rc)
    env = {"SHELL": "/bin/zsh"}
    assert state() == "off"
    b.call("shell", "sync", env=env)
    assert not os.path.exists(b.home + "/.local/bin/baton"), "installed without being asked"
    for _ in range(2):
        b.call("shell", "on", env=env)
    assert state() == "on" and os.path.islink(rc) and stat.S_IMODE(os.stat(real).st_mode) == 0o600
    text = open(real).read()
    assert text.startswith(before) and text.count(">>> baton >>>") == 1, text
    b.write(b.exit, "0")
    path = ROOT + "/core/tests/e2e/fakes:/usr/bin:/bin"
    r = subprocess.run(["/bin/zsh", "-ic", "claude hi; echo MINE=$MINE"], env=dict(b.env, PATH=path), cwd=b.work, stdin=subprocess.DEVNULL, capture_output=True, text=True)
    found = subprocess.run(["/bin/zsh", "-ilc", "echo PATH=$PATH"], env=dict(b.env, PATH=path), stdin=subprocess.DEVNULL, capture_output=True, text=True).stdout
    assert "PATH=" + b.home + "/.local/share/baton/bin:" in found, found
    assert "MINE=1" in r.stdout and "ALIAS" not in r.stdout and b.lines()[-1].endswith(" hi") and "--settings" in b.lines()[-1], r
    with open(os.path.realpath(b.home + "/.local/bin/baton"), "w") as f:
        f.write("old")
    b.write(real, open(real).read().replace("whence -p baton", "whence baton"))
    b.call("shell", "sync", env=env)
    assert open(real).read() == text, "an old block was not renewed"
    assert "0.1.0" in subprocess.run([b.home + "/.local/bin/baton", "--version"], capture_output=True, text=True, env=b.env).stdout, "the command was not updated"
    b.call("shell", "off", env=env)
    assert open(real).read() == before and state() == "off"
    b.write(real, before + 'eval "$(baton shell-init)"\n')
    assert state() == "manual"
    b.call("shell", "off", env=env, code=1)
    b.call("shell", "on", env={"SHELL": "/bin/bash"}, code=1)


def another_program_can_start_claude_through_baton(b):
    """As Orca Chat does: a path to run, pipes instead of a terminal, and settings of its own."""
    b.call("shell", "on", env={"SHELL": "/bin/zsh"})
    wrapper = b.home + "/.local/share/baton/bin/claude"
    b.write(b.home + "/.claude.json", '{"mcpServers":{"atlassian":{"type":"http","url":"https://a"}}}')
    b.call("mcp", "profile-add", "A")
    b.call("mcp", "add", "A", "jira")
    b.call("project", "set", b.work, "A")
    b.write(b.exit, "0")
    settings = {"fastMode": True, "statusLine": {"type": "command", "command": "printf THEIRS"}, "hooks": {"Stop": [{"hooks": [{"type": "command", "command": "true"}]}]}}
    b.write(b.fake + "/keep_settings", "")
    base = ["--output-format", "stream-json", "--input-format", "stream-json"]

    def orca(*args):
        # As Orca finds it: first on the PATH that the user's shell reports.
        env = dict(b.env, PATH=os.path.dirname(wrapper) + ":" + b.env["PATH"])
        r = subprocess.run([shutil.which("claude", path=env["PATH"]), *args], stdin=subprocess.DEVNULL, capture_output=True, text=True, env=env, cwd=b.work, timeout=20)
        return r, b.lines()[-1].split(" args=", 1)[1] if b.lines() else ""
    r, line = orca(*base, "--settings", json.dumps(settings), "--mcp-config", '{"mcpServers":{"orca":{}}}')
    assert (r.returncode, r.stdout, r.stderr) == (0, "", ""), r
    got = json.load(open(b.fake + "/settings.json"))
    assert got["fastMode"] and len(got["hooks"]["Stop"]) == 2 and "hook statusline" in got["statusLine"]["command"], got
    assert got["deniedMcpServers"] == [{"serverName": "atlassian"}], got
    assert "jira-a" in line and '"orca"' in line and "fastMode" not in line, line
    b.write(b.dir + "/s.json", '{"fastMode":true}')
    os.remove(b.fake + "/settings.json")
    orca(*base, "--settings=" + b.dir + "/s.json")
    assert json.load(open(b.fake + "/settings.json"))["fastMode"]
    _, line = orca("-p", "x", "--strict-mcp-config")
    assert "jira-a" not in line, line
    r, _ = orca("--version")
    assert r.stdout.startswith("2.1.358"), r
    r, _ = orca("auth", "status")
    assert "main@x.io" in r.stdout, r
    r = subprocess.run([BATON, "hook", "statusline"], input=STATUS, capture_output=True, text=True, env=dict(b.env, BATON_STATUS_LINE="printf THEIRS"), cwd=b.work)
    assert r.stdout == "THEIRS", r
    os.remove(b.exit)


def a_damaged_block_never_costs_the_users_lines(b):
    if not os.path.exists("/bin/zsh"):
        return
    env, rc = {"SHELL": "/bin/zsh"}, b.home + "/.zshrc"
    b.write(rc, "A=1\n")
    b.call("shell", "on", env=env)
    block = open(rc).read()[len("A=1\n"):]
    broken = "A=1\n" + block.replace("# <<< baton <<<\n", "") + "export PRECIOUS=1\n"
    b.write(rc, broken)
    for word in ("on", "off"):
        assert "is damaged" in b.call("shell", word, env=env, code=1)
        assert open(rc).read() == broken, "a damaged file was changed"
    b.write(rc, "A=1\n" + block + "B=2\n" + block)
    b.call("shell", "off", env=env)
    assert open(rc).read() == "A=1\nB=2\n", open(rc).read()


def the_folder_zsh_really_reads_is_used(b):
    if not os.path.exists("/bin/zsh"):
        return
    status = lambda: json.loads(b.call("status", "--json"))
    env = {"SHELL": "/bin/zsh"}
    b.write(b.home + "/.zshenv", 'export ZDOTDIR="$HOME/zsh"\n')
    b.write(b.home + "/zsh/.zshrc", "A=1\n")
    assert status()["shell"] == "off" and not status()["shell_chosen"]
    b.call("shell", "on", env=env)
    assert not os.path.exists(b.home + "/.zshrc") and ">>> baton >>>" in open(b.home + "/zsh/.zshrc").read()
    assert status()["shell"] == "on" and status()["shell_chosen"]
    b.call("shell", "off", env=env)
    assert open(b.home + "/zsh/.zshrc").read() == "A=1\n"
    assert status()["shell"] == "off" and status()["shell_chosen"], "the choice was forgotten"
    b.write(b.home + "/zsh/.zshrc", "A=1\nreturn\n")
    assert "does not see the Baton block" in b.call("shell", "on", env=env, code=1)
    assert open(b.home + "/zsh/.zshrc").read() == "A=1\nreturn\n", "a setup without effect was left behind"


def the_command_is_kept_up_to_date_but_never_older(b):
    env, link = {"SHELL": "/bin/zsh"}, b.home + "/.local/bin/baton"
    b.call("shell", "on", env=env)
    b.call("shell", "off", env=env)
    with open(os.path.realpath(link), "w") as f:
        f.write("old")
    b.call("shell", "sync", env=env)
    assert subprocess.run([link, "--version"], capture_output=True, env=b.env).returncode == 0, "the command stayed old"
    newer = b.home + "/.local/share/baton/versions/9.0.0/baton"
    b.write(newer, "newer")
    os.remove(link)
    os.symlink(newer, link)
    b.call("shell", "sync", env=env)
    assert os.path.realpath(link) == newer, "a newer command was replaced"


def the_stand_in_never_finds_itself(b):
    b.call("shell", "on", env={"SHELL": "/bin/zsh"})
    own = b.home + "/.local/share/baton/bin"
    b.write(b.exit, "0")
    other = b.dir + "/other"
    os.makedirs(other)
    fakes = ROOT + "/core/tests/e2e/fakes:/usr/bin:/bin"
    for first in (own, own + "/", b.home + "/.local/share//baton/bin"):
        for home in (b.home, other):
            for words in (["--version"], ["hi"]):
                r = subprocess.run([own + "/claude", *words], stdin=subprocess.DEVNULL, capture_output=True, text=True, env=dict(b.env, HOME=home, PATH=first + ":" + fakes), cwd=b.work, timeout=8)
                assert r.returncode == 0, (first, home, words, r)
    os.remove(b.home + "/.local/bin/baton")
    r = subprocess.run([own + "/claude", "hi"], stdin=subprocess.DEVNULL, capture_output=True, text=True, env=dict(b.env, PATH=own + ":" + fakes), cwd=b.work, timeout=8)
    assert r.returncode == 0 and "baton was not found" in r.stderr and b.lines()[-1].endswith("args=hi"), r


def only_a_program_counts_as_claude(b):
    os.makedirs(b.dir + "/x/claude")
    b.write(b.dir + "/y/claude", "text")
    b.write(b.exit, "0")
    b.call("run", "hi", env={"PATH": b.dir + "/x:" + b.dir + "/y:" + b.env["PATH"]})
    assert b.lines()[-1].endswith(" hi")


def a_folder_is_known_by_more_than_its_spelling(b):
    import unicodedata
    nfc, nfd = [unicodedata.normalize(f, "Khách") for f in ("NFC", "NFD")]
    b.call("mcp", "profile-add", "A")
    b.call("mcp", "add", "A", "jira")
    for real, given in ((nfc, nfd), (nfd, nfc), ("Client", "client")):
        os.makedirs(b.work + "/" + real + "/deep")
        if not os.path.exists(b.work + "/" + given):
            return
        b.call("project", "set", b.work + "/" + given, "A")
        _, _, servers, _ = started_with(b, b.work + "/" + real + "/deep")
        assert list(servers) == ["jira-a"], (real, given)
        b.call("project", "clear", b.work + "/" + real)
        assert json.loads(b.call("status", "--json"))["mcp"]["projects"] == []
        shutil.rmtree(b.work + "/" + real)


def every_kind_of_worktree_keeps_its_profile(b):
    b.call("mcp", "profile-add", "A")
    b.call("mcp", "add", "A", "jira")
    os.makedirs(b.work + "/repo/pkg")
    b.write(b.work + "/repo/pkg/f", "")
    b.call("project", "set", b.work + "/repo/pkg", "A")
    subprocess.run("git init -q && git add -A && git -c user.name=x -c user.email=x@x commit -qm x && git worktree add -q ../../tree", shell=True, cwd=b.work + "/repo", check=True, env=b.env)
    link = b.dir + "/tree/.git"
    for text in (open(link).read(), "gitdir: ../work/repo/.git/worktrees/tree\n"):
        b.write(link, text)
        _, _, servers, _ = started_with(b, b.dir + "/tree/pkg")
        assert list(servers) == ["jira-a"], text


def the_callers_settings_stay_in_place_and_out_of_sight(b):
    b.write(b.exit, "0")
    path = b.dir + "/s.json"
    b.write(path, '{"env":{"DB":"CANARY"}}')
    os.chmod(path, 0o600)
    b.write(b.fake + "/keep_settings", "")
    b.call("run", "--mcp-config", "{}", "--settings", path, "fix it")
    line = b.lines()[-1]
    assert re.search(r"--mcp-config \{\} --settings \S+ fix it$", line), line
    kept = json.load(open(b.fake + "/settings.json"))
    assert kept["env"] == {"DB": "CANARY"} and kept["hooks"], kept
    assert os.listdir(b.home + "/.local/state/baton/settings") == [], "the settings were left behind"


def a_signal_from_a_program_reaches_claude(b):
    p = subprocess.Popen([BATON, "run", "hi"], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=b.env, cwd=b.work, start_new_session=True)
    until(lambda: any(l.startswith("pid=") for l in b.lines()), "claude to start")
    p.send_signal(signal.SIGINT)
    until(lambda: "int" in b.lines(), "claude to see SIGINT")
    b.write(b.exit, "0")
    assert p.wait(5) == 0


def a_background_job_is_not_suspended(b):
    if not os.path.exists("/bin/zsh"):
        return
    b.write(b.exit, "0")
    t = b.term("-f", "-i", program="/bin/zsh", env={"PS1": "> ", "TERM": "dumb"})
    os.write(t.fd, ("%s run -p hi < /dev/tty &\n" % BATON).encode())
    t.until(lambda: any(l.startswith("pid=") for l in b.lines()) or "suspended" in t.text(), "claude to start")
    assert "suspended" not in t.text(), t.text()
    os.write(t.fd, b"exit\nexit\n")
    t.wait()


def a_failed_removal_keeps_the_connection(b):
    b.call("mcp", "profile-add", "A")
    b.call("mcp", "add", "A", "jira")
    b.call("mcp", "login", "jira-a")
    b.write(b.fake + "/mcp_fail", "")
    assert "could not delete" in b.call("mcp", "remove", "jira-a", code=1)
    assert [s["name"] for s in json.loads(b.call("status", "--json"))["mcp"]["profiles"][0]["servers"]] == ["jira-a"]
    os.remove(b.fake + "/mcp_fail")
    b.call("mcp", "remove", "jira-a")
    b.call("mcp", "add", "A", "jira")
    b.call("mcp", "remove", "jira-a")


def a_cancelled_sign_in_changes_nothing(b):
    state = lambda: json.loads(b.call("status", "--json"))["mcp"]["profiles"][0]["servers"][0]
    b.call("mcp", "profile-add", "A")
    b.call("mcp", "add", "A", "jira")
    b.call("mcp", "login", "jira-a")
    assert state()["checked_ms"] > 0
    b.write(b.fake + "/mcp_hang", "")
    p = subprocess.Popen([BATON, "mcp", "login", "jira-a"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=b.env)
    until(lambda: open(b.fake + "/mcp.log").read().count("mcp login") == 2, "the sign-in to start")
    p.terminate()
    assert p.wait(5) == 1 and state()["state"] == "ok"


def gh_says_what_is_missing(b):
    b.write(b.fake + "/gh_mode", "old")
    assert "is too old" in b.call("mcp", "gh-accounts", code=1)
    b.write(b.fake + "/gh_mode", "hosts")
    assert json.loads(b.call("mcp", "gh-accounts")) == ["github.com/me"]
    if not any(os.path.exists(p + "/gh") for p in ("/opt/homebrew/bin", "/usr/local/bin")):
        assert "The gh command is not installed" in b.call("mcp", "gh-accounts", code=1, env={"PATH": "/usr/bin:/bin"})


def a_newer_mcp_file_is_refused(b):
    b.write(b.home + "/.config/baton/mcp.json", '{"version":9,"profiles":{"new":"shape"}}')
    for d in ("/.config", "/.config/baton"):
        os.chmod(b.home + d, 0o700)
    os.chmod(b.home + "/.config/baton/mcp.json", 0o600)
    assert "a newer version of Baton" in b.call("run", code=1)


def a_nested_status_line_does_not_call_itself(b):
    b.write(b.settings, '{"statusLine":{"type":"command","command":"printf MINE"}}')
    env = dict(b.env, BATON_STATUS_LINE="'%s' hook statusline" % BATON)
    r = subprocess.run([BATON, "hook", "statusline"], input=STATUS, capture_output=True, text=True, env=env, cwd=b.work, timeout=8)
    assert r.stdout == "MINE", r


def a_commented_block_is_off_and_stays_off(b):
    if not os.path.exists("/bin/zsh"):
        return
    env, rc = {"SHELL": "/bin/zsh"}, b.home + "/.zshrc"
    state = lambda: json.loads(b.call("status", "--json"))["shell"]
    b.write(rc, "A=1\n")
    b.call("shell", "on", env=env)
    block = open(rc).read()[len("A=1\n"):]
    every = "A=1\n" + "".join("# " + l + "\n" for l in block.strip().split("\n"))
    inside = "A=1\n" + "".join((l if "baton " in l and l.startswith("# ") and (">>>" in l or "<<<" in l) else "# " + l) + "\n" for l in block.strip().split("\n"))
    for text in (every, inside):
        b.write(rc, text)
        assert state() == "off", text
        b.call("shell", "sync", env=env)
        assert open(rc).read() == text, "a block the user switched off came back"
    b.write(rc, "# about # >>> baton >>> below\nexport PRECIOUS=1\n" + block)
    b.call("shell", "off", env=env)
    assert "PRECIOUS=1" in open(rc).read(), open(rc).read()


def a_rollback_takes_only_the_block(b):
    if not os.path.exists("/bin/zsh"):
        return
    env, rc = {"SHELL": "/bin/zsh"}, b.home + "/.zshrc"
    b.write(rc, "print LATE=1 >> $HOME/.zshrc\nreturn\n")
    b.call("shell", "on", env=env, code=1)
    assert open(rc).read().endswith("return\nLATE=1\nLATE=1\n") and "baton" not in open(rc).read(), open(rc).read()
    b.write(rc, "[[ -t 1 ]] || return\n")
    b.call("shell", "on", env=env)
    b.call("shell", "off", env=env)


def another_programs_baton_is_left_alone(b):
    link = b.home + "/.local/bin/baton"
    b.write(b.dir + "/pipx/baton", "theirs")
    os.makedirs(os.path.dirname(link))
    os.symlink(b.dir + "/pipx/baton", link)
    b.call("shell", "on", env={"SHELL": "/bin/zsh"}, code=1)
    assert os.path.realpath(link) == b.dir + "/pipx/baton"


def only_a_sure_email_is_shown(b):
    b.call("refresh")
    env = {"CLAUDE_CONFIG_DIR": b.dir + "/other"}
    for n, (who, extra) in enumerate((("hang", {}), ("broken", env))):
        signed_in(b, who)
        t = b.term("run", env=extra)
        t.until(lambda: "Account:" in t.text(), "the account line")
        assert "main@x.io" not in t.text(), t.text()
        assert b.finish(t) == 0
    signed_in(b, "out")
    b.call("refresh")
    signed_in(b, "other@x.io")
    t = b.term("run", env=env)
    t.until(lambda: "other@x.io" in t.text(), "the account line")
    assert b.finish(t) == 0
    rows = [l["email"] for l in json.loads(b.call("status", "--json"))["logins"] if l["tool"] == "claude"]
    assert "other@x.io" not in rows, rows


def a_worktree_inside_its_repo_keeps_the_closest_profile(b):
    for name in ("A", "B"):
        b.call("mcp", "profile-add", name)
        b.call("mcp", "add", name, "jira")
    b.write(b.work + "/repo/pkg/f", "")
    b.call("project", "set", b.work + "/repo", "A")
    b.call("project", "set", b.work + "/repo/pkg", "B")
    subprocess.run("git init -q && git add -A && git -c user.name=x -c user.email=x@x commit -qm x && git worktree add -q .claude/worktrees/t", shell=True, cwd=b.work + "/repo", check=True, env=b.env)
    for folder, name in (("/pkg", "jira-b"), ("", "jira-a")):
        _, _, servers, _ = started_with(b, b.work + "/repo/.claude/worktrees/t" + folder)
        assert list(servers) == [name], (folder, servers)


def the_connection_can_be_tested(b):
    b.add("Work", "token", TOKEN)
    b.add("Key", "api-key", KEY)
    out = b.call("account", "test", "Work", code=1, env={"FAKE_PROBE": "401"})
    assert "Work does not work: sign-in refused" in out, out
    assert " cred= CLAUDE_CODE_OAUTH_TOKEN " in b.lines()[-1], b.lines()
    assert "needs a check: sign-in refused" in b.call("account", "list")
    out = b.call("account", "test", "Work", code=1, env={"FAKE_PROBE": "429"})
    assert "out of quota" in out and "needs a check" in b.call("account", "list"), out
    assert "Work works" in b.call("account", "test", "Work")
    assert "needs a check" not in b.call("account", "list")
    assert "Main account works" in b.call("account", "test", "main")
    assert " cred= none " in b.lines()[-1], b.lines()
    b.call("auto", "on", code=1)
    assert "Key works" in b.call("account", "test", "Key")
    assert " cred= ANTHROPIC_API_KEY " in b.lines()[-1], b.lines()
    # claude -p never asks whether to use the key, so this does not prove that a session will use it.
    b.call("auto", "on", code=1)
    b.call("use", "Key")
    t = b.term("run")
    line = b.started(t, len([l for l in b.lines() if l.startswith("pid=")]) + 1)
    hook(b, line, "statusLine", low(50))
    b.call("account", "test", "Key")
    assert "Claude does not use this key" in b.call("account", "list"), "the test hid that sessions do not use the key"
    assert b.finish(t) == 0
    b.call("use", "main")
    count = len(b.lines())
    out = b.call("account", "test", "Work", code=1, env={"ANTHROPIC_BASE_URL": "http://x"})
    assert "ANTHROPIC_BASE_URL" in out and len(b.lines()) == count, out
    # The app is started by Finder, whose PATH has no claude in it.
    os.makedirs(b.home + "/.local/bin")
    os.symlink(ROOT + "/core/tests/e2e/fakes/claude", b.home + "/.local/bin/claude")
    os.symlink(ROOT + "/core/tests/e2e/fakes/security", b.fake + "/security")
    assert "Work works" in b.call("account", "test", "Work", env={"PATH": b.fake + ":/usr/bin:/bin"})
    assert b.sessions() == []


def a_test_of_a_replaced_token_proves_nothing(b):
    b.add("Work", "token", TOKEN)
    t = b.term("account", "test", "Work", env={"FAKE_PROBE": "slow"})
    t.until(lambda: b.lines(), "the test to start")
    r = subprocess.run([BATON, "account", "token", "Work", "--stdin"], input="sk-ant-oat01-CANARYnew123", capture_output=True, text=True, env=b.env)
    assert r.returncode == 0, r
    assert t.wait() == 1 and "the account has just changed" in t.text(), t.text()
    assert not json.loads(b.call("status", "--json"))["accounts"][1]["proven"]


def a_missing_claude_is_named(b):
    os.symlink(ROOT + "/core/tests/e2e/fakes/security", b.fake + "/security")
    env = {"PATH": b.fake + ":/usr/bin:/bin", "HOME": b.home}
    out = b.call("account", "test", "main", code=1, env=env)
    if not any(os.path.exists(p + "/claude") for p in ("/opt/homebrew/bin", "/usr/local/bin")):
        assert "the claude command was not found" in out, out


def with_app(b, name="Baton"):
    """A copy of the app with the real command in it, set up the way the app does it."""
    app = b.dir + "/Applications/" + name + ".app"
    os.makedirs(app + "/Contents/Helpers")
    shutil.copy(BATON, app + "/Contents/Helpers/baton")
    b.write(b.home + "/.zshrc", "A=1\n")
    b.call("shell", "on", env={"SHELL": "/bin/zsh"}, program=app + "/Contents/Helpers/baton")
    # The wait before the cleaning up is not worth a real one here.
    b.write(b.dir + "/quick/sleep", "#!/bin/sh\n")
    os.chmod(b.dir + "/quick/sleep", 0o755)
    b.env["PATH"] = b.dir + "/quick:" + b.env["PATH"]
    b.env["SHELL"] = "/bin/zsh"
    return app


def setup_left(b):
    found = [p for p in ("/.local/bin/baton", "/.local/share/baton/bin", "/.local/share/baton/versions") if os.path.lexists(b.home + p)]
    return found + (["/.zshrc"] if "baton" in open(b.home + "/.zshrc").read() else [])


def uninstalling_keeps_the_accounts(b):
    if not os.path.exists("/bin/zsh"):
        return
    app = with_app(b)
    b.add("Work", "token", TOKEN)
    b.call("uninstall", program=app + "/Contents/Helpers/baton")
    assert setup_left(b) == [] and open(b.home + "/.zshrc").read() == "A=1\n", setup_left(b)
    status = json.loads(b.call("status", "--json"))
    assert [a["name"] for a in status["accounts"]][1:] == ["Work"] and len(os.listdir(b.fake + "/keychain")) == 1
    assert not status["shell_chosen"], "the app would not set itself up when it is installed again"


def uninstalling_everything_leaves_nothing(b):
    if not os.path.exists("/bin/zsh"):
        return
    with_app(b)
    b.add("Work", "token", TOKEN)
    b.call("use", "Work")
    b.call("mcp", "profile-add", "A")
    b.call("mcp", "add", "A", "jira")
    b.call("mcp", "login", "jira-a")
    t = b.term("run")
    b.started(t)
    assert "running" in b.call("uninstall", "--all", code=1)
    assert len(os.listdir(b.fake + "/keychain")) == 1 and "/.zshrc" in setup_left(b), "a refused removal changed something"
    assert b.finish(t) == 0
    b.call("uninstall", "--all")
    assert setup_left(b) == [] and os.listdir(b.fake + "/keychain") == [] and os.listdir(b.fake + "/mcp") == []
    for left in ("/.config/baton", "/.local/state/baton", "/.local/share/baton"):
        assert not os.path.exists(b.home + left), left


def a_deleted_app_takes_its_setup_along(b):
    if not os.path.exists("/bin/zsh"):
        return
    app = with_app(b)
    b.add("Work", "token", TOKEN)
    baton = b.home + "/.local/bin/baton"
    b.call("shell", "leave", program=baton)
    assert len(setup_left(b)) == 4, "removed while the app is there"
    t = b.term("run", program=baton)
    b.started(t)
    shutil.rmtree(app)
    r = subprocess.run(["/bin/zsh", "-ic", "true"], stdin=subprocess.DEVNULL, capture_output=True, text=True, env=b.env, timeout=20)
    assert r.returncode == 0, r
    until(lambda: setup_left(b) == ["/.local/share/baton/versions"], "the setup to go, except what the running session needs")
    assert open(b.home + "/.zshrc").read() == "A=1\n"
    until(lambda: os.path.exists(b.fake + "/osascript.log"), "the notice")
    assert b.finish(t) == 0
    until(lambda: setup_left(b) == [], "the rest to go after the session")
    assert len(os.listdir(b.fake + "/keychain")) == 1, "the token was deleted without asking"
    assert open(b.fake + "/osascript.log").read().count("\n") == 1, "said twice"


def a_setup_without_an_app_or_with_another_copy_stays(b):
    if not os.path.exists("/bin/zsh"):
        return
    env = {"SHELL": "/bin/zsh"}
    b.write(b.home + "/.zshrc", "")
    b.call("shell", "on", env=env)
    b.call("shell", "leave", env=env)
    assert len(setup_left(b)) == 4, "a setup made without the app was removed"
    b.call("shell", "off", env=env)
    first, second = with_app(b), with_app(b, "Second")
    shutil.rmtree(second)
    b.call("shell", "leave")
    assert len(setup_left(b)) == 4, "removed although another copy of the app is there"
    shutil.rmtree(first)
    # Installed again by hand, without the app.
    b.call("shell", "on")
    b.call("shell", "leave")
    assert len(setup_left(b)) == 4, "a later setup without the app was removed"


CASES = [token_account_and_exit_code, main_account_and_api_key, interrupt_reaches_only_claude, signals_stop_claude,
         killed_claude_leaves_a_sane_terminal, overrides_are_refused, missing_token_is_explained,
         disabled_hooks_only_warn, dead_sessions_are_forgotten, users_status_line_is_kept, quota_and_errors_are_listed,
         hooks_never_fail, installed_hooks_survive_an_update, the_shell_function_routes_commands, doctor_reports,
         the_app_can_drive_the_core, low_quota_warns_once, silence_uses_the_api_key_for_new_sessions, cancel_keeps_the_account,
         a_choice_during_the_dialog_wins, an_api_session_is_reminded_after_reset, an_untested_claude_pauses_auto,
         the_connection_can_be_tested, quota_can_be_refreshed, other_tools_are_watched, another_claude_sign_in_is_noticed,
         a_sign_in_during_the_dialog_spends_nothing, numbers_never_mix_through_a_signed_out_state, an_unreadable_sign_in_saves_no_number,
         a_sign_in_during_the_dialog_is_noticed_without_a_refresh, a_fallback_ends_when_another_account_signs_in,
         a_session_of_an_unknown_account_writes_no_number, sessions_alone_keep_two_accounts_apart,
         the_app_can_set_up_the_shell, another_program_can_start_claude_through_baton, each_client_gets_its_own_servers, servers_are_signed_in_to_and_removed, github_uses_the_chosen_gh_account,
         a_test_of_the_main_account_knows_whose_number_it_is, a_switch_wins_over_status_lines_in_flight, a_replaced_token_starts_without_numbers,
         a_claude_that_never_tells_who_is_signed_in_still_has_quota, a_refused_sign_in_recovers_by_itself,
         a_slow_sign_in_answer_does_not_hold_up_claude, a_tool_only_the_shell_knows_is_found_and_stays, a_test_of_a_replaced_token_proves_nothing,
         a_missing_claude_is_named, a_damaged_block_never_costs_the_users_lines, the_folder_zsh_really_reads_is_used, the_command_is_kept_up_to_date_but_never_older, the_stand_in_never_finds_itself, only_a_program_counts_as_claude, a_folder_is_known_by_more_than_its_spelling, every_kind_of_worktree_keeps_its_profile, the_callers_settings_stay_in_place_and_out_of_sight, a_signal_from_a_program_reaches_claude, a_background_job_is_not_suspended, a_failed_removal_keeps_the_connection, a_cancelled_sign_in_changes_nothing, gh_says_what_is_missing, a_newer_mcp_file_is_refused, a_nested_status_line_does_not_call_itself, a_commented_block_is_off_and_stays_off, a_rollback_takes_only_the_block, another_programs_baton_is_left_alone, only_a_sure_email_is_shown, a_worktree_inside_its_repo_keeps_the_closest_profile,
         uninstalling_keeps_the_accounts, uninstalling_everything_leaves_nothing, a_deleted_app_takes_its_setup_along, a_setup_without_an_app_or_with_another_copy_stays]

failed = 0
ran = [c for c in CASES if ONLY in c.__name__]
for case in ran:
    box = Box()
    try:
        before = hashlib.sha256(open(box.settings, "rb").read()).hexdigest()
        case(box)
        box.check_private()
        if case not in (overrides_are_refused, disabled_hooks_only_warn, users_status_line_is_kept, doctor_reports, a_nested_status_line_does_not_call_itself):
            assert hashlib.sha256(open(box.settings, "rb").read()).hexdigest() == before, "settings.json changed"
        print("ok   " + case.__name__)
    except Exception as e:
        failed += 1
        print("FAIL %s: %s %s" % (case.__name__, type(e).__name__, str(e)[:600]))
    finally:
        box.write(box.exit, "0")
        time.sleep(0.15)
        shutil.rmtree(box.dir)
print("%d passed, %d failed" % (len(ran) - failed, failed))
sys.exit(1 if failed else 0)
