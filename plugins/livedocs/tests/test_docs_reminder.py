"""Tests for the docs reminder hook.

Each test feeds the script a hook payload on stdin, the way Claude Code does,
and checks what it prints. Standard library only:

    python3 -m unittest discover -s plugins/livedocs/tests
"""
import json
import os
import pathlib
import shutil
import subprocess
import tempfile
import time
import unittest
from concurrent.futures import ThreadPoolExecutor

PLUGIN = pathlib.Path(__file__).resolve().parents[1]
SCRIPT = PLUGIN / "scripts" / "docs-reminder.sh"
# macOS ships bash 3.2; test with it even when a newer bash comes first on PATH.
BASH = "/bin/bash"

DOCS = [
    "https://code.claude.com/docs/en/hooks.md",
    "https://code.claude.com/docs",
    "https://code.claude.com/docs/llms.txt",
    "https://platform.claude.com/docs/en/api/messages",
    "https://platform.claude.com/llms.txt",
    "https://docs.claude.com/en/docs/claude-code/hooks",
    "https://docs.anthropic.com/en/api/messages",
    "https://docs.anthropic.com",
]
HOOKS = DOCS[0]


def bash(command, session="s1"):
    return {
        "session_id": session,
        "cwd": "/work",
        "hook_event_name": "PreToolUse",
        "tool_name": "Bash",
        "tool_input": {"command": command, "description": "Run it"},
    }


def webfetch(url, session="s1", prompt="Summarize"):
    return {
        "session_id": session,
        "hook_event_name": "PreToolUse",
        "tool_name": "WebFetch",
        "tool_input": {"url": url, "prompt": prompt},
    }


class HookCase(unittest.TestCase):
    def setUp(self):
        self.tmp = pathlib.Path(tempfile.mkdtemp(prefix="docs reminder "))
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        self.data = self.tmp / "plugin data"
        self.notes = self.data / "docs-reminder"

    def run_hook(self, payload, data=None, script=SCRIPT, env=None):
        """Return the decision object, or None when the hook stayed silent."""
        if not isinstance(payload, (str, bytes)):
            payload = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
        if isinstance(payload, str):
            payload = payload.encode()
        if env is None:
            env = {"PATH": "/usr/bin:/bin", "CLAUDE_PLUGIN_DATA": str(data or self.data)}
        proc = subprocess.run(
            [BASH, str(script)], input=payload, capture_output=True, timeout=10, env=env
        )
        self.assertEqual(proc.returncode, 0)
        self.assertEqual(proc.stderr, b"")
        if not proc.stdout:
            return None
        out = json.loads(proc.stdout)["hookSpecificOutput"]
        self.assertEqual(out["hookEventName"], "PreToolUse")
        self.assertEqual(out["permissionDecision"], "deny")
        return out

    def fresh(self, payload):
        """Run in a session that has not been reminded yet."""
        shutil.rmtree(self.data, ignore_errors=True)
        return self.run_hook(payload)

    def assertReminds(self, payload):
        self.assertIsNotNone(self.fresh(payload), payload)

    def assertSilent(self, payload):
        self.assertIsNone(self.fresh(payload), payload)
        self.assertFalse(self.notes.exists(), "a call that passes must leave no note")


class Reminds(HookCase):
    def test_every_host_with_each_program(self):
        for url in DOCS:
            for payload in (bash(f"curl -sL {url}"), bash(f"wget -qO- '{url}'"), webfetch(url)):
                with self.subTest(payload=payload["tool_input"]):
                    self.assertReminds(payload)

    def test_reason_names_the_alternatives_and_the_way_through(self):
        reason = self.fresh(webfetch(HOOKS))["permissionDecisionReason"]
        for part in ("livedocs:look-up", "fetch_docs", "again"):
            self.assertIn(part, reason)
        self.assertLess(len(reason), 500)

    def test_shapes_of_a_command(self):
        for command in (
            f'curl -s "{HOOKS}" | head -50',
            f"cd /tmp && curl -fsSL {HOOKS} -o hooks.md",
            f"cd /tmp\ncurl -s {HOOKS}",
            f"curl -s \\\n  {HOOKS}",
            f"curl -s 2>&1 {HOOKS}",
            f"curl --url={HOOKS}",
            "curl -s code.claude.com/docs/en/hooks.md",
            f"/usr/bin/curl {HOOKS}",
            f"LC_ALL=C timeout -k 5 20 curl {HOOKS}",
            f'curl -A "it\'s; me" {HOOKS}',
            f"for p in hooks skills; do curl -s https://code.claude.com/docs/en/$p.md; done",
            f'page="$(curl -s {HOOKS})"; echo "$page"',
            f"grep -c x <(curl -s {HOOKS})",
            f"echo `curl -s {HOOKS}`",
            f"curl https://example.com {HOOKS}?plain=1#top",
            f"echo 文件 && curl -s {HOOKS}",
        ):
            with self.subTest(command=command):
                self.assertReminds(bash(command))

    def test_json_with_spaces_after_the_colons(self):
        self.assertIsNotNone(self.run_hook(json.dumps(bash(f"curl {HOOKS}"), indent=2)))


