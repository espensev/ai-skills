"""Exercise the runs report of the refine-doc-tree inventory on a built Git history."""
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "skills-src/refine-doc-tree/files/scripts/inventory.ps1"
TAB = "\t"


def parse(text):
    """Return the report's sections keyed by header, and its summary as a dict."""
    sections, summary, header = {}, {}, None
    for line in text.splitlines():
        if line.startswith("# runs="):
            for item in line[2:].split(" "):
                key, _, value = item.partition("=")
                summary[key] = value
        elif line.startswith("#"):
            header = line[1:].split(TAB)[0]
            sections[header] = []
        elif line.strip() and header:
            sections[header].append(line.split(TAB))
    return sections, summary


@unittest.skipUnless(shutil.which("pwsh") and shutil.which("git"), "needs pwsh and git on PATH")
class RunsReport(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="refine-runs-")
        self.addCleanup(self._tmp.cleanup)
        self.base = Path(self._tmp.name)
        self.repo = self.base / "repo"
        self.docs = self.repo / "docs"
        for folder in ("docs/sub", "guides"):
            (self.repo / folder).mkdir(parents=True)
        self.git("init", "-q", "-b", "main")
        self.git("config", "user.email", "fixture@example.invalid")
        self.git("config", "user.name", "Fixture")
        self.git("config", "core.autocrlf", "false")
        self.write("README.md", ["root"])
        self.write("docs/a.md", [f"a {n}" for n in range(1, 11)])
        self.write("docs/sub/b.md", [f"b {n}" for n in range(1, 21)])
        self.write("docs/note book.md", ["one", "two"])
        self.commit("base", "2026-01-01")

        # Pull request 5 is the pass, merged from its lane. It also adds an
        # asset and a page the owner ignores, which are not pages of the report.
        self.git("checkout", "-q", "-b", "wt/refine-doc-tree-pass-20260105")
        self.write("docs/a.md", ["a 1", "a 2", "a three", "a four", "a five", "a six", "a 6", "a 7", "a 8", "a 9", "a 10"])
        self.write("docs/sub/b.md", [f"b {n}" for n in range(1, 6)] + ["b inserted"] + [f"b {n}" for n in range(6, 21)])
        self.write("docs/note book.md", ["one", "two changed"])
        self.write("docs/data.json", ["{", '  "asset": true', "}"])
        self.write("docs/old/notes.md", ["old"])
        self.commit("pass edits", "2026-01-05")
        self.merge("Merge pull request #5 from fixture/wt/refine-doc-tree-pass-20260105", "wt/refine-doc-tree-pass-20260105", "2026-01-05")

        # Pull request 6 is a squash merge. A later commit names it in its body only.
        self.write("docs/a.md", self.read("docs/a.md") + ["a seven", "a eight", "a nine", "a ten", "a eleven"])
        self.commit("Edit page (#6)", "2026-01-06")
        self.write("docs/a.md", self.read("docs/a.md") + ["a twelve", "a thirteen"])
        self.commit("Follow-up notes", "2026-01-06", body="Related work: Edit page (#6)")

        # A pass lane merged for another tree, and a merge whose body alone names the lane.
        self.git("checkout", "-q", "-b", "wt/refine-doc-tree-pass-20260107")
        self.write("guides/x.md", ["x 1", "x 2", "x 3"])
        self.commit("other tree", "2026-01-07")
        self.merge("Merge pull request #8 from fixture/wt/refine-doc-tree-pass-20260107", "wt/refine-doc-tree-pass-20260107", "2026-01-07")
        self.git("checkout", "-q", "-b", "other")
        self.write("README.md", ["root", "changed by another pull request"])
        self.commit("other work", "2026-01-07")
        self.git("merge", "-q", "--no-ff", "-m", "Merge pull request #7 from fixture/other", "-m",
                 "The body mentions refine-doc-tree-pass, but this is not a pass.", "other", date="2026-01-07")

        self.write(".git/info/exclude", ["docs/.refine-doc-tree/"])
        self.write("docs/.refine-doc-tree/ignore", ["old/"])
        self.write("docs/.refine-doc-tree/ledger.tsv", [
            "run\t2026-01-04\tlight deep=4 fixed=1",
            "run\t2026-01-05\tlight deep=2 fixed=2 lines=33->35 never=5->3 PR=5",
            "run\t2026-01-06\tlight deep=4 clean=4 lines=35->40 never=3->3 PR=6",
            "run\t2026-01-06\tlight deep=4 clean=4 lines=35->40 never=3->3 PR=6",
            "run\t2026-01-07\tlight deep=4 clean=4 lines=40->40 never=3->3 condensed=0 PR=none",
            "run\t2026-01-08\tlight deep=4 PR=99",
            "proposal\tP1\tmerge\ta.md\tinto sub/b.md\tSame page.\t2026-01-06\topen",
            "proposal\tP2\tlink\tREADME.md\t-\tNo link.\t2026-01-05\tdone",
        ])

    def git(self, *arguments, date=None):
        env = dict(os.environ)
        if date:
            env.update(GIT_AUTHOR_DATE=f"{date}T10:00:00+01:00", GIT_COMMITTER_DATE=f"{date}T10:00:00+01:00")
        subprocess.run(["git", "-C", str(self.repo), *arguments], check=True, env=env, capture_output=True)

    def commit(self, message, date, body=None):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", message, *(["-m", body] if body else []), date=date)

    def merge(self, message, branch, date):
        self.git("checkout", "-q", "main")
        self.git("merge", "-q", "--no-ff", "-m", message, branch, date=date)

    def write(self, relative, lines):
        path = self.repo / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")

    def read(self, relative):
        return (self.repo / relative).read_text(encoding="utf-8").splitlines()

    def report(self, *arguments, root=None):
        result = subprocess.run(["pwsh", "-NoProfile", "-File", str(SCRIPT), "-Root", str(root or self.docs), *arguments],
                                capture_output=True, text=True, encoding="utf-8")
        return result.returncode, result.stdout

    def test_passes_pages_and_totals(self):
        code, out = self.report("-Runs")
        self.assertEqual(code, 0, out)
        sections, summary = parse(out)
        # Columns: date, budget, read, pages, added, deleted, condensed, merged, never, lines, pr, ledger, commit.
        rows = {row[10]: row for row in sections["date"]}
        self.assertEqual(sorted(rows), ["-", "5", "6", "99", "none"])
        self.assertEqual(rows["5"][3:6], ["3", "6", "4"])
        self.assertEqual((rows["5"][0], rows["5"][11]), ("2026-01-05", "yes"))
        self.assertEqual(rows["6"][3:6], ["1", "5", "0"])
        self.assertEqual(rows["none"][3:6], ["0", "0", "0"])
        self.assertEqual(rows["99"][3:6], ["", "", ""])
        self.assertEqual(rows["-"][3:6], ["", "", ""])
        self.assertEqual({row[0]: row[1:4] for row in sections["path"]}, {
            "a.md": ["2", "9", "3"],
            "note book.md": ["1", "1", "1"],
            "sub/b.md": ["1", "1", "0"],
        })
        self.assertEqual([(row[0], row[1]) for row in sections["proposal"]], [("P1", "open"), ("P2", "done")])
        self.assertEqual(summary, {
            "runs": "5", "with_changes": "2", "uncounted": "2", "pages": "3", "added": "11", "deleted": "4",
            "docs": "3", "lines_now": "41", "tree_lines": "33->40", "proposals_open": "1", "proposals_total": "2",
            "since": "all", "git": "yes",
        })

    def test_the_repository_as_root_counts_the_other_tree(self):
        code, out = self.report("-Runs", root=self.repo)
        self.assertEqual(code, 0, out)
        sections, summary = parse(out)
        # Without the ledger, both lane merges touched this root; the body-only merge does not count.
        # The ignore file belongs to the docs root, so the ignored page is a page of this root.
        rows = {row[10]: row for row in sections["date"]}
        self.assertEqual(sorted(rows), ["5", "8"])
        self.assertEqual(rows["5"][3:6], ["4", "7", "4"])
        self.assertEqual(rows["8"][3:6], ["1", "3", "0"])
        self.assertEqual((rows["8"][10], rows["8"][11]), ("8", "no"))
        self.assertEqual(sorted(row[0] for row in sections["path"]),
                         ["docs/a.md", "docs/note book.md", "docs/old/notes.md", "docs/sub/b.md", "guides/x.md"])
        self.assertEqual([summary[key] for key in ("runs", "with_changes", "uncounted", "pages", "added", "deleted", "docs", "lines_now")],
                         ["2", "2", "0", "5", "10", "4", "6", "47"])

    def test_since_and_top(self):
        sections, summary = parse(self.report("-Runs", "-Since", "2026-01-06")[1])
        self.assertEqual([row[10] for row in sections["date"]], ["6", "none", "99"])
        self.assertEqual([summary[key] for key in ("runs", "with_changes", "uncounted", "pages", "added", "deleted", "tree_lines", "since")],
                         ["3", "1", "1", "1", "5", "0", "35->40", "2026-01-06"])
        sections, _ = parse(self.report("-Runs", "-Top", "1")[1])
        self.assertEqual([row[0] for row in sections["path"]], ["a.md"])

    def test_without_a_ledger(self):
        (self.docs / ".refine-doc-tree/ledger.tsv").unlink()
        sections, summary = parse(self.report("-Runs")[1])
        # The lane merge that touched only guides is not a pass of this tree.
        self.assertEqual([row[10] for row in sections["date"]], ["5"])
        self.assertEqual([summary[key] for key in ("runs", "with_changes", "pages", "added", "deleted")], ["1", "1", "3", "6", "4"])

    def test_without_git(self):
        target = self.base / "copy"
        shutil.copytree(self.docs, target)
        sections, summary = parse(self.report("-Runs", root=target)[1])
        self.assertEqual([summary[key] for key in ("git", "runs", "with_changes", "uncounted", "pages", "lines_now")], ["no", "5", "0", "4", "0", "41"])

    def test_a_bad_date_is_refused(self):
        self.assertNotEqual(self.report("-Runs", "-Since", "yesterday")[0], 0)

    def test_no_passes(self):
        # A day after every pass leaves no pass. The proposals are not dated by the filter.
        sections, summary = parse(self.report("-Runs", "-Since", "2030-01-01")[1])
        self.assertEqual((sections["date"], sections["path"]), ([], []))
        self.assertEqual([summary[key] for key in ("runs", "with_changes", "uncounted", "pages", "added", "deleted", "docs")],
                         ["0", "0", "0", "0", "0", "0", "3"])
        # A repository without a pass and without a ledger. Without the ignore file, the ignored page is a page.
        fresh = self.base / "fresh"
        shutil.copytree(self.docs, fresh, ignore=shutil.ignore_patterns(".refine-doc-tree"))
        subprocess.run(["git", "-C", str(fresh), "init", "-q", "-b", "main"], check=True, capture_output=True)
        subprocess.run(["git", "-C", str(fresh), "-c", "core.autocrlf=false", "add", "-A"], check=True, capture_output=True)
        subprocess.run(["git", "-C", str(fresh), "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", "commit", "-q", "-m", "base"],
                       check=True, capture_output=True)
        sections, summary = parse(self.report("-Runs", root=fresh)[1])
        self.assertEqual((sections["date"], sections["path"], sections["proposal"]), ([], [], []))
        self.assertEqual([summary[key] for key in ("runs", "git", "docs", "lines_now")], ["0", "yes", "4", "42"])

    def test_names_git_quotes_in_text(self):
        names = ["docs/café.md"]
        self.git("checkout", "-q", "-b", "wt/refine-doc-tree-pass-20260108")
        self.write("docs/café.md", ["café 1"])
        try:
            self.write('docs/say "hello".md', ["hi"])
            names.append('docs/say "hello".md')
        except OSError:
            pass  # Windows allows no quote in a file name.
        self.commit("names git quotes", "2026-01-08")
        self.merge("Merge pull request #9 from fixture/wt/refine-doc-tree-pass-20260108", "wt/refine-doc-tree-pass-20260108", "2026-01-08")
        sections, _ = parse(self.report("-Runs")[1])
        rows = {row[10]: row for row in sections["date"]}
        self.assertEqual(rows["9"][3:6], [str(len(names)), str(len(names)), "0"])
        listed = {row[0] for row in sections["path"]} - {"a.md", "note book.md", "sub/b.md"}
        self.assertEqual(sorted(listed), [name.removeprefix("docs/") for name in names])

    def test_unreadable_history_is_unknown_not_zero(self):
        shallow = self.base / "shallow"
        subprocess.run(["git", "clone", "-q", "--depth", "1", "--no-local", str(self.repo), str(shallow)], check=True, capture_output=True)
        shutil.copytree(self.docs / ".refine-doc-tree", shallow / "docs/.refine-doc-tree")
        # The only commit is the boundary. Pull request 7 resolves to it, and its parent is missing.
        with (shallow / "docs/.refine-doc-tree/ledger.tsv").open("a", encoding="utf-8", newline="\n") as stream:
            stream.write("run\t2026-01-07\tlight deep=4 PR=7\n")
        sections, summary = parse(self.report("-Runs", root=shallow / "docs")[1])
        rows = {row[10]: row for row in sections["date"]}
        self.assertEqual(rows["7"][3:6], ["", "", ""])
        self.assertEqual([summary[key] for key in ("runs", "with_changes", "uncounted", "pages", "added", "deleted")],
                         ["6", "0", "5", "0", "0", "0"])

    def test_a_link_to_the_repository(self):
        alias = self.base / "alias"
        try:
            if os.name == "nt":
                import _winapi
                _winapi.CreateJunction(str(self.repo), str(alias))
            else:
                alias.symlink_to(self.repo, target_is_directory=True)
        except (ImportError, OSError, AttributeError) as error:
            self.skipTest(f"cannot create a link: {error}")

        def remove_link():
            try:
                os.rmdir(alias)
            except OSError:
                alias.unlink()

        self.addCleanup(remove_link)
        # Git names the root's place itself, so the link spells the same tree.
        linked, expected = parse(self.report("-Runs", root=alias / "docs")[1]), parse(self.report("-Runs")[1])
        self.assertEqual(linked[1], expected[1])
        self.assertEqual({row[0]: row[1:4] for row in linked[0]["path"]}, {row[0]: row[1:4] for row in expected[0]["path"]})

    def test_the_survey_is_unchanged(self):
        code, out = self.report("-Format", "summary")
        self.assertEqual(code, 0, out)
        self.assertTrue(out.splitlines()[0].startswith("# docs=3 "), out)


if __name__ == "__main__":
    unittest.main()
