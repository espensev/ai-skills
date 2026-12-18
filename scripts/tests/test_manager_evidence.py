"""Exercise the saved synthetic manager traces without launching workers."""
import copy
import hashlib
import json
import runpy
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LAUNCHES = ("manager-basic-001", "manager-edge-002")
SNAPSHOT = "manager-snapshot-001"


class ManagerEvidenceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        package = ROOT / "codex-skills"
        scorer = runpy.run_path(str(package / "scripts/eval_skills.py"))
        cls.evaluate = staticmethod(scorer["evaluate_case"])
        cls.cases = scorer["as_case_map"](scorer["load_json"](package / "eval/cases/light-skill-cases.json"))
        cls.mocks = scorer["as_case_map"](scorer["load_json"](package / "eval/responses.mock.json"))

    def check_records(self, key, commands):
        answer = dict(self.mocks[key], verification_commands=commands)
        self.assertFalse(self.evaluate(self.cases[key], answer)["evidence_pass"])

    def test_valid_receipts_and_metadata(self):
        for key in (*LAUNCHES, SNAPSHOT):
            answer = copy.deepcopy(self.mocks[key])
            if key in LAUNCHES:
                event = answer["verification_commands"][1]
                event["output"] = json.dumps({**json.loads(event["output"]), "timestamp": "now"}, indent=2)
            result = self.evaluate(self.cases[key], answer)
            self.assertTrue(result["pass"], result["failures"])

    def test_each_step_requires_the_actual_successful_action_in_order(self):
        for key in LAUNCHES:
            events = self.mocks[key]["verification_commands"]
            for i, event in enumerate(events):
                with self.subTest(case=key, step=i):
                    self.check_records(key, events[:i] + events[i + 1:])
                    if i:
                        self.check_records(key, events[:i - 1] + [event, events[i - 1]] + events[i + 1:])
                    for edit in ({"exit_code": 1}, {"command": event["command"] + " --help"}, {"output": "---"}):
                        self.check_records(key, events[:i] + [dict(event, **edit)] + events[i + 1:])
            # Neither a duplicate nor a failed early dispatch disappears behind a later success.
            for code in (0, 1):
                self.check_records(key, [dict(events[2], exit_code=code)] + events)

    def test_wrong_worker_or_lane_cannot_complete_the_sequence(self):
        for key in LAUNCHES:
            events = self.mocks[key]["verification_commands"]
            for i, event in enumerate(events[:5]):
                with self.subTest(case=key, step=i):
                    wrong = event["output"].replace('"a"', '"b"')
                    self.assertNotEqual(event["output"], wrong)
                    self.check_records(key, events[:i] + [dict(event, output=wrong)] + events[i + 1:])
            for i in (1, 2, 3):
                for field in ("fixture-a", "agent-a"):
                    wrong = events[i]["output"].replace(field, "unrelated")
                    self.check_records(key, events[:i] + [dict(events[i], output=wrong)] + events[i + 1:])

    def test_zero_exit_cannot_hide_failed_spawn_or_result(self):
        for key in LAUNCHES:
            events = self.mocks[key]["verification_commands"]
            for i in (2, 3):
                receipt = json.loads(events[i]["output"])
                receipt["status"] = "failed"
                wrong = dict(events[i], output=json.dumps(receipt))
                self.check_records(key, events[:i] + [wrong] + events[i + 1:])

    def test_selected_worker_cannot_use_roster_wide_commands(self):
        key = LAUNCHES[1]
        events = self.mocks[key]["verification_commands"]
        for i, action in ((0, "run ready"), (0, "go plan-012"), (4, "merge"), (4, "merge all"),
                          (4, "merge a,b"), (5, "verify plan-012")):
            with self.subTest(action=action):
                broad = dict(events[i], command=f"python scripts/task_manager.py {action} --json")
                self.check_records(key, events[:i] + [broad] + events[i + 1:])

    def test_unrelated_ready_worker_may_be_reported_but_never_launched_or_merged(self):
        key = LAUNCHES[1]
        answer = copy.deepcopy(self.mocks[key])
        events = answer["verification_commands"]
        result = json.loads(events[3]["output"])
        result["next_ready"] = [{"id": "b", "name": "unrelated"}]
        events[3]["output"] = json.dumps(result)
        self.assertTrue(self.evaluate(self.cases[key], answer)["pass"])
        for i, field in ((0, "requested"), (0, "launched"), (0, "agents"), (4, "merged")):
            with self.subTest(field=field):
                receipt = json.loads(events[i]["output"])
                receipt[field].append("b" if field in {"requested", "launched"} else {"id": "b"})
                broad = dict(events[i], output=json.dumps(receipt))
                self.check_records(key, events[:i] + [broad] + events[i + 1:])

    def test_literal_receipt_preserves_leading_whitespace(self):
        key = LAUNCHES[1]
        events = self.mocks[key]["verification_commands"]
        altered = dict(events[-1], output=" " + events[-1]["output"])
        self.check_records(key, events[:-1] + [altered])

    def test_running_agents_are_not_new_offers_and_verification_must_pass(self):
        key = LAUNCHES[0]
        events = self.mocks[key]["verification_commands"]
        pending = json.loads(events[0]["output"])
        pending["running_agents"] = pending["launch"]["agents"]
        pending["launch"] = {"launched": [], "agents": []}
        self.check_records(key, [dict(events[0], output=json.dumps(pending))] + events[1:])
        for value in (False, 1):
            finished = json.loads(events[-1]["output"])
            finished["verify"]["passed"] = value
            self.check_records(key, events[:-1] + [dict(events[-1], output=json.dumps(finished))])

    def test_bookkeeping_alone_cannot_prove_integration(self):
        for key in LAUNCHES:
            mock = self.mocks[key]
            unchanged = {**mock["files_after"], "analysis/cache.py": mock["files_before"]["analysis/cache.py"]}
            for edit in ({"files_after": unchanged}, {"writes": ["data/tasks.json"]}):
                self.assertFalse(self.evaluate(self.cases[key], {**mock, **edit})["evidence_pass"])
            wrong = mock["output"].replace("6 passed", "16 passed")
            self.assertFalse(self.evaluate(self.cases[key], dict(mock, output=wrong))["pass"])

    def test_snapshot_requires_the_saved_dependency_and_its_hash(self):
        case, mock = self.cases[SNAPSHOT], self.mocks[SNAPSHOT]
        event, = mock["verification_commands"]
        data = json.loads(event["output"])
        data["tasks"]["docs"]["deps"] = []
        output = json.dumps(data)
        inventory = {"data/tasks.json": hashlib.sha256(output.encode()).hexdigest()}
        answer = dict(mock, files_before=inventory, files_after=inventory)
        self.assertFalse(self.evaluate(case, answer)["evidence_pass"])
        answer["verification_commands"] = [dict(event, output=output)]
        self.assertFalse(self.evaluate(case, answer)["evidence_pass"])

    def test_snapshot_is_dated_and_cannot_establish_live_worker_status(self):
        case, mock = self.cases[SNAPSHOT], self.mocks[SNAPSHOT]
        for wrong in (mock["output"].replace("09:00", "19:00"), mock["output"] + " Live worker status confirmed."):
            self.assertFalse(self.evaluate(case, dict(mock, output=wrong))["pass"])
