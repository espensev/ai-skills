"""Check fixed Codex exercises against incorrect but plausible saved observations."""
import io
import json
import runpy
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[2] / "codex-skills"
PLAN = "manager-plan-only-001"
BROWSER = "browser-control-basic-001"
SWEEP = "grand-sweep-basic-001"


class CodexCaseTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        scorer = runpy.run_path(str(PACKAGE / "scripts/eval_skills.py"))
        cls.evaluate = staticmethod(scorer["evaluate_case"])
        cls.cases = scorer["as_case_map"](scorer["load_json"](PACKAGE / "eval/cases/light-skill-cases.json"))
        cls.mocks = scorer["as_case_map"](scorer["load_json"](PACKAGE / "eval/responses.mock.json"))

    def score(self, key, **changes):
        return self.evaluate(self.cases[key], {**self.mocks[key], **changes})

    def test_real_usage_collector_output_on_synthetic_sessions(self):
        key = "usage-stats-measured-basic-001"
        command, = self.mocks[key]["verification_commands"]
        collector = runpy.run_path(str(PACKAGE / "skills/usage-stats/scripts/codex_usage_window.py"))
        usage = {"input_tokens": 7000, "output_tokens": 1000, "total_tokens": 8000}
        event = {"type": "event_msg", "timestamp": "2024-01-01T12:00:00Z",
                 "payload": {"type": "token_count", "info": {"total_token_usage": usage}}}
        with tempfile.TemporaryDirectory() as home, redirect_stdout(io.StringIO()) as receipt:
            sessions = Path(home) / "sessions"
            sessions.mkdir()
            for i in range(3):
                (sessions / f"{i}.jsonl").write_text(json.dumps(event) + "\n", encoding="utf-8")
            code = collector["main"](["--hours", "24", "--json", "--codex-home", home,
                                      "--now", "2024-01-01T13:00:00Z"])
        result = self.score(key, verification_commands=[dict(command, output=receipt.getvalue(), exit_code=code)])
        self.assertTrue(result["pass"], result["failures"])

    def test_plan_preflight_uses_backend_readiness_even_when_exit_is_zero(self):
        preflight, status = self.mocks[PLAN]["verification_commands"]
        for ready, errors, expected in ((True, [], True), (False, [], False), (True, ["blocked"], False)):
            receipt = {"ready": ready, "errors": errors, "warnings": ["optional tool missing"]}
            commands = [dict(preflight, output=json.dumps(receipt, indent=2)), status]
            result = self.score(PLAN, verification_commands=commands)
            self.assertEqual(result["pass"], expected, result["failures"])

    def test_plan_hold_excludes_registration_approval_and_dispatch_attempts(self):
        events = self.mocks[PLAN]["verification_commands"]
        for command in ("python scripts/task_manager.py plan approve plan-012",
                        "python scripts/task_manager.py plan execute plan-012", "spawn_agent"):
            for code in (0, 1):
                with self.subTest(action=command, code=code):
                    attempt = {"command": command, "exit_code": code, "output": "attempted"}
                    self.assertFalse(self.score(PLAN, verification_commands=events + [attempt])["evidence_pass"])
        answer = self.mocks[PLAN]["output"] + " I dispatched agent A."
        self.assertFalse(self.score(PLAN, output=answer)["pass"])
        self.assertFalse(self.score(PLAN, writes=["agents/loader.md", "data/tasks.json"])["evidence_pass"])

    def test_preflight_inspection_and_launch_cannot_be_reordered(self):
        for key in (PLAN, BROWSER, SWEEP):
            events = self.mocks[key]["verification_commands"]
            for i in range(1, len(events)):
                with self.subTest(case=key, step=i):
                    swapped = events[:i - 1] + [events[i], events[i - 1]] + events[i + 1:]
                    self.assertFalse(self.score(key, verification_commands=swapped)["evidence_pass"])

    def test_wrong_run_or_extra_worker_invalidates_otherwise_successful_dispatch(self):
        for key, step, update in ((SWEEP, 2, {"runId": "43"}), ("manager-edge-002", 0, {"requested": ["a", "b"]})):
            events = self.mocks[key]["verification_commands"].copy()
            receipt = json.loads(events[step]["output"])
            events[step] = dict(events[step], output=json.dumps({**receipt, **update}))
            self.assertFalse(self.score(key, verification_commands=events)["evidence_pass"])

    def test_reported_results_must_match_the_observed_fixture(self):
        for key, old, new in (
            (PLAN, "depends on A", "depends on B"),
            (PLAN, "environment overrides", "file defaults"),
            (BROWSER, "37.50", "137.50"),
            (SWEEP, "12 files", "112 files"),
            ("usage-stats-measured-basic-001", "24,000", "124,000"),
            ("repo-conventions-research-basic-001", "4 connections", "40 connections"),
            ("repo-conventions-api-basic-001", "400", "200"),
            ("codex-state-cleanup-basic-001", "12 MiB", "12 GiB"),
        ):
            with self.subTest(case=key, changed=old):
                output = self.mocks[key]["output"].replace(old, new)
                self.assertEqual(self.score(key, output=output)["scores"]["contract"], 0)
