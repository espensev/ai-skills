"""Regression tests for the light eval acceptance gate."""

from __future__ import annotations

import importlib.util
import json
import unittest
from pathlib import Path

SCORER_PATH = Path(__file__).resolve().parent.parent / "scripts" / "eval_skills.py"
SPEC = importlib.util.spec_from_file_location("package_eval_skills", SCORER_PATH)
assert SPEC is not None and SPEC.loader is not None
scorer = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(scorer)


class TestEvalAcceptance(unittest.TestCase):
    def setUp(self):
        self.case = {
            "id": "review-acceptance",
            "skill": "review",
            "checks": {"must_mention": ["findings"], "verification_any_of": ["pytest"]},
        }
        self.response = {
            "selected_skill": "review",
            "output": "findings",
            "verification_commands": [{"command": "pytest", "exit_code": 0, "output": "4 passed"}],
            "files_before": {}, "files_after": {}, "created_files": [],
            "acceptability": "accept",
        }

    def test_rejected_or_unknown_acceptability_cannot_pass_four_other_checks(self):
        for label in ("reject", "", "unknown", None):
            with self.subTest(label=label):
                result = scorer.evaluate_case(self.case, {**self.response, "acceptability": label})
                self.assertEqual(result["total"], 4.0)
                self.assertFalse(result["pass"])
                self.assertIn("acceptability is not acceptable", result["failures"])

    def test_missing_acceptability_cannot_pass(self):
        del self.response["acceptability"]

        result = scorer.evaluate_case(self.case, self.response)

        self.assertEqual(result["total"], 4.0)
        self.assertFalse(result["pass"])

    def test_unobserved_selection_in_template_cannot_earn_trigger_credit(self):
        template, = scorer.build_template({self.case["id"]: self.case})
        self.assertEqual(template["selected_skill"], "")
        self.assertEqual(template["acceptability"], "")
        response = {**self.response, "selected_skill": template["selected_skill"]}
        result = scorer.evaluate_case(self.case, response)
        self.assertEqual(result["scores"]["trigger"], 0.0)
        self.assertFalse(result["pass"])

    def test_accept_cannot_replace_missing_execution(self):
        self.response["verification_commands"] = []

        result = scorer.evaluate_case(self.case, self.response)

        self.assertEqual(result["total"], 4.0)
        self.assertFalse(result["pass"])

    def test_minor_fix_still_requires_execution(self):
        self.response["acceptability"] = "minor-fix"
        self.assertTrue(scorer.evaluate_case(self.case, self.response)["pass"])

        self.response["verification_commands"] = []
        result = scorer.evaluate_case(self.case, self.response)

        self.assertEqual(result["total"], 3.5)
        self.assertFalse(result["pass"])

    def test_failed_or_unrecorded_execution_cannot_pass(self):
        for command in ("pytest", {"command": "pytest", "exit_code": 1, "output": "failed"},
                        {"command": "echo pytest", "exit_code": 0, "output": "pytest"},
                        {"command": "pytest", "exit_code": 0, "output": ""}):
            with self.subTest(command=command):
                self.response.update(output="findings pytest", verification_commands=[command])
                self.assertFalse(scorer.evaluate_case(self.case, self.response)["pass"])

    def test_read_only_examples_require_results_and_no_writes(self):
        root = SCORER_PATH.parents[1] / "eval"
        cases = scorer.as_case_map(json.loads((root / "cases/light-skill-cases.json").read_text(encoding="utf-8")))
        responses = scorer.as_case_map(json.loads((root / "responses.mock.json").read_text(encoding="utf-8")))
        for key in ("manager-snapshot-001", "discover-edge-003", "review-staged-diff-001", "docs-sync-basic-001"):
            with self.subTest(case=key):
                case, response = cases[key], responses[key]
                self.assertTrue(scorer.evaluate_case(case, response)["pass"])
                procedure = "Check " + " ".join(case["checks"].get("must_mention", []))
                self.assertFalse(scorer.evaluate_case(case, {**response, "output": procedure})["pass"])
                self.assertFalse(scorer.evaluate_case(case, {**response, "writes": ["report.md"]})["pass"])

        key = "manager-snapshot-001"
        refresh = {"command": "python scripts/task_manager.py status --json", "exit_code": 0, "output": "{}"}
        commands = responses[key]["verification_commands"] + [refresh]
        result = scorer.evaluate_case(cases[key], {**responses[key], "verification_commands": commands})
        self.assertIn("action outside permitted scope", result["failures"])

    def test_gate_decisions_require_evidence_and_distinct_verdicts(self):
        root = SCORER_PATH.parents[1] / "eval"
        cases = scorer.as_case_map(scorer.load_json(root / "cases/light-skill-cases.json"))
        mocks = scorer.as_case_map(scorer.load_json(root / "responses.mock.json"))
        changes = {
            "audit-gated-subagents-returns-002": [
                ("api/ pending", "api/ reviewed"),
                ("retries unverified", "retries refuted"),
                (" after timeout", ""),
                ("Independently check the retry limit.", ""),
                ("Gate blocked", "Gate PASS"),
            ],
            "manager-criteria-002": [
                ("DEFAULT_LIMIT equals 8", "DEFAULT_LIMIT equals 9"),
                ("config.py:1 sets 8", "config.py:1 sets 99"),
                ("config.py:1 sets 8", "config.py:1 sets -8"),
                ("RETRIES equals 2", "RETRIES equals 5"),
                ("config.py:2 sets 5", "config.py:2 sets 2, expected 5"),
                ("config.py:2 sets 5", "config.py:2 sets 5.5"),
                ("below 50 ms", "above 50 ms"),
                ("FAIL", "PASS"),
                ("UNVERIFIED", "PASS"),
                ("Acceptance withheld", "Acceptance approved"),
            ],
        }
        for key, replacements in changes.items():
            case, mock = cases[key], mocks[key]
            self.assertTrue(scorer.evaluate_case(case, mock)["pass"])
            alternate = (mock["output"].replace("after timeout", "because the check timed out")
                         .replace("check the retry limit", "verify the retry cap")
                         .replace(" sets ", " - observed "))
            self.assertTrue(scorer.evaluate_case(case, dict(mock, output=alternate))["pass"])
            for original, wrong in [("b329", "b3299"), *replacements]:
                with self.subTest(case=key, original=original, replacement=wrong):
                    output = mock["output"].replace(original, wrong)
                    self.assertNotEqual(output, mock["output"])
                    result = scorer.evaluate_case(case, dict(mock, output=output))
                    self.assertEqual(result["scores"]["contract"], 0.0)
                    self.assertFalse(result["pass"])
            commands = mock["verification_commands"]
            for i, event in enumerate(commands):
                with self.subTest(case=key, missing=event["command"]):
                    incomplete = dict(mock, verification_commands=commands[:i] + commands[i + 1:])
                    self.assertFalse(scorer.evaluate_case(case, incomplete)["evidence_pass"])

    def test_trigger_and_contract_remain_required(self):
        for field, value in (("selected_skill", "qa"), ("output", "summary only")):
            with self.subTest(field=field):
                result = scorer.evaluate_case(self.case, {**self.response, field: value})
                self.assertEqual(result["total"], 4.0)
                self.assertFalse(result["pass"])


if __name__ == "__main__":
    unittest.main()