class StaysSilent(HookCase):
    def test_address_only_in_text(self):
        for command in (
            f"git commit -m 'read it with curl {HOOKS}'",
            f'git commit -m "docs: say \\"curl {HOOKS}\\""',
            f"echo curl {HOOKS}",
            f"grep -rn 'curl {HOOKS}' .",
            f"grep -rn {HOOKS} . && curl -s https://example.com",
            f"curl -s https://example.com | grep {HOOKS}",
            f"curl -s https://example.com # see {HOOKS}",
            f"curl -H 'Referer: {HOOKS}' https://example.com",
            f"cat > notes.md <<'END'\ncurl {HOOKS}\nEND",
            f"which curl; open {HOOKS}",
            f"curl -o code.claude.com.html https://example.com",
        ):
            with self.subTest(command=command):
                self.assertSilent(bash(command))

    def test_other_addresses(self):
        for url in (
            "https://example.com/docs",
            "https://code.claude.com/",
            "https://code.claude.com/docsearch",
            "https://platform.claude.com/settings/billing",
            "https://claude.com/docs/plugins/build",
            "https://docs.claude.com.example.org/en",
            "https://mydocs.anthropic.com/en",
            f"https://example.com/?next={HOOKS}",
        ):
            for payload in (bash(f"curl {url}"), webfetch(url, prompt=f"compare with {HOOKS}")):
                with self.subTest(payload=payload["tool_input"]):
                    self.assertSilent(payload)

    def test_calls_to_the_api(self):
        body = json.dumps({"messages": [{"role": "user", "content": f"curl {HOOKS}"}]})
        self.assertSilent(bash(f"curl https://api.anthropic.com/v1/messages -d '{body}'"))
        self.assertSilent(bash(f"curl https://api.anthropic.com/v1/models # {HOOKS}"))

    def test_other_tools(self):
        for tool in ("mcp__plugin_livedocs_livedocs__fetch_docs", "Write", "WebSearch"):
            payload = webfetch(HOOKS)
            payload["tool_name"] = tool
            with self.subTest(tool=tool):
                self.assertSilent(payload)


class OncePerSession(HookCase):
    def test_second_call_passes(self):
        self.assertIsNotNone(self.run_hook(bash(f"curl {HOOKS}")))
        self.assertIsNone(self.run_hook(bash(f"curl {HOOKS}")))
        self.assertIsNone(self.run_hook(webfetch(DOCS[3])))

    def test_another_session_is_reminded(self):
        self.assertIsNotNone(self.run_hook(bash(f"curl {HOOKS}", "a")))
        self.assertIsNotNone(self.run_hook(bash(f"curl {HOOKS}", "b")))
        self.assertIsNone(self.run_hook(bash(f"curl {HOOKS}", "a")))

    def test_calls_at_the_same_time_give_one_reminder(self):
        # A command with both curl and wget starts the script twice.
        with ThreadPoolExecutor(8) as pool:
            results = list(pool.map(self.run_hook, [bash(f"curl {HOOKS}")] * 8))
        self.assertEqual(sum(r is not None for r in results), 1)

    def test_note_holds_only_the_session_id(self):
        self.run_hook(bash(f"curl {HOOKS}", "0f3c-9a"))
        notes = [p for p in self.data.rglob("*") if p.is_file()]
        self.assertEqual([p.name for p in notes], ["0f3c-9a"])
        self.assertEqual(notes[0].read_bytes(), b"")

    def test_old_notes_are_removed(self):
        self.notes.mkdir(parents=True)
        for name, days in (("old", 40), ("recent", 2)):
            (self.notes / name).touch()
            when = time.time() - days * 86400
            os.utime(self.notes / name, (when, when))
        self.run_hook(bash(f"curl {HOOKS}", "new"))
        self.assertEqual(sorted(p.name for p in self.notes.iterdir()), ["new", "recent"])


