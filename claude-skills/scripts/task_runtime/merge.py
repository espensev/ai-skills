from __future__ import annotations

import shutil
import stat
import subprocess
from pathlib import Path
from typing import Any, Callable

from .state import coerce_int


def resolve_recorded_path(path_text: str, *, root: Path) -> Path:
    candidate = Path(str(path_text or "").strip())
    if not candidate.is_absolute():
        candidate = root / candidate
    return candidate.resolve()


def display_runtime_path(path: Path, *, relative_path_fn: Callable[[Path], str]) -> str:
    try:
        return relative_path_fn(path)
    except (ValueError, OSError):
        return str(path)


def run_git_runtime(args: list[str], *, root: Path, timeout: int = 30) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", *args],
        cwd=str(root),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )


def git_worktree_inventory(*, root: Path) -> dict:
    try:
        top_level_result = run_git_runtime(["rev-parse", "--show-toplevel"], root=root)
    except (OSError, subprocess.TimeoutExpired) as exc:
        return {"available": False, "error": str(exc), "worktrees": []}

    if top_level_result.returncode != 0:
        detail = (top_level_result.stderr or top_level_result.stdout or "").strip()
        return {"available": False, "error": detail, "worktrees": []}

    top_level_text = (top_level_result.stdout or "").strip()
    if not top_level_text:
        return {"available": False, "error": "git did not report a repository top level", "worktrees": []}

    try:
        configured_root = root.resolve()
        repository_root = Path(top_level_text).resolve()
    except OSError as exc:
        return {"available": False, "error": str(exc), "worktrees": []}

    if repository_root != configured_root:
        return {
            "available": False,
            "error": (
                f"configured root {configured_root} is nested inside Git repository "
                f"{repository_root}; refusing parent-repository operations"
            ),
            "worktrees": [],
        }

    try:
        result = run_git_runtime(["worktree", "list", "--porcelain"], root=root)
    except (OSError, subprocess.TimeoutExpired) as exc:
        return {"available": False, "error": str(exc), "worktrees": []}

    if result.returncode != 0:
        detail = (result.stderr or result.stdout or "").strip()
        return {"available": False, "error": detail, "worktrees": []}

    worktrees: list[dict] = []
    current: dict[str, object] = {}
    for raw_line in result.stdout.splitlines():
        line = raw_line.strip()
        if not line:
            if current:
                worktrees.append(current)
                current = {}
            continue
        key, _, value = line.partition(" ")
        if key == "worktree":
            current["path"] = str(Path(value).resolve())
        elif key == "HEAD":
            current["head"] = value
        elif key == "branch":
            current["branch"] = value.removeprefix("refs/heads/")
        elif key == "detached":
            current["detached"] = True
        elif key == "bare":
            current["bare"] = True
        elif key == "prunable":
            current["prunable"] = value
        elif key == "locked":
            current["locked"] = value
    if current:
        worktrees.append(current)

    return {"available": True, "error": "", "worktrees": worktrees}


def match_worktree_record(
    recorded_path: str,
    recorded_branch: str,
    inventory: dict,
    *,
    root: Path,
) -> dict | None:
    if not inventory.get("available"):
        return None
    branch = str(recorded_branch or "").strip()
    path = str(recorded_path or "").strip()
    normalized_path = ""
    if path:
        try:
            normalized_path = str(resolve_recorded_path(path, root=root))
        except OSError:
            normalized_path = str((root / path).resolve())

    for item in inventory.get("worktrees", []):
        item_path = str(item.get("path", "") or "")
        item_branch = str(item.get("branch", "") or "")
        if normalized_path and item_path == normalized_path:
            return item
        if branch and item_branch == branch:
            return item
    return None


def worktree_identity(path: Path) -> str:
    """Identify a linked checkout even if a different checkout later reuses its path and branch."""
    try:
        info = (path / ".git").lstat()
    except OSError:
        return ""
    if not stat.S_ISREG(info.st_mode) or not info.st_ino:
        return ""
    created = getattr(info, "st_birthtime_ns", info.st_ctime_ns)
    return f"{info.st_dev}:{info.st_ino}:{created}"


