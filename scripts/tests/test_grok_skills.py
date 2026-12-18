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

    def test_expert_team_crew(self):
        folder = SKILLS / "expert-team"
        header, body = (folder / "SKILL.md").read_text(encoding="utf-8").split("\n---\n", 1)
        folded = re.search(r"^description: >\n((?:  .+\n?)+)", header, re.M).group(1)
        description = " ".join(line.strip() for line in folded.splitlines())
        summary, rest = description.split(" Use when ", 1)
        # Grok's catalog showed 394 characters of this text in recorded sessions.
        self.assertLessEqual(len(summary), 100)
        self.assertLessEqual(len(description), 370)
        self.assertIn("Do not use", rest)
        for name in re.findall(r"`references/([a-z]+\.md)`", body):
            self.assertTrue((folder / "references" / name).is_file(), name)

        agents = ROOT / "grok-skills/agent-definitions"
        roster = (folder / "references/roster.md").read_text(encoding="utf-8")
        for name in sorted(set(re.findall(r"`(crew-[a-z]+)`", roster))):
            text = (agents / f"{name}.md").read_text(encoding="utf-8")
            self.assertTrue(text.startswith(f"---\nname: {name}\n"), name)

        # A finding is judged with `real`. A builder's change is judged with
        # `holds`, so an unread diff cannot report the passing value.
        skeptic = (agents / "crew-skeptic.md").read_text(encoding="utf-8")
        prompts = (folder / "references/prompts.md").read_text(encoding="utf-8")
        for text in (skeptic, prompts, body):
            self.assertIn("holds=unverified", text)
        self.assertIn("holds: true|false|unverified", prompts)
        self.assertIn("If the prompt requires a JSON object", skeptic)

    def test_openwork_uses_read_only_crew_and_keeps_audit_separate(self):
        folder = SKILLS / "expert-team"
        skill = (folder / "SKILL.md").read_text(encoding="utf-8")
        self.assertIn("/expert-team openwork <root>", skill)
        self.assertIn("references/openwork.md", skill)
        self.assertIn("references/audit.md", skill)
        guide = (folder / "references/openwork.md").read_text(encoding="utf-8")
        self.assertEqual(set(re.findall(r"`(crew-[a-z]+)`", guide)),
                         {"crew-scout", "crew-skeptic"})
        for name in ("crew-scout", "crew-skeptic"):
            agent = ROOT / "grok-skills/agent-definitions" / f"{name}.md"
            self.assertIn("permission_mode: plan", agent.read_text(encoding="utf-8"))
        self.assertNotRegex(guide, r"(?i)[a-z]:[\\/]|SND-PDT\d+|review-specialist|\.audit/")
        for rule in ("single-agent", "real=false", "unverified", "checkpoint"):
            self.assertIn(rule, guide.lower())
