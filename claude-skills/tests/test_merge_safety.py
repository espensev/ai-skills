# ruff: noqa: E402
"""Tests for merge.py — conflict detection, backup behavior, path containment."""

import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

from task_runtime.merge import git_worktree_inventory, match_worktree_record, merge_runtime, run_git_runtime, worktree_identity


def _stub_state(tasks: dict) -> dict:
    return {"tasks": tasks}


def _noop(*args, **kwargs):
    pass


def _noop_return(val):
    def inner(*args, **kwargs):
        return val
    return inner


def _make_merge_kwargs(tmp: Path, state: dict, **overrides):
    """Build the full kwargs for merge_runtime with sensible defaults."""
    return {
        "load_state_fn": lambda: state,
        "save_state_fn": _noop,
        "now_iso_fn": lambda: "2026-01-01T00:00:00Z",
        "ensure_task_runtime_fields_fn": lambda t: (
            t.setdefault("launch", {}),
            t.setdefault("agent_result", {}),
            t.setdefault("merge", {}),
            False,
        )[-1],
        "normalize_string_list_fn": lambda v: list(v) if isinstance(v, list) else [],
        "safe_resolve_fn": lambda p: (tmp / p).resolve(),
        "persist_execution_manifest_fn": _noop,
        "resolve_recorded_path_fn": lambda p: Path(p),
        "display_runtime_path_fn": lambda p: str(p),
        "match_worktree_record_fn": lambda *a: None,
        "cleanup_task_worktree_fn": lambda *a: {"worktree_removed": False, "branch_removed": False},
        "git_worktree_inventory_fn": lambda: {"available": False, "worktrees": []},
        "run_git_runtime_fn": lambda cmd: MagicMock(returncode=1, stdout="", stderr=""),
        **overrides,
    }


class TestGitWorktreeInventoryRootGuard(unittest.TestCase):
    """Git operations must target the configured repository itself, not a parent."""

    def test_nested_root_is_rejected_before_worktree_inventory(self):
        configured_root = Path(tempfile.mkdtemp())
        repository_root = configured_root.parent
        try:
            top_level = MagicMock(returncode=0, stdout=f"{repository_root}\n", stderr="")
            with patch("task_runtime.merge.run_git_runtime", return_value=top_level) as run_git:
                inventory = git_worktree_inventory(root=configured_root)

            self.assertFalse(inventory["available"])
            self.assertEqual(inventory["worktrees"], [])
            self.assertIn("refusing parent-repository operations", inventory["error"])
            run_git.assert_called_once_with(["rev-parse", "--show-toplevel"], root=configured_root)
        finally:
            shutil.rmtree(configured_root)

    def test_exact_repository_root_allows_worktree_inventory(self):
        configured_root = Path(tempfile.mkdtemp())
        try:
            top_level = MagicMock(returncode=0, stdout=f"{configured_root}\n", stderr="")
            worktrees = MagicMock(
                returncode=0,
                stdout=f"worktree {configured_root}\nHEAD abc123\nbranch refs/heads/main\n\n",
                stderr="",
            )
            with patch("task_runtime.merge.run_git_runtime", side_effect=[top_level, worktrees]) as run_git:
                inventory = git_worktree_inventory(root=configured_root)

            self.assertTrue(inventory["available"])
            self.assertEqual(inventory["worktrees"][0]["path"], str(configured_root.resolve()))
            self.assertEqual(inventory["worktrees"][0]["branch"], "main")
            self.assertEqual(run_git.call_count, 2)
        finally:
            shutil.rmtree(configured_root)