def cleanup_task_worktree(
    task: dict,
    state: dict,
    *,
    root: Path,
    git_worktree_inventory_fn: Callable[[], dict],
    run_git_runtime_fn: Callable[[list[str]], subprocess.CompletedProcess[str]],
) -> dict:
    warnings: list[str] = []
    result = {"worktree_removed": False, "branch_removed": False, "warnings": warnings}

    def retain(reason: str) -> dict:
        warnings.append(reason)
        return result

    launch = task.get("launch", {})
    attachment = launch.get("cleanup_attachment") or {}
    agent_result = task.get("agent_result", {})
    path_text = agent_result.get("worktree_path") or launch.get("worktree_path")
    branch = agent_result.get("branch") or launch.get("branch")
    if not path_text or not branch or branch != attachment.get("branch"):
        return retain("A named branch and an explicit matching Git worktree attachment are required for cleanup.")
    try:
        path = resolve_recorded_path(path_text, root=root)
        if path != Path(attachment["path"]) or path == root.resolve():
            return retain("The completed task does not match its original attached worktree.")
        identity = attachment.get("identity")
        if not identity or worktree_identity(path) != identity:
            return retain("The original attached checkout no longer occupies this path.")
        for other in state.get("tasks", {}).values():
            if other is task:
                continue
            other_launch = other.get("launch", {})
            if other_launch.get("cleanup_attachment", {}).get("path") == attachment["path"]:
                return retain("Another task also attached this worktree.")
            for record in (other_launch, other.get("agent_result", {})):
                other_path = record.get("worktree_path")
                if other_path and resolve_recorded_path(other_path, root=root) == path:
                    return retain("Another task also records this worktree.")
        inventory = git_worktree_inventory_fn()
        # The first porcelain entry is the primary checkout (or bare repository).
        item = next((w for w in inventory.get("worktrees", [])[1:] if Path(w["path"]) == path), None)
        if not inventory.get("available") or not item or item.get("branch") != branch or "locked" in item or "prunable" in item:
            return retain("The attached path and branch must still identify an unlocked, live linked worktree.")
        status = run_git_runtime_fn([
            "-C", str(path), "status", "--porcelain", "--untracked-files=all", "--ignored", "--ignore-submodules=none",
        ])
        if status.returncode or status.stdout:
            return retain("The worktree contains changes, untracked or ignored files, or its status could not be read.")
        # Status omits modifications hidden by assume-unchanged or skip-worktree.
        index = run_git_runtime_fn(["-C", str(path), "ls-files", "-v", "-z"])
        if index.returncode or any(record[:1].islower() or record.startswith("S ") for record in index.stdout.split("\0")):
            return retain("Git index flags hide working-tree changes or the index could not be read.")
        head = item["head"]
        if run_git_runtime_fn(["merge-base", "--is-ancestor", head, "HEAD"]).returncode:
            return retain("The worktree HEAD is not proven merged into the receiving checkout.")
        removal = run_git_runtime_fn(["worktree", "remove", "--", str(path)])
        if removal.returncode:
            return retain(removal.stderr.strip() or "Git refused to remove the worktree.")
        result["worktree_removed"] = True
        branch_tip = run_git_runtime_fn(["rev-parse", "--verify", f"refs/heads/{branch}"])
        if branch_tip.returncode or branch_tip.stdout.strip() != head:
            return retain("The branch changed during cleanup.")
        deletion = run_git_runtime_fn(["branch", "-d", "--", branch])
        if deletion.returncode:
            return retain(deletion.stderr.strip() or "Git retained the branch.")
        result["branch_removed"] = True
    except (KeyError, OSError, RuntimeError, subprocess.TimeoutExpired) as exc:
        return retain(f"Worktree cleanup stopped: {exc}")
    return result


