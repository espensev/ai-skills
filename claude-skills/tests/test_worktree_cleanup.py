"""Exercise cleanup through attach, result, recover and merge in an isolated Git repository."""

import argparse
import contextlib
import io
import json
import subprocess
import tempfile
from pathlib import Path
from unittest.mock import patch

import pytest
import task_manager


@pytest.fixture
def runtime(tmp_path, request):
    # Pytest retains tmp_path across runs. Retire the nested repositories now
    # so a later workspace inventory cannot mistake them for live checkouts.
    fixture = tempfile.TemporaryDirectory(dir=tmp_path)
    request.addfinalizer(fixture.cleanup)
    root = Path(fixture.name)
    repo = root / "repo"
    repo.mkdir()
    shelf = root / "shelf"
    shelf.mkdir()

    def git(*args, cwd=repo):
        return subprocess.run(["git", *map(str, args)], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()

    git("init", "-b", "main")
    git("config", "user.name", "Cleanup Test")
    git("config", "user.email", "test@example.org")
    (repo / "tracked").write_text("base")
    (repo / ".gitignore").write_text("*.ignored\n")
    git("add", ".")
    git("commit", "-m", "base")
    state = {"tasks": {"a": {"id": "a", "status": "running"}}}

    def command(fn, **kwargs):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            fn(argparse.Namespace(json=True, **kwargs))
        return json.loads(out.getvalue())

    with (
        patch.object(task_manager, "ROOT", repo),
        patch.object(task_manager, "load_state", return_value=state),
        patch.object(task_manager, "save_state"),
    ):
        yield repo, shelf, git, state, command


@pytest.mark.parametrize("scenario", [
    "clean", "dirty", "staged", "untracked", "ignored", "unmerged", "locked",
    "foreign", "reused-branch", "shared", "detached", "legacy", "reused-path", "assume-unchanged", "skip-worktree",
])
def test_finished_task_cleanup(runtime, scenario):
    repo, shelf, git, state, command = runtime
    lane = shelf / "a"
    git("worktree", "add", "-b", "agent-a", lane)
    if scenario != "legacy":
        command(task_manager.cmd_attach, agent="a", worktree_path=str(lane), branch="agent-a")
    task = state["tasks"]["a"]
    payload = {"id": "a", "status": "done", "worktree_path": str(lane), "branch": "agent-a", "files_modified": []}
    if scenario == "legacy":
        task["launch"] = {"worktree_path": str(lane), "branch": "agent-a"}
    if scenario in {"dirty", "staged", "unmerged"}:
        (lane / "tracked").write_text("local work")
        if scenario != "dirty":
            git("add", "tracked", cwd=lane)
        if scenario == "unmerged":
            git("commit", "-m", "unmerged change", cwd=lane)
    elif scenario in {"assume-unchanged", "skip-worktree"}:
        git("update-index", "--" + scenario, "tracked", cwd=lane)
        (lane / "tracked").write_text("hidden local work")
        assert not git("status", "--porcelain", cwd=lane)
    elif scenario in {"untracked", "ignored"}:
        filename = "extra.ignored" if scenario == "ignored" else "extra"
        (lane / filename).write_text("local output")
        if scenario == "ignored":
            assert git("check-ignore", filename, cwd=lane) == filename
    elif scenario == "locked":
        git("worktree", "lock", lane)
    elif scenario == "foreign":
        foreign = shelf / "foreign"
        git("worktree", "add", "-b", "other", foreign)
        payload.update(worktree_path=str(foreign), branch="other")
    elif scenario == "reused-path":
        # Keep the old checkout allocated while putting a fresh one at its old path.
        git("worktree", "move", lane, shelf / "old")
        git("switch", "--detach", cwd=shelf / "old")
        git("worktree", "add", lane, "agent-a")
    elif scenario == "reused-branch":
        git("switch", "-c", "other", cwd=lane)
    elif scenario == "shared":
        state["tasks"]["b"] = {"id": "b", "status": "running", "launch": {"worktree_path": str(lane), "branch": "agent-a"}}
    elif scenario == "detached":
        git("switch", "--detach", cwd=lane)
    command(task_manager.cmd_result, agent="a", payload_json=json.dumps(payload))
    report = command(task_manager.cmd_merge, agents="a")["cleanup"][0]
    removable = scenario == "clean"
    assert report["worktree_removed"] is removable
    assert report["branch_removed"] is removable
    assert lane.exists() is not removable
    assert bool(git("branch", "--list", "agent-a")) is not removable
    if scenario == "foreign":
        assert foreign.is_dir()
        assert git("branch", "--list", "other")


def test_recovery_only_reports_unowned_registered_lanes(runtime):
    repo, shelf, git, state, command = runtime
    owned = shelf / "attached"
    foreign = shelf / "foreign"
    unrelated = shelf / "plain"
    git("worktree", "add", "-b", "attached", owned)
    git("worktree", "add", "-b", "foreign", foreign)
    unrelated.mkdir()
    (foreign / "tracked").write_text("foreign change")
    (unrelated / "important").write_text("preserve")
    command(task_manager.cmd_attach, agent="a", worktree_path=str(owned), branch="attached")
    report = command(task_manager.cmd_recover, prune_orphans=True)
    assert (foreign / "tracked").read_text() == "foreign change"
    assert (unrelated / "important").read_text() == "preserve"
    assert report["orphan_worktrees"] == [str(foreign)]
    assert report["pruned_orphans"] is False
