"""Check the generated and authored ZCode agent files without reading a user installation."""
import json
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
import build_codex_agents as codex  # noqa: E402
import build_zcode_agents as build  # noqa: E402

TARGET = ROOT / "zcode-skills/agent-definitions"
PLAN = json.loads((TARGET / "source.json").read_text(encoding="utf-8"))
EDITORS = {"Edit", "Write"}


def fields_of(name):
    return build.zcode_fields((TARGET / f"{name}.md").read_text(encoding="utf-8"))[0]


def tools_of(name):
    return {spec.strip() for spec in fields_of(name).get("tools", "").split(",") if spec.strip()}


class ZCodeAgents(unittest.TestCase):
    def test_committed_files_match_the_generator(self):
        result = subprocess.run(
            [sys.executable, "-B", str(ROOT / "scripts/build_zcode_agents.py"), "--check"],
            capture_output=True, text=True, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        workers = sorted(p.stem for p in TARGET.glob("*.md") if p.name != "README.md")
        self.assertEqual(workers, sorted([*PLAN["agents"], *PLAN["authored"]]))

    def test_generated_files_parse_back_to_the_source(self):
        for name, entry in PLAN["agents"].items():
            with self.subTest(name=name):
                text = (build.SOURCE / f"{name}.md").read_text(encoding="utf-8")
                for item in entry.get("replacements", []):
                    text = text.replace(item["old"], item["new"])
                fields, body = codex.split_definition(text)
                zfields, zbody = build.zcode_fields((TARGET / f"{name}.md").read_text(encoding="utf-8"))
                color = entry.get("color", fields.get("color"))
                self.assertEqual(zbody, body)
                self.assertEqual(zfields, {
                    "name": name,
                    "description": fields["description"],
                    "model": entry.get("model", PLAN["defaults"]["model"]),
                    "thoughtLevel": entry.get("thoughtLevel", fields.get("effort", PLAN["defaults"]["thoughtLevel"])),
                    "injectAgentsMd": "true",
                    **({"tools": fields["tools"]} if fields.get("tools") else {}),
                    **({"color": color} if color else {}),
                })
                # review-specialist returns a packet headed ROLE:, the others a role: line.
                self.assertIn(name, body)

    def test_generated_text_has_no_claude_only_or_retired_wording(self):
        for name in PLAN["agents"]:
            with self.subTest(name=name):
                text = (TARGET / f"{name}.md").read_text(encoding="utf-8")
                for stale in ("Claude", "CLAUDE_CONFIG_DIR", "sonnet", "opus", "haiku", "chief-operator", "OneDrive", "superpowers:"):
                    self.assertNotIn(stale, text)
        system_fixer = (TARGET / "system-fixer.md").read_text(encoding="utf-8")
        self.assertIn("MACHINE_CODE_ROOT", system_fixer)
        # The home the sync projects into: DevHome\state\zcode below the code root.
        self.assertIn("`DevHome\\state\\zcode` folder below\n  `MACHINE_CODE_ROOT`", system_fixer)

    def test_authored_workers_are_valid_and_disjoint_from_the_generated_set(self):
        self.assertTrue(set(PLAN["authored"]).isdisjoint(PLAN["agents"]))
        for name in PLAN["authored"]:
            with self.subTest(name=name):
                build.check_authored(name)

    def test_read_only_workers_cannot_edit_and_the_document_editors_can(self):
        for name in ("adversarial-critic", "code-reviewer", "doc-auditor", "doc-critic", "research-scout", "review-specialist"):
            with self.subTest(name=name):
                self.assertTrue(tools_of(name))
                self.assertFalse(EDITORS & tools_of(name))
        for name in ("doc-merger", "doc-pruner", "doc-refiner"):
            with self.subTest(name=name):
                self.assertTrue(EDITORS <= tools_of(name))
        self.assertEqual(fields_of("builder").get("tools", ""), "")

    def test_every_worker_name_is_its_file_name_and_every_tool_exists_in_zcode(self):
        for path in (p for p in TARGET.glob("*.md") if p.name != "README.md"):
            with self.subTest(name=path.name):
                fields, body = build.zcode_fields(path.read_text(encoding="utf-8"))
                self.assertEqual(fields["name"], path.stem)
                build.check_tool_names(path.stem, fields.get("tools", ""))
                self.assertRegex(fields["model"], r"\Aaccount:[^/\s]+/GLM-[0-9A-Za-z.-]+\Z")
                self.assertIn(path.stem, body)
                self.assertRegex(" ".join(body.split()), r"subagents")

    def test_document_workers_keep_their_rules(self):
        rules = {
            "doc-refiner": ("Never rewrite a page to taste", "incoming anchor", "git show <revision>:<path>",
                            "size limit", "Never turn a reading into an approval", "doc-pruner", "doc-critic"),
            "doc-pruner": ("Never age what holds now", "Under 6 months", "18 months or over", "recovery line",
                           "git cat-file -e", "without a revision to cite, nothing would keep the"),
            "doc-merger": ("Without one of these, change nothing and return a proposal", "git grep", "recovery line",
                           "Fix the index", "three or more pages link to it"),
            "doc-critic": ("ACCEPT | REJECT | BLOCKED", "counterexample", "under six months", "Never manufacture a defect",
                           "Never substitute another diff"),
            "doc-auditor": ("`unverified`, never `wrong`", "`dirty`", "Report every critical and high finding",
                            "You are the survey, not the fix", "refine ledger"),
            "code-reviewer": ("Cap: 8", "correctness", "error-handling", "simplicity", "security", "tests",
                              "never substitute another diff"),
        }
        # A new authored worker needs its rules here before it ships.
        self.assertEqual(set(rules), set(PLAN["authored"]))
        for name, terms in rules.items():
            with self.subTest(name=name):
                body = " ".join((TARGET / f"{name}.md").read_text(encoding="utf-8").split())
                for term in terms:
                    self.assertIn(" ".join(term.split()), body)

    def test_zcode_fields_follow_the_zcode_parser(self):
        text = "---\r\n# a comment\r\nname: sample\r\ndescription: \"keeps \\\"escapes\\\"\"\r\ninjectAgentsMd: true\r\n---\r\n# Body\r\nline\r\n"
        fields, body = build.zcode_fields(text)
        self.assertEqual(fields, {"name": "sample", "description": 'keeps \\"escapes\\"', "injectAgentsMd": "true"})
        self.assertEqual(body, "# Body\nline\n")
        with self.assertRaisesRegex(ValueError, "no frontmatter"):
            build.zcode_fields("# Body only\n")
        with self.assertRaisesRegex(ValueError, "unterminated frontmatter"):
            build.zcode_fields("---\nname: sample\n")
        with self.assertRaisesRegex(ValueError, "unreadable frontmatter line"):
            build.zcode_fields("---\nname: sample\n- not a key\n---\n")

    def test_descriptions_that_zcode_would_mangle_are_refused(self):
        for value in ('a "quoted" word', "back\\slash", "line\nbreak", "tab\there"):
            with self.subTest(value=value), self.assertRaisesRegex(ValueError, "one line without quotes or backslashes"):
                build.check_description("sample", value)
        with self.assertRaisesRegex(ValueError, "no description"):
            build.check_description("sample", "  ")

    def test_unknown_tools_levels_and_replacements_are_refused(self):
        with self.assertRaisesRegex(ValueError, "no tool named 'Nope'"):
            build.check_tool_names("sample", "Read, Nope")
        with self.assertRaisesRegex(ValueError, "unsupported thought level"):
            build.check_selection("sample", "account:plan/GLM-5.4", "ultra", "")
        with self.assertRaisesRegex(ValueError, "unsupported color"):
            build.check_selection("sample", "account:plan/GLM-5.4", "high", "maroon")
        with self.assertRaisesRegex(ValueError, "found 0 times"):
            build.render("builder", {"replacements": [{"old": "text that is not in the source", "new": "x"}]}, PLAN["defaults"])
        with self.assertRaisesRegex(ValueError, "found [2-9] times"):
            build.render("builder", {"replacements": [{"old": "builder", "new": "x"}]}, PLAN["defaults"])


if __name__ == "__main__":
    unittest.main()