def merge_runtime(
    agent_ids: list[str] | None = None,
    *,
    plan_id: str | None = None,
    load_state_fn: Callable[[], dict],
    save_state_fn: Callable[[dict], None],
    now_iso_fn: Callable[[], str],
    ensure_task_runtime_fields_fn: Callable[[dict], bool],
    normalize_string_list_fn: Callable[[object], list[str]],
    safe_resolve_fn: Callable[[str], Path],
    persist_execution_manifest_fn: Callable[..., None],
    resolve_recorded_path_fn: Callable[[str], Path],
    display_runtime_path_fn: Callable[[Path], str],
    match_worktree_record_fn: Callable[[str, str, dict], dict | None],
    cleanup_task_worktree_fn: Callable[[dict, dict], dict],
    git_worktree_inventory_fn: Callable[[], dict],
    run_git_runtime_fn: Callable[[list[str]], subprocess.CompletedProcess[str]],
) -> dict:
    state = load_state_fn()
    inventory = git_worktree_inventory_fn()
    selected = {item.lower() for item in (agent_ids or []) if str(item or "").strip()}
    candidates = [
        task for task in state.get("tasks", {}).values() if task.get("status") == "done" and (not selected or task.get("id") in selected)
    ]
    candidates.sort(key=lambda item: (coerce_int(item.get("group", 0) or 0), item.get("id", "")))

    owners: dict[str, dict] = {}
    merged: list[dict] = []
    skipped: list[dict] = []
    conflicts: list[dict] = []
    cleanup: list[dict] = []
    now = now_iso_fn()

    backup_method = "none"
    if inventory.get("available"):
        try:
            stash_result = run_git_runtime_fn(["stash", "push", "-m", f"pre-merge-backup-{plan_id or 'manual'}"])
            if stash_result.returncode == 0:
                backup_method = "git_stash"
        except (OSError, subprocess.CalledProcessError):
            pass
    else:
        backup_method = "file_copy"

    for task in candidates:
        ensure_task_runtime_fields_fn(task)
        existing_merge = task.get("merge", {})
        if str(existing_merge.get("status", "") or "") in {"merged", "noop"} and str(existing_merge.get("merged_at", "") or ""):
            skipped.append({"id": task["id"], "reason": "already_merged", "status": existing_merge.get("status", "")})
            continue

        task_result = task.get("agent_result", {})
        if str(task_result.get("status", "") or "").lower() != "done":
            skipped.append({"id": task["id"], "reason": "no_done_result"})
            continue

        files = [item.replace("\\", "/") for item in normalize_string_list_fn(task_result.get("files_modified", []))]
        worktree_text = str(task_result.get("worktree_path", "") or task.get("launch", {}).get("worktree_path", "") or "")
        branch_text = str(task_result.get("branch", "") or task.get("launch", {}).get("branch", "") or "")
        if not files:
            task["merge"] = {
                "status": "noop",
                "applied_files": [],
                "conflicts": [],
                "merged_at": now,
                "detail": "No files were reported by the agent result.",
            }
            merged.append({"id": task["id"], "status": "noop", "applied_files": []})
            cleanup_entry = cleanup_task_worktree_fn(task, state)
            cleanup.append({"id": task["id"], **cleanup_entry})
            continue

        if not worktree_text:
            task["merge"] = {
                "status": "conflict",
                "applied_files": [],
                "conflicts": files,
                "merged_at": now,
                "detail": "Missing recorded worktree path for merge.",
            }
            conflicts.append({"id": task["id"], "files": files, "reason": "missing_worktree"})
            continue

        matched = match_worktree_record_fn(worktree_text, branch_text, inventory)
        if matched:
            worktree_root = Path(str(matched.get("path", "")))
            if matched.get("branch"):
                branch_text = str(matched.get("branch", "") or "")
        else:
            worktree_root = resolve_recorded_path_fn(worktree_text)
        if not worktree_root.exists():
            task["merge"] = {
                "status": "conflict",
                "applied_files": [],
                "conflicts": files,
                "merged_at": now,
                "detail": f"Recorded worktree path not found: {worktree_text}",
            }
            conflicts.append({"id": task["id"], "files": files, "reason": "missing_worktree_path"})
            continue

        applied_files: list[str] = []
        task_conflicts: list[str] = []
        notes: list[str] = []
        group = coerce_int(task.get("group", 0) or 0)
        for rel_path in files:
            prior = owners.get(rel_path)
            if prior and prior["id"] != task["id"] and group <= prior["group"]:
                task_conflicts.append(rel_path)
                notes.append(f"{rel_path} also modified by Agent {prior['id'].upper()} in group {prior['group']}")
                continue
            source = (worktree_root / Path(rel_path)).resolve()
            try:
                source.relative_to(worktree_root.resolve())
            except ValueError:
                task_conflicts.append(rel_path)
                notes.append(f"{rel_path} escapes worktree root")
                continue
            if not source.exists() or not source.is_file():
                task_conflicts.append(rel_path)
                notes.append(f"{rel_path} missing from recorded worktree")
                continue
            dest = safe_resolve_fn(rel_path)
            dest.parent.mkdir(parents=True, exist_ok=True)
            if backup_method == "file_copy" and dest.exists():
                try:
                    shutil.copy2(str(dest), str(dest) + ".bak")
                except OSError as exc:
                    notes.append(f"{rel_path} backup failed: {exc}")
            shutil.copy2(source, dest)
            applied_files.append(rel_path)
            owners[rel_path] = {"id": task["id"], "group": group}
            if prior and prior["id"] != task["id"] and group > prior["group"]:
                notes.append(f"{rel_path} superseded Agent {prior['id'].upper()} by dependency order")

        merge_status = "merged"
        if task_conflicts:
            merge_status = "conflict"
        elif not applied_files:
            merge_status = "noop"
        task["merge"] = {
            "status": merge_status,
            "applied_files": applied_files,
            "conflicts": task_conflicts,
            "merged_at": now,
            "detail": "; ".join(notes) if notes else "",
        }
        if task_conflicts:
            conflicts.append({"id": task["id"], "files": task_conflicts, "reason": task["merge"]["detail"] or "merge conflict"})
        else:
            merged.append({"id": task["id"], "status": merge_status, "applied_files": applied_files})
            cleanup_entry = cleanup_task_worktree_fn(task, state)
            cleanup.append({"id": task["id"], **cleanup_entry})

    overall_merge_status = "nothing_to_merge"
    if conflicts:
        overall_merge_status = "conflicts"
    elif merged:
        if any(item.get("status") == "merged" for item in merged):
            overall_merge_status = "merged"
        else:
            overall_merge_status = "noop"
    elif skipped and all(item.get("reason") == "already_merged" for item in skipped):
        overall_merge_status = "already_merged"

    if plan_id:
        persist_execution_manifest_fn(
            state,
            plan_id=plan_id,
            status="merge_conflicts" if overall_merge_status == "conflicts" else "merged",
            merge={
                "status": overall_merge_status,
                "completed_at": now,
                "merged_agents": [item["id"] for item in merged],
                "conflict_agents": [item["id"] for item in conflicts],
                "cleanup": cleanup,
            },
        )

    save_state_fn(state)
    return {
        "status": overall_merge_status,
        "merged": merged,
        "skipped": skipped,
        "conflicts": conflicts,
        "cleanup": cleanup,
        "backup_method": backup_method,
    }


def cmd_merge(
    args: Any,
    *,
    merge_runtime_fn: Callable[..., dict],
    emit_json_fn: Callable[[dict], None],
) -> None:
    raw_agents = str(getattr(args, "agents", "") or "").strip().lower()
    agent_ids = None
    if raw_agents and raw_agents != "all":
        agent_ids = [item.strip().lower() for item in raw_agents.split(",") if item.strip()]
    payload = merge_runtime_fn(agent_ids)
    if getattr(args, "json", False):
        emit_json_fn(payload)
        return
    print(f"Merged {len(payload['merged'])} task(s); {len(payload['conflicts'])} conflict set(s); {len(payload['skipped'])} skipped.")