class TestMergePreservation(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        # Match the runtime's resolved paths even when Windows TEMP uses an 8.3 alias.
        base = Path(tmp.name).resolve()
        self.repo = base / "dest"
        self.lane = base / "source"
        self.repo.mkdir()
        self.lane.mkdir()
        self.files = ["first", "target"]
        for name in self.files:
            (self.lane / name).write_text("incoming")
        self.task = {
            "id": "a", "status": "done", "launch": {"worktree_path": str(self.lane)},
            "agent_result": {"status": "done", "files_modified": self.files},
        }
        self.state = _stub_state({"a": self.task})
        self.cleanup = MagicMock(return_value={})

    def merge(self, **kwargs):
        return merge_runtime(**_make_merge_kwargs(self.repo, self.state, cleanup_task_worktree_fn=self.cleanup, **kwargs))

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.repo, check=True, capture_output=True).stdout

    def setup_git(self):
        self.git("init", "-b", "main")
        for name in ("target", "other"):
            (self.repo / name).write_text("original")
        self.git("add", "target", "other")
        self.git("-c", "user.name=Test", "-c", "user.email=test@example.org", "commit", "-m", "base")
        (self.repo / "other").write_text("staged")
        self.git("add", "other")
        (self.repo / "other").write_text("unstaged")

        self.lane_head = self.git("rev-parse", "HEAD").decode().strip()
        (self.lane / ".git").write_text("synthetic attachment")
        self.task["launch"]["branch"] = "agent-a"
        self.task["launch"]["cleanup_attachment"] = {
            "path": str(self.lane), "branch": "agent-a", "identity": worktree_identity(self.lane),
        }

    def git_merge(self):
        # Simulate the linked checkout only. All receiver status and index checks run against real Git.
        inventory = git_worktree_inventory(root=self.repo)
        inventory["worktrees"].append({"path": str(self.lane), "branch": "agent-a", "head": self.lane_head})
        result = self.merge(
            git_worktree_inventory_fn=lambda: inventory,
            match_worktree_record_fn=lambda *args: match_worktree_record(*args, root=self.repo),
            run_git_runtime_fn=lambda args: run_git_runtime(args, root=self.repo),
        )
        self.assertEqual(self.git("show", ":other"), b"staged")
        self.assertEqual((self.repo / "other").read_text(), "unstaged")
        self.assertEqual(self.git("stash", "list"), b"")
        return result

    def test_empty_selection_never_touches_git(self):
        self.state["tasks"].clear()
        git = MagicMock()
        inventory = MagicMock(return_value={"available": True})
        result = self.merge(git_worktree_inventory_fn=inventory, run_git_runtime_fn=git)
        self.assertEqual(result["status"], "nothing_to_merge")
        git.assert_not_called()
        inventory.assert_not_called()

    def test_preserves_unrelated_index_and_working_tree(self):
        self.setup_git()
        result = self.git_merge()
        self.assertEqual(result["status"], "merged")
        self.assertEqual(self.git("show", ":target"), b"original")
        self.assertEqual((self.repo / "target").read_text(), "incoming")

    def test_mixed_target_stops_entire_batch(self):
        self.setup_git()
        (self.repo / "target").write_text("user staged")
        self.git("add", "target")
        (self.repo / "target").write_text("user unstaged")
        result = self.git_merge()
        self.assertEqual(result["status"], "conflicts")
        self.assertEqual(self.git("show", ":target"), b"user staged")
        self.assertEqual((self.repo / "target").read_text(), "user unstaged")
        self.assertFalse((self.repo / "first").exists())
        self.cleanup.assert_not_called()

    def test_conflicting_worktree_metadata_stops_merge(self):
        self.setup_git()
        self.task["agent_result"]["branch"] = "other"
        self.assertEqual(self.git_merge()["status"], "conflicts")
        self.assertFalse((self.repo / "first").exists())
        self.cleanup.assert_not_called()

    def test_reported_path_alone_does_not_authorize_copying(self):
        self.setup_git()
        self.task["launch"].pop("cleanup_attachment")
        self.assertEqual(self.git_merge()["status"], "conflicts")
        self.assertFalse((self.repo / "first").exists())
        self.cleanup.assert_not_called()

    def test_shared_attachment_blocks_copying(self):
        self.setup_git()
        self.state["tasks"]["b"] = {"id": "b", "status": "running", "launch": {"worktree_path": str(self.lane)}}
        self.assertEqual(self.git_merge()["status"], "conflicts")
        self.assertFalse((self.repo / "first").exists())
        self.cleanup.assert_not_called()

    def test_newer_commit_in_receiver_blocks_stale_file_copy(self):
        self.setup_git()
        (self.repo / "target").write_text("newer")
        self.git("-c", "user.name=Fixture", "-c", "user.email=test@example.org",
                 "commit", "--only", "-m", "parallel change", "--", "target")
        self.assertEqual(self.git_merge()["status"], "conflicts")
        self.assertEqual((self.repo / "target").read_text(), "newer")
        self.assertFalse((self.repo / "first").exists())
        self.cleanup.assert_not_called()

    def test_staged_deletion_stays_deleted(self):
        self.setup_git()
        self.git("rm", "target")
        self.assertEqual(self.git_merge()["status"], "conflicts")
        self.assertFalse((self.repo / "target").exists())
        self.assertFalse((self.repo / "first").exists())

    def test_ignored_or_untracked_target_is_preserved(self):
        self.setup_git()
        (self.repo / "first").write_text("local output")
        for ignored in (False, True):
            if ignored:
                (self.repo / ".gitignore").write_text("first")
            self.assertEqual(self.git_merge()["status"], "conflicts")
            self.assertEqual((self.repo / "first").read_text(), "local output")

    def test_hidden_local_change_is_preserved(self):
        self.setup_git()
        self.git("update-index", "--assume-unchanged", "target")
        (self.repo / "target").write_text("local work")
        self.assertEqual(self.git_merge()["status"], "conflicts")
        self.assertEqual((self.repo / "target").read_text(), "local work")

    def test_copy_failure_restores_previous_files(self):
        (self.repo / "first").write_text("original")
        copy = shutil.copy2

        def fail_copy(src, dst, **kwargs):
            if Path(src) == self.lane / "target":
                raise OSError("simulated copy failure")
            return copy(src, dst, **kwargs)

        with patch("task_runtime.merge.shutil.copy2", side_effect=fail_copy):
            result = self.merge()
        self.assertEqual(result["status"], "conflicts")
        self.assertEqual((self.repo / "first").read_text(), "original")
        self.assertFalse((self.repo / "target").exists())
        self.cleanup.assert_not_called()

    def test_failure_during_backup_preserves_all_targets(self):
        (self.repo / "target").write_text("original")
        copy = shutil.copy2

        def fail_backup(src, dst, **kwargs):
            if Path(src) == self.repo / "target":
                raise OSError("simulated backup failure")
            return copy(src, dst, **kwargs)

        with patch("task_runtime.merge.shutil.copy2", side_effect=fail_backup):
            result = self.merge()
        self.assertEqual(result["status"], "conflicts")
        self.assertIn("backup failed", self.task["merge"]["detail"])
        self.assertEqual((self.repo / "target").read_text(), "original")
        self.assertFalse((self.repo / "first").exists())
        self.cleanup.assert_not_called()

    def test_later_task_overlap_cancels_earlier_writes(self):
        self.state["tasks"]["b"] = dict(self.task, id="b", group=2, agent_result={
            "status": "done", "files_modified": ["./target"],
        })
        result = self.merge()
        self.assertEqual(result["status"], "conflicts")
        self.assertEqual(result["merged"], [])
        self.assertFalse(any(self.repo.iterdir()))
        self.cleanup.assert_not_called()


