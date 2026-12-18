"""Exercise cleanup through attach, result, recover and merge in an isolated Git repository."""

import argparse
import contextlib
import io
import json
import os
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
    repo = root / ("cleanup-" + root.name)
    repo.mkdir()
    machine_root = os.environ.get("MACHINE_CODE_ROOT")
    shelf = Path(machine_root) / "DevHome" / "worktrees" / repo.name if machine_root else root / "shelf"
    shelf.mkdir(parents=True)

    def git(*args, cwd=repo):
        return subprocess.run(["git", *map(str, args)], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()

    def retire_fixture_lanes():
        # Only this fresh fixture project contains intentionally dirty or
        # locked checkouts. Remove each through its private Git repository.
        for name in ("a", "attached", "foreign", "old"):
            lane = shelf / name
            if lane.exists() and lane.resolve().parent == shelf.resolve():
                git("worktree", "remove", "--force", "--force", "--", lane)
        shelf.rmdir()

    request.addfinalizer(retire_fixture_lanes)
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
        with pytest.raises(task_manager.TaskManagerError, match="unlocked"):
            command(task_manager.cmd_attach, agent="a", worktree_path=str(lane), branch="agent-a")
    elif scenario == "foreign":
        foreign = shelf / "foreign"
        git("worktree", "add", "-b", "other", foreign)
        for mismatch in ({"worktree_path": str(foreign)}, {"branch": "other"}):
            with pytest.raises(task_manager.TaskManagerError, match="does not match the attached lane"):
                command(task_manager.cmd_result, agent="a", payload_json=json.dumps({**payload, **mismatch}))
            assert task["status"] == "running"
            assert Path(task["launch"]["worktree_path"]) == lane
            assert task["launch"]["branch"] == "agent-a"
        assert foreign.is_dir()
        assert git("branch", "--list", "other")
        return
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
    if scenario in {"reused-path", "reused-branch", "detached"}:
        report = command(task_manager.cmd_recover, prune_orphans=False)
        assert report["unresolved"][0]["reason"] == "worktree_mismatch"
        assert task["status"] == "running"
        assert task["launch"]["branch"] == "agent-a"
    command(task_manager.cmd_result, agent="a", payload_json=json.dumps(payload))
    report = command(task_manager.cmd_merge, agents="a")["cleanup"][0]
    removable = scenario == "clean"
    assert report["worktree_removed"] is removable
    assert report["branch_removed"] is removable
    assert lane.exists() is not removable
    assert bool(git("branch", "--list", "agent-a")) is not removable


def test_recovery_only_reports_unowned_registered_lanes(runtime, request):
    repo, shelf, git, state, command = runtime
    owned = shelf / "attached"
    foreign = shelf / "foreign"
    unrelated = shelf / "plain"
    git("worktree", "add", "-b", "attached", owned)
    git("worktree", "add", "-b", "foreign", foreign)
    unrelated.mkdir()
    request.addfinalizer(unrelated.rmdir)
    request.addfinalizer((unrelated / "important").unlink)
    (foreign / "tracked").write_text("foreign change")
    (unrelated / "important").write_text("preserve")
    command(task_manager.cmd_attach, agent="a", worktree_path=str(owned), branch="attached")
    state["tasks"]["b"] = {"id": "b", "status": "running"}
    with pytest.raises(task_manager.TaskManagerError, match="already reserved"):
        command(task_manager.cmd_attach, agent="b", worktree_path=str(owned), branch="attached")
    with pytest.raises(task_manager.TaskManagerError, match="matching named branch"):
        command(task_manager.cmd_attach, agent="b", worktree_path=str(foreign), branch="wrong")
    report = command(task_manager.cmd_recover, prune_orphans=True)
    assert (foreign / "tracked").read_text() == "foreign change"
    assert (unrelated / "important").read_text() == "preserve"
    assert report["orphan_worktrees"] == [str(foreign)]
    assert report["pruned_orphans"] is False
