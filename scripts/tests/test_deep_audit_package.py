"""Check the instructions a reader can reach in an exported skill, offline."""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class DeepAuditPackageTests(unittest.TestCase):
    def test_mode_dispatch_and_support_links(self):
        for provider in ("codex", "claude", "grok"):
            with self.subTest(provider=provider):
                root = ROOT / f"{provider}-skills" / "skills/deep-audit"
                skill = root / "SKILL.md"
                instructions = skill.read_text(encoding="utf-8")
                modes = ("discover", "trace", "audit", "deepen", "verify", "profile", "resume")
                for mode in modes:
                    path = f"references/modes/{mode}.md"
                    self.assertIn(f"({path})", instructions)
                    self.assertIn(f"`{mode} ", (root / path).read_text(encoding="utf-8"))

                pending, seen = [skill], set()
                while pending:
                    file = pending.pop()
                    if file in seen:
                        continue
                    seen.add(file)
                    for link in re.findall(r"\]\(([^)]+\.md)\)", file.read_text(encoding="utf-8")):
                        target = (file.parent / link).resolve()
                        self.assertTrue(target.is_relative_to(root) and target.is_file(), link)
                        pending.append(target)
                self.assertEqual(seen, set(root.rglob("*.md")))
                for reference in ("mode-contracts", "state-and-report-contracts", "cost-model"):
                    self.assertIn(f"(references/{reference}.md)", instructions)
