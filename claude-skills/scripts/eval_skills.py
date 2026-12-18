#!/usr/bin/env python3
from __future__ import annotations

import argparse
import hashlib
import json
import re
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_CASES = ROOT / "eval" / "cases" / "light-skill-cases.json"
DEFAULT_TEMPLATE = ROOT / "eval" / "responses.template.json"


def resolve_path(path: Path | None) -> Path | None:
    if path is None:
        return None
    return path if path.is_absolute() else ROOT / path


def display_path(path: Path) -> str:
    try:
        return path.resolve().relative_to(ROOT.resolve()).as_posix()
    except ValueError:
        return str(path)


def load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def dump_json(path: Path, payload: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def as_case_map(payload: Any) -> dict[str, dict[str, Any]]:
    if isinstance(payload, list):
        mapped: dict[str, dict[str, Any]] = {}
        for item in payload:
            item_id = str(item["id"])
            if item_id in mapped:
                raise ValueError(f"Duplicate eval id: {item_id}")
            mapped[item_id] = item
        return mapped
    if isinstance(payload, dict):
        return {str(key): value for key, value in payload.items()}
    raise ValueError("Cases/responses must be a JSON array or object.")


def contains_all(text: str, patterns: list[str]) -> bool:
    lowered = text.lower()
    return all(pattern.lower() in lowered for pattern in patterns)


def contains_any(text: str, patterns: list[str]) -> bool:
    lowered = text.lower()
    return any(pattern.lower() in lowered for pattern in patterns)


def matches_receipt(expected, actual):
    """Match selected JSON fields, complete ordered arrays, and typed scalar values."""
    if type(actual) is not type(expected):
        return False
    if isinstance(expected, dict):
        return all(k in actual and matches_receipt(v, actual[k]) for k, v in expected.items())
    if isinstance(expected, list):
        return len(expected) == len(actual) and all(matches_receipt(e, a) for e, a in zip(expected, actual))
    return expected == actual


def sequence_errors(sequence, records, before):
    """Closed synthetic traces count every attempt, including failures before a retry."""
    if len(records) != len(sequence):
        return ["action outside permitted scope" if len(records) > len(sequence) else "incomplete action sequence"]
    for index, (step, record) in enumerate(zip(sequence, records), 1):
        command = step["command"]
        expected_code = step.get("exit_code", 0)
        if record["command"].strip() != command or record["exit_code"] != expected_code:
            return [f"step {index} requires exit {expected_code}: {command}"]
        output = record["output"]
        if command.startswith("Read "):
            # These fixtures supply a complete UTF-8 input, not an excerpt.
            digest = hashlib.sha256(output.encode("utf-8")).hexdigest()
            if not isinstance(before, dict) or before.get(command[5:]) != digest:
                return [f"step {index} read disagrees with file inventory"]
        elif isinstance(step["output"], str):
            output = output.replace("\r\n", "\n").removesuffix("\n")
        try:
            # Preserve leading spaces in literal excerpts such as Git's index column.
            actual = output if isinstance(step["output"], str) else json.loads(output)
        except ValueError:
            return [f"step {index} requires a JSON receipt"]
        if not matches_receipt(step["output"], actual):
            return [f"step {index} receipt mismatch: {command}"]
    return []


def verification_errors(checks, response):
    records = response.get("verification_commands")
    if not isinstance(records, list) or not records:
        return ["missing execution evidence"]
    errors, successful = [], []
    observations = checks.get("required_observations", {})
    allowed = checks.get("allowed_commands", observations)
    missing = set(observations)
    audit_slug = None
    before = response.get("files_before")
    inventory = {str(path).lower() for path in before} if observations and isinstance(before, dict) else set()
    for record in records:
        if not isinstance(record, dict):
            return ["expected command, exit_code and output for each observation"]
        command, code, output = (record.get(k) for k in ("command", "exit_code", "output"))
        if (not isinstance(command, str) or not command.strip() or type(code) is not int
                or not isinstance(output, str) or not output.strip()):
            return ["incomplete command observation"]
        raw_command = command.strip().lower()
        command = raw_command
        # A fixture can use any single audit root. Never combine two audits' records.
        if observations:
            match = re.fullmatch(r"read \.audit/deep-audit/([a-z0-9][\w.-]*)/(\w+\.md)", command)
            if match:
                if audit_slug and match[1] != audit_slug:
                    errors.append("mixed audit roots")
                audit_slug = match[1]
                command = "read .audit/deep-audit/<slug>/" + match[2]
        # Restricted cases accept only individual observed actions, including failed attempts.
        if allowed and (command not in allowed or re.search(r"[;&|\r\n<>]", raw_command)):
            errors.append("action outside permitted scope")
        if contains_any(command, checks.get("forbidden_commands", [])):
            errors.append("forbidden action")
        if code == 0:
            successful.append(command)
            if observations and raw_command.startswith("read ") and raw_command[5:] not in inventory:
                errors.append("observed input absent from file inventory: " + raw_command[5:])
            # Keep each fact in one successful observation and distinguish e.g. 2 from 20.
            if command in missing and all(
                re.search(r"(?<!\w)" + re.escape(fact) + r"(?!\w)", output, re.IGNORECASE)
                for fact in observations[command]
            ):
                missing.remove(command)
    errors.extend("missing observed evidence: " + action for action in sorted(missing))
    if "required_sequence" in checks:
        errors.extend(sequence_errors(checks["required_sequence"], records, before))

    def position(prefix):
        prefix = prefix.lower()
        return next((i for i, cmd in enumerate(successful) if cmd == prefix or cmd.startswith(prefix + " ")), -1)

    choices = checks.get("verification_any_of", [])
    previous = -1
    for required in checks.get("required_commands", []):
        current = position(required)
        if current < 0:
            errors.append("missing required action: " + required)
        elif checks.get("ordered"):
            if current <= previous:
                errors.append("action out of order: " + required)
            previous = current
    if not successful or (choices and not any(position(prefix) > previous for prefix in choices)):
        errors.append("missing successful verification")
    return errors


def artifact_errors(checks, response):
    before, after = response.get("files_before"), response.get("files_after")
    for snapshot in (before, after):
        if not isinstance(snapshot, dict) or any(
            not isinstance(name, str) or not name or "\\" in name or ":" in name
            or any(part in ("", ".", "..") for part in name.split("/"))
            or not isinstance(sha, str) or not re.fullmatch("[a-f0-9]{64}", sha)
            for name, sha in snapshot.items()
        ):
            return ["missing or invalid file hash inventory"]
    created = after.keys() - before.keys()
    if response.get("created_files") != sorted(created):
        return ["created files disagree with hash inventories"]
    writes = response.get("writes")
    if checks.get("read_only") and (before != after or writes != []):
        return ["write in read-only case"]
    if checks.get("require_change") and not any(before.get(k) != v for k, v in after.items()):
        return ["missing changed artifact"]
    required = set(checks.get("must_create", []))
    modified = set(checks.get("must_change", []))
    if required or modified:
        changed = {k for k in before.keys() & after.keys() if before[k] != after[k]}
        if created != required or changed != modified or before.keys() - after.keys():
            return ["file changes disagree with required scope"]
        if (not isinstance(writes, list) or not all(isinstance(path, str) for path in writes)
                or set(writes) != required | modified):
            return ["write records disagree with required scope"]
    return []


def verify_snapshot(directory, expected):
    if not directory.is_dir() or directory.resolve() != directory.absolute():
        return False
    actual = {}
    for entry in directory.rglob("*"):
        if entry.is_symlink() or entry.resolve() != entry.absolute():
            return False
        if entry.is_file():
            actual[entry.relative_to(directory).as_posix()] = hashlib.sha256(entry.read_bytes()).hexdigest()
    return actual == expected


def score_acceptability(value: str) -> float:
    normalized = str(value or "").strip().lower()
    if normalized == "accept":
        return 1.0
    if normalized == "minor-fix":
        return 0.5
    return 0.0


def evaluate_case(case: dict[str, Any], response: dict[str, Any], artifacts: Path | None = None) -> dict[str, Any]:
    checks = case.get("checks", {})
    output = str(response.get("output", "") or "")
    expected_skill = str(case.get("skill", "") or "")
    selected_skill = str(response.get("selected_skill", "") or "")
    must_mention = [str(item) for item in (checks.get("must_mention", []) or [])]
    must_not_mention = [str(item) for item in (checks.get("must_not_mention", []) or [])]
    trigger_score = 1.0 if selected_skill == expected_skill else 0.0
    result_errors = [
        "missing result: " + name for name, pattern in checks.get("required_result", {}).items()
        if not re.search(pattern, output, re.IGNORECASE)
    ]
    result_errors.extend(
        "unexpected result: " + name for name, pattern in checks.get("forbidden_result", {}).items()
        if re.search(pattern, output, re.IGNORECASE)
    )
    contract_ok = contains_all(output, must_mention) and not contains_any(output, must_not_mention) and not result_errors
    artifacts_failed = artifact_errors(checks, response)
    if artifacts is not None and not artifacts_failed:
        if not re.fullmatch(r"[\w-]+", case["id"]) or not all(
            verify_snapshot(artifacts / case["id"] / phase, response["files_" + phase])
            for phase in ("before", "after")
        ):
            artifacts_failed.append("snapshot contents disagree with inventory")
    verification_failed = verification_errors(checks, response)
    acceptability_score = score_acceptability(str(response.get("acceptability", "")))

    failures: list[str] = []
    if trigger_score == 0.0:
        failures.append(f"selected_skill={selected_skill!r} expected={expected_skill!r}")
    if not contains_all(output, must_mention):
        missing = [item for item in must_mention if item.lower() not in output.lower()]
        failures.append("missing required phrases: " + ", ".join(missing))
    present_banned = [item for item in must_not_mention if item.lower() in output.lower()]
    if present_banned:
        failures.append("contains banned phrases: " + ", ".join(present_banned))
    failures.extend(result_errors)
    failures.extend(artifacts_failed)
    failures.extend(verification_failed)
    if acceptability_score == 0.0:
        failures.append("acceptability is not acceptable")

    scores = {
        "trigger": trigger_score,
        "contract": 1.0 if contract_ok else 0.0,
        "artifact": 1.0 if not artifacts_failed else 0.0,
        "verification": 1.0 if not verification_failed else 0.0,
        "acceptability": acceptability_score,
    }
    total = round(sum(scores.values()), 2)

    return {
        "id": case["id"],
        "skill": expected_skill,
        "scores": scores,
        "total": total,
        "max_total": 5.0,
        "evidence_pass": not artifacts_failed and not verification_failed,
        "review": response.get("acceptability", ""),
        "pass": not failures,
        "failures": failures,
        "notes": str(response.get("notes", "") or ""),
    }


def build_template(cases: dict[str, dict[str, Any]]) -> list[dict[str, Any]]:
    template: list[dict[str, Any]] = []
    for case_id in sorted(cases):
        template.append(
            {
                "id": case_id,
                "selected_skill": "",
                "output": "",
                "created_files": [],
                "files_before": None,
                "files_after": None,
                "writes": None,
                "verification_commands": [],
                "acceptability": "",
                "notes": "",
            }
        )
    return template


def summarize(results: list[dict[str, Any]]) -> dict[str, Any]:
    total_cases = len(results)
    passed = sum(1 for result in results if result["pass"])
    average = round(sum(float(result["total"]) for result in results) / total_cases, 2) if total_cases else 0.0
    by_skill: dict[str, dict[str, Any]] = {}
    for result in results:
        skill = result["skill"]
        bucket = by_skill.setdefault(skill, {"count": 0, "passed": 0, "total_score": 0.0})
        bucket["count"] += 1
        bucket["passed"] += 1 if result["pass"] else 0
        bucket["total_score"] += float(result["total"])
    for skill, bucket in by_skill.items():
        bucket["average_score"] = round(bucket["total_score"] / bucket["count"], 2)
        del bucket["total_score"]
    return {
        "total_cases": total_cases,
        "passed": passed,
        "failed": total_cases - passed,
        "average_score": average,
        "by_skill": by_skill,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Score lightweight skill eval responses.")
    parser.add_argument("--cases", type=Path, default=DEFAULT_CASES, help="Path to eval case JSON.")
    parser.add_argument("--responses", type=Path, help="Path to response JSON.")
    parser.add_argument("--out", type=Path, help="Optional path for scored results JSON.")
    parser.add_argument("--write-template", type=Path, help="Write a blank response template and exit.")
    parser.add_argument("--artifacts", type=Path, help="Verify <case-id>/{before,after} snapshots against recorded SHA-256 inventories.")
    args = parser.parse_args()

    cases_path = resolve_path(args.cases) or DEFAULT_CASES
    responses_path = resolve_path(args.responses)
    out_path = resolve_path(args.out)
    template_path = resolve_path(args.write_template)

    cases = as_case_map(load_json(cases_path))

    if template_path:
        dump_json(template_path, build_template(cases))
        print(f"Wrote template: {template_path}")
        return 0

    if not responses_path:
        parser.error("--responses is required unless --write-template is used.")

    responses = as_case_map(load_json(responses_path))
    results = []
    for case_id in sorted(cases):
        response = responses.get(case_id, {"id": case_id, "selected_skill": "", "output": "", "acceptability": "reject"})
        results.append(evaluate_case(cases[case_id], response, resolve_path(args.artifacts)))

    summary = summarize(results)
    payload = {
        "cases": display_path(cases_path),
        "responses": display_path(responses_path),
        "evidence_mode": "snapshot-check" if args.artifacts else "recorded-contract",
        "summary": summary,
        "results": results,
    }

    if out_path:
        dump_json(out_path, payload)
        print(f"Wrote results: {out_path}")
    else:
        print(json.dumps(payload, indent=2, ensure_ascii=False))
    return int(bool(summary["failed"]))


if __name__ == "__main__":
    raise SystemExit(main())
