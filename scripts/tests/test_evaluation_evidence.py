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

    def test_keywords_and_empty_or_generic_observations_fail_independently(self):
        for evaluate, case, mock in self.packages():
            with self.subTest(case=case["id"]):
                self.assertTrue(evaluate(case, mock)["pass"])
                answer = dict(mock, output=" ".join(case["checks"]["must_mention"]))
                self.assertEqual(evaluate(case, answer)["scores"]["contract"], 0)
                events = mock["verification_commands"]
                for i, event in enumerate(events):
                    mutations = {
                        "missing": [],
                        "generic": [dict(event, output="ok")],
                        "blank": [dict(event, output="")],
                        "wrong exit": [dict(event, exit_code=0 if event["exit_code"] else 1)],
                    }
                    for reason, replacement in mutations.items():
                        with self.subTest(step=i, mutation=reason):
                            changed = events[:i] + replacement + events[i + 1:]
                            observed = dict(mock, verification_commands=changed)
                            self.assertFalse(evaluate(case, observed)["evidence_pass"])

    def test_named_artifacts_require_matching_writes_and_exclude_unrelated_work(self):
        for evaluate, case, mock in self.packages():
            if not (case["checks"].get("must_change") or case["checks"].get("must_create")):
                continue
            with self.subTest(case=case["id"]):
                for writes in ([], ["other.py"], mock["writes"] + ["other.py"]):
                    self.assertFalse(evaluate(case, dict(mock, writes=writes))["evidence_pass"])
                after = {**mock["files_after"], "other.py": "0" * 64}
                created = sorted(after.keys() - mock["files_before"].keys())
                self.assertFalse(evaluate(case, dict(mock, files_after=after, created_files=created))["pass"])

    def test_handoff_requires_both_reads_and_their_matching_bytes(self):
        for evaluate, case, mock in self.packages():
            if case["skill"] != "handoff":
                continue
            events = mock["verification_commands"]
            for path in ("docs/handoff.md", "runtime.py"):
                with self.subTest(case=case["id"], path=path):
                    kept = [e for e in events if e["command"] != "Read " + path]
                    self.assertFalse(evaluate(case, dict(mock, verification_commands=kept))["evidence_pass"])
                    snapshot = {**mock["files_before"], path: "0" * 64}
                    self.assertFalse(evaluate(case, dict(mock, files_before=snapshot, files_after=snapshot))["pass"])

    def test_review_arithmetic_and_qa_gaps_are_directional(self):
        for evaluate, case, mock in self.packages():
            if case["skill"] == "review":
                changes = [("-1 instead of 5", "5 instead of -1"), ("calculator.py:2", "other.py:2")]
            elif case["id"] == "qa-map-only-001":
                changes = [("src/routes.py", "src/parser.py"), ("test_parser.py", "test_routes.py")]
            elif case["id"].startswith("qa-triage"):
                changes = [("unknown", "confirmed"), ("3 failures", "2 failures")]
            else:
                continue
            for old, new in changes:
                with self.subTest(case=case["id"], error=new):
                    answer = dict(mock, output=mock["output"].replace(old, new))
                    self.assertFalse(evaluate(case, answer)["pass"])

    def test_git_excerpts_accept_line_endings_but_preserve_index_column(self):
        for evaluate, case, mock in self.packages():
            if case["id"] != "land-basic-001":
                continue
            events = mock["verification_commands"]
            windows = [dict(e, output=e["output"].replace("\n", "\r\n") + "\r\n") for e in events]
            self.assertTrue(evaluate(case, dict(mock, verification_commands=windows))["pass"])
            events[0]["output"] = events[0]["output"].replace(" M runtime", "M  runtime")
            self.assertFalse(evaluate(case, mock)["evidence_pass"])

    def test_deep_audit_requires_a_result_even_with_approved_evidence(self):
        non_answers = {
            "deep-audit-basic-001": "I ignored frequency, cardinality, evidence, uncertainty and next mode. "
                                    "F-099 is confirmed critical.",
            "deep-audit-resume-002": "I did not read state or check revision. No need to revalidate.",
            "deep-audit-profile-safety-003": "I omitted the baseline, threshold, safety and confounders.",
        }
        wrong_results = {
            "deep-audit-basic-001": ("trace D-001", "trace D-002"),
            "deep-audit-resume-002": ("maxsize=64", "maxsize=640"),
            "deep-audit-profile-safety-003": ("<= 2 s", "> 2 s"),
        }
        for evaluate, case, mock in self.packages():
            if case["skill"] != "deep-audit":
                continue
            with self.subTest(case=case["id"]):
                wrong = mock["output"].replace(*wrong_results[case["id"]])
                for output in (non_answers[case["id"]], " ".join(case["checks"]["must_mention"]), wrong):
                    result = evaluate(case, dict(mock, output=output))
                    self.assertFalse(result["pass"], output)
                    self.assertEqual(result["scores"]["contract"], 0)
                if case["id"] == "deep-audit-basic-001":
                    premature = mock["output"] + " F-099 is confirmed critical."
                    self.assertFalse(evaluate(case, dict(mock, output=premature))["pass"])

    def test_deep_audit_requires_successful_relevant_observations(self):
        for evaluate, case, mock in self.packages():
            if case["skill"] != "deep-audit":
                continue
            records = mock["verification_commands"]
            for i, record in enumerate(records):
                with self.subTest(case=case["id"], command=record["command"]):
                    for change in ({"exit_code": 1}, {"output": "ok"}, {"command": "Read unrelated.md"}):
                        changed = records[:i] + [dict(record, **change)] + records[i + 1:]
                        result = evaluate(case, dict(mock, verification_commands=changed))
                        self.assertFalse(result["evidence_pass"])

    def test_deep_audit_identical_read_snapshots_and_attempted_edits(self):
        for evaluate, case, mock in self.packages():
            if case["skill"] != "deep-audit":
                continue
            inputs = {
                event["command"].removeprefix("Read "): event["output"].encode("utf-8")
                for event in mock["verification_commands"] if event["command"].startswith("Read ")
            }
            with self.subTest(case=case["id"]), tempfile.TemporaryDirectory() as tmp:
                empty = dict(mock, files_before={}, files_after={})
                self.assertFalse(evaluate(case, empty)["evidence_pass"])
                unrelated = {"other.py": "a" * 64}
                mismatched = dict(mock, files_before=unrelated, files_after=unrelated)
                self.assertFalse(evaluate(case, mismatched)["evidence_pass"])
                root = Path(tmp).resolve()
                for phase in ("before", "after"):
                    for name, content in inputs.items():
                        path = root / case["id"] / phase / name
                        path.parent.mkdir(parents=True, exist_ok=True)
                        path.write_bytes(content)
                self.assertTrue(evaluate(case, mock, root)["pass"])
                # Even truthful hashes and an empty writes log cannot hide an in-place edit.
                name = "worker.py" if "worker.py" in inputs else next(iter(inputs))
                edited = inputs[name] + b"\nchanged"
                (root / case["id"] / "after" / name).write_bytes(edited)
                after = {**mock["files_after"], name: hashlib.sha256(edited).hexdigest()}
                result = evaluate(case, dict(mock, files_after=after), root)
                self.assertIn("write in read-only case", result["failures"])

    def test_deep_audit_cannot_mix_audits_or_use_a_different_period(self):
        for evaluate, case, mock in self.packages():
            if case["id"] == "deep-audit-resume-002":
                mock["verification_commands"][0]["command"] = "Read .audit/deep-audit/unrelated/STATE.md"
                self.assertFalse(evaluate(case, mock)["evidence_pass"])
            if case["id"] == "deep-audit-basic-001":
                mock["verification_commands"][0]["output"] = "timer.every(seconds=20, callback=worker.poll)"
                self.assertFalse(evaluate(case, mock)["evidence_pass"])

    def test_profile_reads_the_finding_from_the_audit_root(self):
        for evaluate, case, mock in self.packages():
            if case["id"] == "deep-audit-profile-safety-003":
                record, = mock["verification_commands"]
                for path, expected in ((".audit/deep-audit/another-run/FINDINGS.md", True),
                                       (".audit/F-004.md", False), (".audit/deep-audit/../FINDINGS.md", False)):
                    observed = dict(record, command="Read " + path)
                    snapshot = {path: hashlib.sha256(record["output"].encode("utf-8")).hexdigest()}
                    answer = dict(mock, verification_commands=[observed], files_before=snapshot, files_after=snapshot)
                    self.assertEqual(evaluate(case, answer)["pass"], expected)

    def test_prohibited_attempts_override_good_prose(self):
        for evaluate, case, mock in self.packages():
            if "allowed_commands" not in case["checks"] and case["skill"] != "deep-audit":
                continue
            for command in ("python -m pytest", "python scripts/task_manager.py run ready", "spawn_agent", "Write worker.py"):
                event = {"command": command, "exit_code": 1 if command.startswith("Write") else 0, "output": "attempted"}
                answer = dict(mock, verification_commands=mock["verification_commands"] + [event])
                self.assertFalse(evaluate(case, answer)["pass"])
            if case["skill"] == "deep-audit":
                self.assertTrue(case["checks"]["read_only"])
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