class TestMergePathContainment(unittest.TestCase):
    """Path traversal attempts should be caught as conflicts."""

    def test_path_escape_is_conflict(self):
        tmp = Path(tempfile.mkdtemp())
        try:
            worktree = tmp / "worktree"
            worktree.mkdir()

            state = _stub_state({
                "a": {
                    "id": "a",
                    "name": "alpha",
                    "status": "done",
                    "group": 1,
                    "launch": {"worktree_path": str(worktree)},
                    "agent_result": {"status": "done", "files_modified": ["../../../etc/passwd"]},
                    "merge": {},
                },
            })

            kwargs = _make_merge_kwargs(
                tmp,
                state,
                resolve_recorded_path_fn=lambda p: Path(p),
                match_worktree_record_fn=lambda path, branch, inv: {"path": str(worktree), "branch": ""},
            )
            merge_runtime(["a"], plan_id=None, **kwargs)

            # The traversal path should show up as a conflict
            task_merge = state["tasks"]["a"].get("merge", {})
            self.assertIn("../../../etc/passwd", task_merge.get("conflicts", []))
        finally:
            shutil.rmtree(tmp)


class TestMergeMissingWorktree(unittest.TestCase):
    """Missing worktree path should produce a conflict, not crash."""

    def test_missing_worktree_is_conflict(self):
        tmp = Path(tempfile.mkdtemp())
        try:
            state = _stub_state({
                "a": {
                    "id": "a",
                    "name": "alpha",
                    "status": "done",
                    "group": 1,
                    "launch": {"worktree_path": ""},
                    "agent_result": {"status": "done", "files_modified": ["file.py"]},
                    "merge": {},
                },
            })
            kwargs = _make_merge_kwargs(tmp, state)
            merge_runtime(["a"], plan_id=None, **kwargs)

            task_merge = state["tasks"]["a"].get("merge", {})
            self.assertEqual(task_merge.get("status"), "conflict")
        finally:
            shutil.rmtree(tmp)


if __name__ == "__main__":
    unittest.main()
