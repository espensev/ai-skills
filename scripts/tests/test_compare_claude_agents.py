"""Read-only CLI checks for the authored Claude agent definitions."""

import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts" / "compare_claude_agents.py"
SOURCE = ROOT / "claude-skills" / "agent-definitions"
NAMES = {
    "adversarial-critic",
    "builder",
    "qa-engineer",
    "research-scout",
    "review-specialist",
    "system-fixer",
}


class CompareClaudeAgentsTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.config = Path(tmp.name)
        self.agents = self.config / "agents"

    def compare(self, config):
        env = os.environ.copy()
        if config is None:
            env.pop("CLAUDE_CONFIG_DIR", None)
        else:
            env["CLAUDE_CONFIG_DIR"] = str(config)
        return subprocess.run(
            [sys.executable, str(SCRIPT)],
            check=False,
            cwd=self.config,
            env=env,
            text=True,
            capture_output=True,
        )

    def test_matches_ignore_crlf_readme_and_unrelated_files(self):
        self.agents.mkdir()
        for name in NAMES:
            data = (SOURCE / f"{name}.md").read_bytes().replace(b"\r\n", b"\n")
            (self.agents / f"{name}.md").write_bytes(data.replace(b"\n", b"\r\n"))
        (self.agents / "local-only.md").write_bytes(b"unrelated")
        result = self.compare(self.config)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertCountEqual(
            result.stdout.splitlines(), [f"match\t{name}.md" for name in NAMES]
        )

    def test_drift_reports_filenames_only_and_preserves_files(self):
        self.agents.mkdir()
        changed = self.agents / "builder.md"
        changed.write_bytes(b"local changes")
        result = self.compare(self.config)
        self.assertEqual(result.returncode, 1, result.stderr)
        expected = [f"missing\t{name}.md" for name in NAMES - {"builder"}]
        self.assertCountEqual(
            result.stdout.splitlines(), ["changed\tbuilder.md", *expected]
        )
        self.assertEqual(result.stderr, "")
        self.assertEqual(list(self.agents.iterdir()), [changed])
        self.assertEqual(changed.read_bytes(), b"local changes")

    def test_absent_or_relative_selector_fails_without_creating_agents(self):
        for value in (None, "", "relative"):
            with self.subTest(value=value):
                result = self.compare(value)
                self.assertEqual(result.returncode, 2)
                self.assertIn("CLAUDE_CONFIG_DIR", result.stderr)
        self.assertEqual(list(self.config.iterdir()), [])

    def test_missing_agents_directory_is_drift(self):
        result = self.compare(self.config)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertCountEqual(
            result.stdout.splitlines(), [f"missing\t{name}.md" for name in NAMES]
        )
        self.assertFalse(self.agents.exists())

    def test_invalid_config_or_non_directory_agents_is_an_error(self):
        self.agents.write_bytes(b"private")
        for selector in (self.config / "absent", self.agents, self.config):
            with self.subTest(selector=selector):
                result = self.compare(selector)
                self.assertEqual(result.returncode, 2)
                self.assertIn("CLAUDE_CONFIG_DIR", result.stderr)
                self.assertNotIn("private", result.stderr)
                self.assertEqual(result.stdout, "")
        self.assertEqual(list(self.config.iterdir()), [self.agents])
        self.assertEqual(self.agents.read_bytes(), b"private")


if __name__ == "__main__":
    unittest.main()
