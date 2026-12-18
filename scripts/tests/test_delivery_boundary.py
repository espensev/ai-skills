"""Exercise the documented Git boundary in an independent repository."""
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class DeliveryBoundary(unittest.TestCase):
    def test_provider_guides_require_path_and_hunk_checks(self):
        for provider in ("claude", "codex", "grok"):
            guide = (ROOT / f"{provider}-skills/skills/land/SKILL.md").read_text(encoding="utf-8")
            self.assertIn("git --literal-pathspecs commit --only", guide)
            self.assertIn("mixed ownership", guide)
            self.assertIn("git diff --binary", guide)
            self.assertNotIn("Stage all changes", guide)
            self.assertNotRegex(guide, r"git add [^\n]*\*")

    def test_path_commit_preserves_pre_staged_and_mixed_work(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)

            def git(*args):
                return subprocess.check_output(
                    ["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                     "-c", "commit.gpgSign=false", "-c", "core.autocrlf=false", *args], cwd=root)

            git("init", "-q")
            mixed = root / "mixed"
            owned = root / "owned[1]"
            mixed.write_bytes(b"base\n" * 20)
            owned.write_bytes(b"old\n")
            git("--literal-pathspecs", "add", "--", "mixed", owned.name)
            git("commit", "-qm", "base")
            mixed.write_bytes(b"staged\n" + mixed.read_bytes())
            git("add", "mixed")
            mixed.write_bytes(mixed.read_bytes() + b"unstaged\n")
            before = (git("diff", "--cached"), git("diff"), mixed.read_bytes())
            owned.write_bytes(b"new\n")
            approved = git("--literal-pathspecs", "diff", "--binary", "HEAD", "--", owned.name)
            git("--literal-pathspecs", "commit", "--only", "-qm", "task", "--", owned.name)
            self.assertEqual(approved, git("diff", "--binary", "HEAD^", "HEAD"))
            self.assertEqual(before, (git("diff", "--cached"), git("diff"), mixed.read_bytes()))