class NeverBreaks(HookCase):
    def test_broken_input(self):
        good = json.dumps(bash(f"curl {HOOKS}"))
        no_session = bash(f"curl {HOOKS}")
        del no_session["session_id"]
        for payload in (
            "",
            "not json curl https://code.claude.com/docs",
            good[: good.index("hooks.md")],
            "[]",
            b"\xff\xfe\x00 curl code.claude.com/docs",
            no_session,
            bash(f"curl {HOOKS}", session="../../escape"),
            bash(f"curl {HOOKS}", session=""),
            {**bash(""), "tool_input": {"command": ["curl", HOOKS]}},
            {**bash(""), "tool_input": None},
            bash(f"curl 'unclosed {HOOKS}"),
        ):
            with self.subTest(payload=payload):
                self.assertIsNone(self.run_hook(payload))

    def test_long_commands_stay_quick(self):
        for size in (7_500, 30_000, 400_000):
            start = time.monotonic()
            self.fresh(bash("echo '" + "x y;" * (size // 4) + f"' && curl {HOOKS}"))
            with self.subTest(size=size):
                self.assertLess(time.monotonic() - start, 1)

    def test_no_data_directory(self):
        self.assertIsNone(self.run_hook(bash(f"curl {HOOKS}"), env={"PATH": "/usr/bin:/bin"}))

    def test_data_path_is_a_file(self):
        self.data.write_text("")
        self.assertIsNone(self.run_hook(bash(f"curl {HOOKS}")))

    @unittest.skipIf(os.geteuid() == 0, "root can write anywhere")
    def test_unwritable_directory(self):
        self.data.mkdir()
        self.data.chmod(0o500)
        self.addCleanup(self.data.chmod, 0o700)
        self.assertIsNone(self.run_hook(bash(f"curl {HOOKS}")))

    @unittest.skipIf(os.geteuid() == 0, "root can write anywhere")
    def test_unwritable_notes(self):
        self.notes.mkdir(parents=True)
        self.notes.chmod(0o500)
        self.addCleanup(self.notes.chmod, 0o700)
        self.assertIsNone(self.run_hook(bash(f"curl {HOOKS}")))

    def test_no_programs_on_the_path(self):
        self.notes.mkdir(parents=True)
        env = {"PATH": "/nonexistent", "CLAUDE_PLUGIN_DATA": str(self.data)}
        self.assertIsNotNone(self.run_hook(bash(f"curl {HOOKS}"), env=env))

    def test_plugin_path_with_a_space(self):
        copy = self.tmp / "my plugins" / "docs-reminder.sh"
        copy.parent.mkdir()
        shutil.copy(SCRIPT, copy)
        self.assertIsNotNone(self.run_hook(bash(f"curl {HOOKS}"), script=copy))


class Registration(unittest.TestCase):
    """hooks.json starts the script only for calls it could remind about."""

    def test_hooks_json(self):
        groups = json.loads((PLUGIN / "hooks" / "hooks.json").read_text())["hooks"]
        self.assertEqual(list(groups), ["PreToolUse"])
        found = []
        for group in groups["PreToolUse"]:
            for hook in group["hooks"]:
                self.assertEqual(hook["command"], "bash")
                self.assertEqual(hook["args"], ["${CLAUDE_PLUGIN_ROOT}/scripts/docs-reminder.sh"])
                self.assertLessEqual(hook["timeout"], 10)
                found.append((group["matcher"], hook.get("if")))
        self.assertEqual(
            found, [("Bash", "Bash(curl *)"), ("Bash", "Bash(wget *)"), ("WebFetch", None)]
        )


if __name__ == "__main__":
    unittest.main()
