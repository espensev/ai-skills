"""Check the Grok projection without reading or launching a user installation."""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SKILLS = ROOT / "grok-skills/skills"


class GrokSkills(unittest.TestCase):
    def test_discovery_and_support_files(self):
        manifest = json.loads((ROOT / "skills-src/manifest.json").read_text(encoding="utf-8"))
        for name in manifest["generated_skills"]:
            with self.subTest(name=name):
                folder = SKILLS / name
                text = (folder / "SKILL.md").read_text(encoding="utf-8")
                self.assertTrue(text.startswith(f"---\nname: {name}\n"))
                header, body = text.split("\n---\n", 1)
                self.assertEqual(len(re.findall(r"^description: .+", header, re.M)), 1)
                self.assertNotRegex(text, r"\{\{|\}\}|\.(?:codex|claude)/skills/|\$diagnosing-bugs")
                for link in re.findall(r"\]\(([^)#]+\.md)(?:#[^)]*)?\)", body):
                    self.assertTrue((folder / link).is_file(), link)

    def test_runtime_boundaries(self):
        def read(name):
            return (SKILLS / name / "SKILL.md").read_text(encoding="utf-8")

        self.assertIn("/diagnosing-bugs", read("handoff"))
        self.assertIn("/qa", read("review"))
        self.assertIn("GROK_HOME", read("memory-management"))
        self.assertNotIn("ad_hoc/notes", read("memory-management"))
        self.assertNotIn("codex_usage_window.py", read("usage-stats"))
        self.assertTrue((SKILLS / "browser-control/cdp.mjs").is_file())
        self.assertNotIn("CODEX-INTEGRATION.md", read("browser-control"))
