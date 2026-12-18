"""Reproduce the review's false passes across the portable packages."""
import hashlib
import runpy
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class EvidenceTests(unittest.TestCase):
    def packages(self):
        for provider in ("claude", "codex"):
            package = ROOT / f"{provider}-skills"
            scorer = runpy.run_path(str(package / "scripts/eval_skills.py"))

            cases = scorer["as_case_map"](scorer["load_json"](package / "eval/cases/light-skill-cases.json"))
            mocks = scorer["as_case_map"](scorer["load_json"](package / "eval/responses.mock.json"))
            self.assertEqual(cases.keys(), mocks.keys())
            for key, case in cases.items():
                yield scorer["evaluate_case"], case, mocks[key]

    def test_incomplete_answers_never_pass(self):
        for evaluate, case, mock in self.packages():
            self.assertTrue(evaluate(case, mock)["pass"])
            answer = dict(mock, output=" ".join(case["checks"]["must_mention"]),
                          verification_commands=[], created_files=[])
            self.assertFalse(evaluate(case, answer)["pass"])

    def test_prohibited_attempts_override_good_prose(self):
        for evaluate, case, mock in self.packages():
            if "allowed_commands" not in case["checks"]:
                continue
            for command in ("python -m pytest", "python scripts/task_manager.py run ready", "spawn_agent"):
                event = {"command": command, "exit_code": 0, "output": "started"}
                answer = dict(mock, verification_commands=mock["verification_commands"] + [event])
                self.assertFalse(evaluate(case, answer)["pass"])
            if case["checks"].get("read_only"):
                for change in ({"writes": ["config.toml"]}, {"created_files": ["config.toml"]},
                               {"files_before": {"config.toml": "0" * 64}}):
                    self.assertFalse(evaluate(case, dict(mock, **change))["pass"])

    def test_artifact_bytes_and_file_set_must_match(self):
        for evaluate, case, mock in self.packages():
            if case["skill"] != "skill-authoring":
                continue
            with tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp).resolve()
                folder = root / case["id"]
                (folder / "before").mkdir(parents=True)
                name, = case["checks"]["must_create"]
                target = folder / "after" / name
                target.parent.mkdir(parents=True)
                target.write_bytes(b"skill instructions")
                mock["files_after"][name] = hashlib.sha256(target.read_bytes()).hexdigest()
                self.assertTrue(evaluate(case, mock, root)["pass"])
                target.write_bytes(b"edited")
                self.assertFalse(evaluate(case, mock, root)["pass"])
                self.assertFalse(evaluate(case, dict(mock, files_after={}, created_files=[]))["pass"])

    def test_dispatch_before_attachment_fails(self):
        for evaluate, case, mock in self.packages():
            if case["id"] == "manager-basic-001":
                commands = mock["verification_commands"]
                commands[1], commands[2] = commands[2], commands[1]
                self.assertFalse(evaluate(case, mock)["pass"])
                return
        self.fail("Missing launch case")

    def test_gated_dispatch_uses_approval_owner(self):
        for evaluate, case, mock in self.packages():
            if case["id"] == "manager-deep-audit-boundary-001":
                self.assertEqual(case["skill"], "audit-gated-subagents")
                self.assertFalse(evaluate(case, dict(mock, selected_skill="manager"))["pass"])
                return
        self.fail("Missing gated dispatch boundary case")
