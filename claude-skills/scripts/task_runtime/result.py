from __future__ import annotations

from pathlib import Path
from typing import Any, Callable

from .merge import worktree_identity
from .state import coerce_int


def cmd_attach(
    args: Any,
    *,
    git_worktree_inventory_fn: Callable[[], dict],
    load_state_fn: Callable[[], dict],
    save_state_fn: Callable[[dict], None],
    ensure_task_runtime_fields_fn: Callable[[dict], bool],
    resolve_recorded_path_fn: Callable[[str], Path],
    display_runtime_path_fn: Callable[[Path], str],
    now_iso_fn: Callable[[], str],
    emit_json_fn: Callable[[dict], None],
    error_type: type[Exception] = RuntimeError,
) -> None:
    state = load_state_fn()
    agent_id = args.agent.lower()
    task = state.get("tasks", {}).get(agent_id)
    if not task:
        raise error_type(f"Agent {agent_id.upper()} not found.")

    if task.get("status") != "running":
        raise error_type(f"Agent {agent_id.upper()} has no running reservation. Reserve it with run first.")
    ensure_task_runtime_fields_fn(task)
    resolved = resolve_recorded_path_fn(args.worktree_path)
    branch = str(getattr(args, "branch", "") or "")
    for other in state["tasks"].values():
        if other.get("status") != "running":
            continue
        launch = other.get("launch", {})
        path = launch.get("worktree_path")
        same_path = bool(path) and resolve_recorded_path_fn(path) == resolved
        same_branch = bool(branch) and branch == launch.get("branch")
        if other is task:
            if path and (not same_path or branch != launch.get("branch")):
                raise error_type("Reconcile the current attachment before assigning another worktree.")
        elif same_path or same_branch:
            raise error_type(f"Worktree or branch already reserved by Agent {other['id'].upper()}.")
    launch = task["launch"]
    inventory = git_worktree_inventory_fn()
    if inventory.get("available"):
        entry = next((item for item in inventory["worktrees"][1:] if Path(item["path"]) == resolved), None)
        if not branch or not entry or "locked" in entry or "prunable" in entry or entry.get("branch") != branch:
            raise error_type("Attach requires an unlocked, registered linked worktree and its matching named branch.")
        identity = worktree_identity(resolved)
        attachment = {"path": str(resolved), "branch": branch, "identity": identity}
        if not identity or launch.get("cleanup_attachment", attachment) != attachment:
            raise error_type("Cannot confirm the original linked checkout. Reconcile the reservation before dispatch.")
        launch["cleanup_attachment"] = attachment
    elif launch.get("cleanup_attachment") or inventory.get("nested") or not resolved.is_dir():
        raise error_type("Cannot confirm the reserved lane. Check the Git worktree inventory before dispatch.")
    launch["worktree_path"] = display_runtime_path_fn(resolved)
    launch["branch"] = branch
    launch["recorded_at"] = now_iso_fn()

    save_state_fn(state)
    payload = {
        "agent": agent_id,
        "status": task.get("status", ""),
        "launch": dict(task["launch"]),
    }
    if getattr(args, "json", False):
        emit_json_fn(payload)
        return
    print(f"Attached Agent {agent_id.upper()} to {payload['launch']['worktree_path']}")


def cmd_result(
    args: Any,
    *,
    load_state_fn: Callable[[], dict],
    save_state_fn: Callable[[dict], None],
    ensure_task_runtime_fields_fn: Callable[[dict], bool],
    empty_agent_result_fn: Callable[[], dict],
    empty_merge_record_fn: Callable[[], dict],
    normalize_string_list_fn: Callable[[object], list[str]],
    recompute_ready_fn: Callable[[dict], None],
    load_json_payload_fn: Callable[[Any], dict],
    resolve_recorded_path_fn: Callable[[str], Path] = Path,
    now_iso_fn: Callable[[], str],
    emit_json_fn: Callable[[dict], None],
    error_type: type[Exception] = RuntimeError,
) -> None:
    state = load_state_fn()
    agent_id = args.agent.lower()
    task = state.get("tasks", {}).get(agent_id)
    if not task:
        raise error_type(f"Agent {agent_id.upper()} not found.")

    payload = load_json_payload_fn(args)
    payload_id = str(payload.get("id", "") or "").strip().lower()
    if payload_id != agent_id:
        raise error_type(f"Payload ID {payload.get('id')!r} does not match requested agent {agent_id.upper()}.")

    status = str(payload.get("status", "") or "").strip().lower()
    if status not in {"done", "failed"}:
        raise error_type("Agent result status must be 'done' or 'failed'.")

    ensure_task_runtime_fields_fn(task)
    now = now_iso_fn()
    files_modified = [item.replace("\\", "/") for item in normalize_string_list_fn(payload.get("files_modified", []))]
    issues = normalize_string_list_fn(payload.get("issues", []))
    summary = str(payload.get("summary", "") or "")
    launch = task["launch"]
    worktree_path = str(payload.get("worktree_path") or "")
    branch = str(payload.get("branch") or "")
    if launch.get("worktree_path"):
        if worktree_path and resolve_recorded_path_fn(worktree_path) != resolve_recorded_path_fn(launch["worktree_path"]):
            raise error_type("Result worktree does not match the attached lane.")
        if branch and branch != launch.get("branch"):
            raise error_type("Result branch does not match the attached lane.")
        worktree_path = launch["worktree_path"]
        branch = launch.get("branch", "")

    task["agent_result"] = empty_agent_result_fn()
    task["agent_result"].update(
        {
            "status": status,
            "files_modified": files_modified,
            "tests_passed": coerce_int(payload.get("tests_passed", 0) or 0),
            "tests_failed": coerce_int(payload.get("tests_failed", 0) or 0),
            "issues": issues,
            "input_tokens": coerce_int(payload.get("input_tokens", 0) or 0),
            "output_tokens": coerce_int(payload.get("output_tokens", 0) or 0),
            "summary": summary,
            "worktree_path": worktree_path,
            "branch": branch,
            "reported_at": now,
        }
    )
    task["completed_at"] = now
    task["merge"] = empty_merge_record_fn()
    if status == "done":
        task["status"] = "done"
        task["summary"] = summary
        task["error"] = ""
        recompute_ready_fn(state)
    else:
        task["status"] = "failed"
        task["summary"] = summary
        task["error"] = "; ".join(issues) or summary

    save_state_fn(state)

    next_ready = [
        {"id": item["id"], "name": item["name"]}
        for item in sorted(state.get("tasks", {}).values(), key=lambda item: item["id"])
        if item.get("status") == "ready" and item.get("id") != agent_id
    ]
    output = {
        "agent": agent_id,
        "status": task["status"],
        "summary": task.get("summary", ""),
        "error": task.get("error", ""),
        "next_ready": next_ready,
        "agent_result": dict(task["agent_result"]),
    }
    if getattr(args, "json", False):
        emit_json_fn(output)
        return
    print(f"Recorded result for Agent {agent_id.upper()} [{task['status']}]")
