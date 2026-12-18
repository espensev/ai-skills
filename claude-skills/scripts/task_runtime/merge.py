from __future__ import annotations

import shutil
import stat
import subprocess
import tempfile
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
            "nested": True,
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


def require_owned_worktree(task: dict, state: dict, path: Path, branch: str, root: Path, inventory: dict) -> dict:
    """Only attach grants permission to use or remove a registered checkout."""
    launch = task.get("launch", {})
    attachment = launch.get("cleanup_attachment") or {}
    if not (
        branch and launch.get("worktree_path") and launch.get("branch") == branch
        and resolve_recorded_path(launch["worktree_path"], root=root) == path
        and attachment.get("branch") == branch and attachment.get("path") == str(path)
        and path != root.resolve()
    ):
        raise ValueError("A matching, explicitly attached registered Git worktree and branch are required.")
    if not attachment.get("identity") or worktree_identity(path) != attachment["identity"]:
        raise ValueError("The original attached checkout no longer occupies this path.")
    for other in state.get("tasks", {}).values():
        if other is task:
            continue
        other_launch = other.get("launch", {})
        other_attachment = other_launch.get("cleanup_attachment") or {}
        for record in (other_launch, other.get("agent_result", {}), other_attachment):
            other_path = record.get("worktree_path") or record.get("path")
            if record.get("branch") == branch or (other_path and resolve_recorded_path(other_path, root=root) == path):
                raise ValueError("Another task also records this worktree or branch.")
    # The first porcelain entry is the primary checkout (or bare repository).
    item = next((w for w in inventory.get("worktrees", [])[1:] if Path(w["path"]) == path), None)
    if not inventory.get("available") or not item or item.get("branch") != branch or "locked" in item or "prunable" in item:
        raise ValueError("The attached path and branch must still identify an unlocked, live linked worktree.")
    return item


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
    agent_result = task.get("agent_result", {})
    path_text = agent_result.get("worktree_path") or launch.get("worktree_path")
    branch = agent_result.get("branch") or launch.get("branch")
    if not path_text or not branch:
        return retain("A named branch and an explicit matching Git worktree attachment are required for cleanup.")
    try:
        path = resolve_recorded_path(path_text, root=root)
        item = require_owned_worktree(task, state, path, branch, root, git_worktree_inventory_fn())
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
    except (KeyError, OSError, RuntimeError, ValueError, subprocess.TimeoutExpired) as exc:
        return retain(f"Worktree cleanup stopped: {exc}")
    return result


def check_merge_targets(
    paths: list[str],
    run_git: Callable[[list[str]], subprocess.CompletedProcess[str]],
) -> None:
    # Check both sides of the index. A staged deletion can have no file on disk.
    options = ["--no-optional-locks", "--literal-pathspecs"]
    status = run_git([
        *options, "status", "--porcelain", "--no-renames", "--untracked-files=all", "--ignored", "--", *paths,
    ])
    if status.returncode or status.stdout:
        detail = (status.stderr or status.stdout).strip()
        raise ValueError(f"Merge targets have local changes or Git status failed: {detail}")
    index = run_git([*options, "ls-files", "-v", "-z", "--", *paths])
    if index.returncode or any(record[:1].islower() or record.startswith("S ") for record in index.stdout.split("\0")):
        raise ValueError("Cannot verify merge targets with hidden changes or unreadable index.")


