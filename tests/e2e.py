"""End-to-end tests: the real baton binary in a real terminal, with fake helpers."""
import hashlib, json, os, pty, re, select, shutil, signal, stat, sys, tempfile, termios, time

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
        self.env = dict(clean, HOME=self.home, PATH=ROOT + "/tests/bin:" + os.environ["PATH"], TERM="xterm-256color",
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
    assert b.finish(t) == 0
    b.add("Key", "api-key", KEY)
    b.call("use", "Key")
    t = b.term("run")
    assert " cred= ANTHROPIC_API_KEY account=a" in b.started(t, 2)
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
    out = b.call("run", "--settings", "x", code=1)
    assert "--settings" in out, out
    assert b.lines() == [], "claude was started"


def missing_token_is_explained(b):
    b.add("Work", "token", TOKEN)
    b.call("use", "Work")
    shutil.rmtree(b.fake + "/keychain")
    out = b.call("run", code=1)
    assert "Không tìm thấy token của Work. Thêm lại bằng: baton account token Work" in out, out
    assert b.lines() == []


def disabled_hooks_only_warn(b):
    b.write(b.settings, '{"disableAllHooks":true}')
    t = b.term("run")
    b.started(t)
    assert "Không theo dõi được quota vì hook đang tắt" in t.text(), t.text()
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


CASES = [token_account_and_exit_code, main_account_and_api_key, interrupt_reaches_only_claude, signals_stop_claude,
         killed_claude_leaves_a_sane_terminal, overrides_are_refused, missing_token_is_explained,
         disabled_hooks_only_warn, dead_sessions_are_forgotten]

failed = 0
ran = [c for c in CASES if ONLY in c.__name__]
for case in ran:
    box = Box()
    try:
        before = hashlib.sha256(open(box.settings, "rb").read()).hexdigest()
        case(box)
        box.check_private()
        if "overrides" not in case.__name__ and "hooks" not in case.__name__:
            assert hashlib.sha256(open(box.settings, "rb").read()).hexdigest() == before, "settings.json changed"
        print("ok   " + case.__name__)
    except AssertionError as e:
        failed += 1
        print("FAIL %s: %s" % (case.__name__, str(e)[:600]))
    finally:
        box.write(box.exit, "0")
        time.sleep(0.15)
        shutil.rmtree(box.dir)
print("%d passed, %d failed" % (len(ran) - failed, failed))
sys.exit(1 if failed else 0)
