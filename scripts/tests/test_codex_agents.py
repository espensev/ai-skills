"""Check the generated Codex agent files without reading a user installation."""
import json
import subprocess
import sys
import unittest
from pathlib import Path

try:
    import tomllib
except ImportError:  # Python 3.10
    tomllib = None

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
import build_codex_agents as build  # noqa: E402

TARGET = ROOT / "codex-skills/agent-definitions"
PLAN = json.loads((TARGET / "source.json").read_text(encoding="utf-8"))


class CodexAgents(unittest.TestCase):
    def test_committed_files_match_the_generator(self):
        result = subprocess.run(
            [sys.executable, "-B", str(ROOT / "scripts/build_codex_agents.py"), "--check"],
            capture_output=True, text=True, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(
            sorted(p.stem for p in TARGET.glob("*.toml")), sorted(PLAN["agents"])
        )

    @unittest.skipUnless(tomllib, "tomllib needs Python 3.11")
    def test_files_parse_back_to_the_source(self):
        for name, replacements in PLAN["agents"].items():
            with self.subTest(name=name):
                text = (build.SOURCE / f"{name}.md").read_text(encoding="utf-8")
                for item in replacements:
                    text = text.replace(item["old"], item["new"])
                fields, body = build.split_definition(text)
                parsed = tomllib.loads((TARGET / f"{name}.toml").read_text(encoding="utf-8"))
                self.assertEqual(
                    parsed,
                    {
                        "name": name,
                        "description": fields["description"],
                        "developer_instructions": body,
                    },
                )
                self.assertIn(f"role: {name}\n", body)

    def test_codex_text_has_no_claude_only_or_retired_wording(self):
        for name in PLAN["agents"]:
            with self.subTest(name=name):
                text = (TARGET / f"{name}.toml").read_text(encoding="utf-8")
                body = text.split("\n", 2)[2]
                for stale in ("Claude", "CLAUDE_CONFIG_DIR", "chief-operator", "OneDrive", "superpowers:"):
                    self.assertNotIn(stale, body)
                self.assertNotRegex(body, r"`verify` skill")
        self.assertIn("CODEX_HOME", (TARGET / "system-fixer.toml").read_text(encoding="utf-8"))

    @unittest.skipUnless(tomllib, "tomllib needs Python 3.11")
    def test_strings_survive_quotes_backslashes_and_controls(self):
        for value in ('a "quoted" word\n', 'three """ quotes\n', "back\\slash C:\\Users\\n\n", "tab\there\x01\x7f\n", 'ends with quote"\n'):
            with self.subTest(value=value):
                parsed = tomllib.loads(
                    f"d = {build.basic_string(value)}\nm = {build.multiline_string(value)}\n"
                )
                self.assertEqual(parsed, {"d": value, "m": value})

    def test_a_replacement_must_match_exactly_once(self):
        with self.assertRaisesRegex(ValueError, "found 0 times"):
            build.render("builder", [{"old": "text that is not in the source", "new": "x"}])
        with self.assertRaisesRegex(ValueError, "found [2-9]"):
            build.render("builder", [{"old": "builder", "new": "x"}])


if __name__ == "__main__":
    unittest.main()