def copy_merge_files(writes: dict[Path, Path], root: Path, *, git: bool) -> str:
    """Back up the full batch before applying it. Keep non-Git originals for recovery."""
    backups: dict[Path, Path] = {}
    directory: Path | None = None
    applied: list[Path] = []
    try:
        for dest in writes:
            if dest.exists():
                if directory is None:
                    directory = Path(tempfile.mkdtemp(prefix="merge-backup-", dir=None if git else root))
                backup = directory / dest.relative_to(root)
                backup.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(dest, backup)
                backups[dest] = backup
        for dest, source in writes.items():
            dest.parent.mkdir(parents=True, exist_ok=True)
            applied.append(dest)
            shutil.copy2(source, dest)
    except OSError as exc:
        errors = [f"{'copy' if applied else 'backup'} failed: {exc}"]
        for dest in reversed(applied):
            try:
                if dest in backups:
                    shutil.copy2(backups[dest], dest)
                else:
                    dest.unlink(missing_ok=True)
            except OSError as restore_error:
                errors.append(f"Could not restore {dest}: {restore_error}")
        if directory and len(errors) > 1:
            errors.append(f"Retained backups in {directory}")
        elif directory:
            shutil.rmtree(directory, ignore_errors=True)
        raise ValueError("; ".join(errors)) from exc
    if git and directory:
        shutil.rmtree(directory, ignore_errors=True)
        return ""
    return str(directory or "")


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
    selected = {item.lower() for item in (agent_ids or []) if str(item or "").strip()}
    candidates = [
        task for task in state.get("tasks", {}).values() if task.get("status") == "done" and (not selected or task.get("id") in selected)
    ]
    candidates.sort(key=lambda item: (coerce_int(item.get("group", 0) or 0), item.get("id", "")))

    pending: list[tuple[dict, list[str]]] = []
    merged: list[dict] = []
    skipped: list[dict] = []
    conflicts: list[dict] = []
    cleanup: list[dict] = []
    now = now_iso_fn()
    backup_method = "none"
    backup_directory = ""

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
        pending.append((task, files))

    writes: dict[Path, Path] = {}
    try:
        if any(files for _, files in pending):
            inventory = git_worktree_inventory_fn()
            root = safe_resolve_fn(".")
            git = bool(inventory.get("available"))
            if not git and (inventory.get("nested") or (root / ".git").exists()):
                raise ValueError(f"Cannot verify repository: {inventory.get('error', '')}")

            for task, files in pending:
                if not files:
                    continue
                result = task["agent_result"]
                launch = task.get("launch", {})
                path = launch.get("worktree_path") or result.get("worktree_path")
                branch = launch.get("branch") or result.get("branch", "")
                if not path:
                    raise ValueError(f"Agent {task['id']} has no recorded worktree.")
                lane = resolve_recorded_path_fn(path).resolve()
                if not lane.is_dir() or lane == root:
                    raise ValueError(f"Missing or invalid worktree: {path}")
                if result.get("worktree_path") and resolve_recorded_path_fn(result["worktree_path"]).resolve() != lane:
                    raise ValueError(f"Agent {task['id']} reported a different worktree.")
                if result.get("branch") and result["branch"] != branch:
                    raise ValueError(f"Agent {task['id']} reported a different branch.")
                for name in files:
                    rel = Path(name)
                    if rel.anchor or ".." in rel.parts or any(part.lower() == ".git" for part in rel.parts):
                        raise ValueError(f"Invalid merge path: {name}")
                    source = lane / rel
                    dest = safe_resolve_fn(name)
                    if source.resolve() != source or not source.is_file():
                        raise ValueError(f"Missing or redirected source: {name}")
                    if dest != root / rel or (dest.exists() and (not dest.is_file() or dest.stat().st_nlink > 1)):
                        raise ValueError(f"Invalid or redirected destination: {name}")
                    if any(parent.exists() and not parent.is_dir() for parent in dest.parents):
                        raise ValueError(f"Invalid destination parent: {name}")
                    if dest in writes:
                        raise ValueError(f"Multiple claims on {name}. Reconcile agent changes before merging.")
                    writes[dest] = source
                if git:
                    entry = require_owned_worktree(task, state, lane, branch, root, inventory)
                    # Status alone misses commits made in the receiver while the worker ran.
                    head = entry.get("head")
                    if not head or run_git_runtime_fn([
                        "--literal-pathspecs", "diff", "--quiet", "--no-ext-diff", "--merge-base",
                        head, "HEAD", "--", *files,
                    ]).returncode:
                        raise ValueError(f"Agent {task['id']} targets changed in HEAD or their common base is unknown.")

            for dest in writes:
                if any(parent in writes for parent in dest.parents):
                    raise ValueError(f"Overlapping file and directory targets: {dest}")
            if git:
                check_merge_targets([dest.relative_to(root).as_posix() for dest in writes], run_git_runtime_fn)
            if any(dest.exists() for dest in writes):
                backup_method = "file_copy"
            backup_directory = copy_merge_files(writes, root, git=git)
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as exc:
        for task, files in pending:
            task["merge"] = {
                "status": "conflict", "applied_files": [], "conflicts": files, "merged_at": now, "detail": str(exc),
            }
            conflicts.append({"id": task["id"], "files": files, "reason": str(exc)})
    else:
        for task, files in pending:
            status = "merged" if files else "noop"
            task["merge"] = {
                "status": status, "applied_files": files, "conflicts": [], "merged_at": now,
                "detail": "" if files else "No files were reported by the agent result.",
            }
            merged.append({"id": task["id"], "status": status, "applied_files": files})
            cleanup.append({"id": task["id"], **cleanup_task_worktree_fn(task, state)})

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
        "backup_directory": backup_directory,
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
    else:
        print(f"Merged {len(payload['merged'])} task(s); {len(payload['conflicts'])} conflict set(s); {len(payload['skipped'])} skipped.")
        if payload.get("backup_directory"):
            print(f"Originals retained in {payload['backup_directory']}")
        for reason in dict.fromkeys(item["reason"] for item in payload["conflicts"]):
            print(reason)
    if payload["conflicts"]:
        raise SystemExit(1)
