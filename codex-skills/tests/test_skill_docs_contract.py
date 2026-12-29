"""Contract tests for package docs and exported file layout."""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SKILLS = ROOT / "skills"
README = ROOT / "README.md"
PORTABILITY_NOTES = ROOT / "docs" / "skill-portability-notes.md"
PLAN_006 = ROOT / "examples" / "plan-006-skill-ecosystem.json"
INSTALL_MANIFEST = ROOT / "package" / "install-manifest.json"
JSON_OUTPUT_EXAMPLES = ROOT / "docs" / "json-output-examples.md"
PROGRAM_FLOW = ROOT / "docs" / "program-flow.md"
PRODUCT_BACKLOG = ROOT / "docs" / "product-cost-optimization-backlog.md"
FILE_MAP = ROOT / "docs" / "file-map.md"
EXAMPLES_README = ROOT / "examples" / "README.md"
MANAGER_SKILL = SKILLS / "manager" / "SKILL.md"
DEEP_AUDIT_SKILL = SKILLS / "deep-audit" / "SKILL.md"
DIAGNOSING_BUGS_SKILL = SKILLS / "diagnosing-bugs" / "SKILL.md"
DEEP_AUDIT_MODE_CONTRACT = SKILLS / "deep-audit" / "references" / "mode-contracts.md"
DEEP_AUDIT_STATE_CONTRACT = SKILLS / "deep-audit" / "references" / "state-and-report-contracts.md"
MEMORY_MANAGEMENT_SKILL = SKILLS / "memory-management" / "SKILL.md"
REPO_CONVENTIONS_SKILL = SKILLS / "repo-conventions" / "SKILL.md"
BROWSER_CONTROL_SKILL = SKILLS / "browser-control" / "SKILL.md"
BROWSER_CONTROL_CDP = SKILLS / "browser-control" / "cdp.mjs"
BROWSER_CONTROL_CODEX_INTEGRATION = SKILLS / "browser-control" / "CODEX-INTEGRATION.md"
USAGE_STATS_SKILL = SKILLS / "usage-stats" / "SKILL.md"
EVAL_CASES = ROOT / "eval" / "cases" / "light-skill-cases.json"
EVAL_RESPONSES = ROOT / "eval" / "responses.mock.json"
EVAL_RESULTS = ROOT / "eval" / "results" / "latest.json"


class TestSkillDocsContract(unittest.TestCase):
    def test_committed_light_eval_snapshot_matches_fixtures(self):
        completed = subprocess.run(
            [
                sys.executable,
                str(ROOT / "scripts" / "eval_skills.py"),
                "--cases",
                str(EVAL_CASES),
                "--responses",
                str(EVAL_RESPONSES),
            ],
            cwd=ROOT,
            check=False,
            capture_output=True,
            text=True,
        )
        self.assertEqual(completed.returncode, 0, completed.stderr)

        evaluated = json.loads(completed.stdout)
        committed = json.loads(EVAL_RESULTS.read_text(encoding="utf-8"))
        cases = json.loads(EVAL_CASES.read_text(encoding="utf-8"))
        responses = json.loads(EVAL_RESPONSES.read_text(encoding="utf-8"))
        case_ids = [case["id"] for case in cases]
        response_ids = [response["id"] for response in responses]
        self.assertEqual(len(case_ids), len(set(case_ids)), "eval case IDs must be unique")
        self.assertEqual(len(response_ids), len(set(response_ids)), "mock response IDs must be unique")
        self.assertEqual(set(case_ids), set(response_ids), "every eval case needs exactly one mock response")
        self.assertEqual(evaluated["summary"]["failed"], 0, "committed mock eval must be green")
        self.assertEqual(committed["cases"], "eval/cases/light-skill-cases.json")
        self.assertEqual(committed["responses"], "eval/responses.mock.json")
        self.assertEqual(
            committed["summary"],
            evaluated["summary"],
            "eval/results/latest.json summary is stale; refresh it with eval_skills.py",
        )
        self.assertEqual(
            committed["results"],
            evaluated["results"],
            "eval/results/latest.json results are stale; refresh them with eval_skills.py",
        )

    def test_light_eval_rejects_duplicate_list_ids(self):
        duplicate_cases = [
            {"id": "duplicate", "skill": "qa", "checks": {}},
            {"id": "duplicate", "skill": "review", "checks": {}},
        ]
        with tempfile.TemporaryDirectory() as temp_dir:
            temp_root = Path(temp_dir)
            cases_path = temp_root / "cases.json"
            responses_path = temp_root / "responses.json"
            cases_path.write_text(json.dumps(duplicate_cases), encoding="utf-8")
            responses_path.write_text("[]", encoding="utf-8")
            completed = subprocess.run(
                [
                    sys.executable,
                    str(ROOT / "scripts" / "eval_skills.py"),
                    "--cases",
                    str(cases_path),
                    "--responses",
                    str(responses_path),
                ],
                cwd=ROOT,
                check=False,
                capture_output=True,
                text=True,
            )

        self.assertNotEqual(completed.returncode, 0)
        self.assertIn("Duplicate eval id: duplicate", completed.stderr)

    def test_every_installable_skill_has_an_eval_case(self):
        manifest = json.loads(INSTALL_MANIFEST.read_text(encoding="utf-8"))
        cases = json.loads(EVAL_CASES.read_text(encoding="utf-8"))
        installable = set(manifest["default_skills"] + manifest["optional_skills"])
        covered = {case["skill"] for case in cases}
        self.assertEqual(installable, covered)

    def test_expected_export_files_exist(self):
        expected = [
            ROOT / "AGENTS.md",
            ROOT / "planning-contract.md",
            ROOT / "plan-schema.md",
            ROOT / "analysis-schema.md",
            ROOT / "project.toml.template",
            ROOT / "pyproject.toml",
            ROOT / "package" / "install-manifest.json",
            ROOT / "scripts" / "task_constants.py",
            ROOT / "scripts" / "task_manager.py",
            ROOT / "scripts" / "task_models.py",
            ROOT / "scripts" / "analysis" / "__init__.py",
            ROOT / "scripts" / "analysis" / "basic_provider.py",
            ROOT / "scripts" / "analysis" / "derived.py",
            ROOT / "scripts" / "analysis" / "dotnet_cli_provider.py",
            ROOT / "scripts" / "analysis" / "engine.py",
            ROOT / "scripts" / "analysis" / "models.py",
            ROOT / "scripts" / "analysis" / "planning_context.py",
            ROOT / "scripts" / "analysis" / "relations.py",
            ROOT / "scripts" / "analysis" / "signals.py",
            ROOT / "scripts" / "task_runtime" / "__init__.py",
            ROOT / "scripts" / "task_runtime" / "artifacts.py",
            ROOT / "scripts" / "task_runtime" / "bootstrap.py",
            ROOT / "scripts" / "task_runtime" / "config.py",
            ROOT / "scripts" / "task_runtime" / "execution.py",
            ROOT / "scripts" / "task_runtime" / "plans.py",
            ROOT / "scripts" / "task_runtime" / "specs.py",
            ROOT / "scripts" / "task_runtime" / "state.py",
            ROOT / "scripts" / "task_runtime" / "telemetry.py",
            ROOT / "scripts" / "task_runtime" / "validation.py",
            ROOT / "docs" / "skill-portability-notes.md",
            SKILLS / "audit-gated-subagents" / "SKILL.md",
            SKILLS / "deep-audit" / "SKILL.md",
            SKILLS / "discover" / "SKILL.md",
            SKILLS / "manager" / "SKILL.md",
            SKILLS / "memory-management" / "SKILL.md",
            SKILLS / "qa" / "SKILL.md",
            SKILLS / "repo-conventions" / "SKILL.md",
            SKILLS / "land" / "SKILL.md",
            SKILLS / "skill-authoring" / "SKILL.md",
            SKILLS / "usage-stats" / "SKILL.md",
        ]
        for path in expected:
            self.assertTrue(path.exists(), f"Missing exported file: {path}")

    def test_project_template_uses_init_placeholders(self):
        template_text = (ROOT / "project.toml.template").read_text(encoding="utf-8")
        self.assertIn("{{PROJECT_NAME}}", template_text)
        self.assertIn("{{TEST_LINE}}", template_text)
        self.assertIn("{{TEST_FAST_LINE}}", template_text)
        self.assertIn("{{TEST_FULL_LINE}}", template_text)
        self.assertIn("{{COMPILE_LINE}}", template_text)
        self.assertNotIn('test = ""', template_text)
        self.assertIn("[analysis]", template_text)
        self.assertIn('mode = "auto"', template_text)
        self.assertIn('providers = ["dotnet-cli"]', template_text)
        self.assertIn("include-globs", template_text)

    def test_readme_describes_install_flow(self):
        text = README.read_text(encoding="utf-8")
        self.assertIn("python scripts/task_manager.py init --force", text)
        self.assertIn("python -m pip install -e .[dev]", text)
        self.assertIn('cp -r "$d"', text)
        self.assertIn("cp -r scripts/analysis", text)
        self.assertIn("cp -r scripts/task_runtime", text)
        self.assertIn("analysis-schema.md", text)
        self.assertIn("planning_context", text)
        self.assertIn("13 standard plan elements", text)
        self.assertIn("rollback strategy (R1–R3)", text)
        self.assertIn("skills/repo-conventions", text)
        self.assertIn("skills/audit-gated-subagents", text)
        self.assertIn("skills/deep-audit", text)
        self.assertIn("skills/memory-management", text)
        self.assertIn("skills/skill-authoring", text)

    def test_readme_has_valid_code_fences_and_no_pasted_python(self):
        text = README.read_text(encoding="utf-8")
        self.assertIn("```bash", text)
        self.assertIn("```toml", text)
        self.assertNotIn('cp -r ""', text)
        self.assertNotIn("from __future__ import annotations", text)
        self.assertNotIn("unittest.main()", text)

    def test_readme_install_examples_cover_manifest_skills(self):
        text = README.read_text(encoding="utf-8")
        manifest = json.loads(INSTALL_MANIFEST.read_text(encoding="utf-8"))
        for skill in manifest["default_skills"] + manifest["optional_skills"]:
            self.assertIn(f"skills/{skill}", text, skill)

    def test_portability_notes_distinguish_package_and_installed_layouts(self):
        text = PORTABILITY_NOTES.read_text(encoding="utf-8")
        self.assertIn("## Package Layout", text)
        self.assertIn("## Installed Target Layout", text)
        self.assertIn("scripts/analysis/", text)
        self.assertIn("scripts/task_runtime/", text)
        self.assertIn("Do not describe the package `README.md`", text)
        self.assertNotIn(".codex/skills/README.md", text)

    def test_plan_006_no_longer_points_at_missing_readme(self):
        plan = json.loads(PLAN_006.read_text(encoding="utf-8"))
        serialized = json.dumps(plan, ensure_ascii=False)
        self.assertNotIn(".codex/skills/README.md", serialized)
        self.assertNotIn("AiSupervision.Launcher", serialized)

    def test_install_manifest_lists_default_skill_set(self):
        manifest = json.loads(INSTALL_MANIFEST.read_text(encoding="utf-8"))
        self.assertIn("manager", manifest["default_skills"])
        self.assertIn("discover", manifest["default_skills"])
        self.assertIn("qa", manifest["default_skills"])
        self.assertIn("land", manifest["default_skills"])
        self.assertIn("audit-gated-subagents", manifest["optional_skills"])
        self.assertIn("deep-audit", manifest["optional_skills"])
        self.assertIn("diagnosing-bugs", manifest["optional_skills"])
        self.assertIn("memory-management", manifest["optional_skills"])
        self.assertIn("repo-conventions", manifest["optional_skills"])
        self.assertIn("review", manifest["optional_skills"])
        self.assertIn("skill-authoring", manifest["optional_skills"])
        self.assertIn("usage-stats", manifest["optional_skills"])
        for removed in (
            "delegate",
            "documentation-lookup",
            "exa-search",
            "loop-master",
            "mcp-server-patterns",
            "parallel-agents-light",
            "planner",
            "review-controller",
            "smart-test",
            "verification-loop",
            "agent-report",
            "api-design",
            "backend-patterns",
            "deep-research",
            "e2e-testing",
            "frontend-patterns",
            "loop",
            "session-stats",
            "token-audit",
        ):
            self.assertNotIn(removed, manifest["default_skills"])
            self.assertNotIn(removed, manifest["optional_skills"])
            self.assertNotIn(removed, manifest["source_only_skills"])
            self.assertFalse((SKILLS / removed).exists(), f"Deleted skill still present: {removed}")
        self.assertNotIn("telemetry-live-ops", manifest["optional_skills"])
        self.assertIn("telemetry-live-ops", manifest["source_only_skills"])
        self.assertIn("scripts/task_manager.py", manifest["runtime_files"])
        self.assertIn("scripts/observe_to_eval.py", manifest["runtime_files"])
        self.assertIn("scripts/skill_feedback_loop.py", manifest["runtime_files"])
        self.assertIn("scripts/analysis", manifest["runtime_directories"])
        self.assertIn("scripts/task_runtime", manifest["runtime_directories"])

    def test_project_workers_require_explicit_selection_and_invocation(self):
        skill = SKILLS / "project-workers"
        manifest = json.loads(INSTALL_MANIFEST.read_text(encoding="utf-8"))
        self.assertIn(skill.name, manifest["source_only_skills"])
        self.assertNotIn(skill.name, manifest["default_skills"] + manifest["optional_skills"])
        _, header, guide = (skill / "SKILL.md").read_text(encoding="utf-8").split("---", 2)
        self.assertIn(f"name: {skill.name}", header.splitlines())
        self.assertNotIn("disable-model-invocation", header)
        policy = (skill / "agents/openai.yaml").read_text(encoding="utf-8")
        self.assertRegex(policy, r"(?m)^policy:\n +allow_implicit_invocation: false$")
        self.assertTrue((skill / "references/pilot.md").is_file())
        self.assertIn("references/pilot.md", guide)
        self.assertIn("one writer per path", guide)
        self.assertIn("Recount", guide)
        self.assertIn("final head", guide)
        guide = " ".join(guide.split())
        for term in (
            "verdict and revision", "gaps", "evidence", "next decision", "every blocker inline",
            "requested list inline", "cited answer inline", "inputs change", "contradicts a claim",
        ):
            self.assertIn(term, guide)
        for text in (guide, (skill / "README.md").read_text(encoding="utf-8")):
            self.assertNotRegex(text, r"(?i)\b(?:four|4)[\s-]+(?:short[\s-]+)?lines?\b")
            self.assertNotRegex(text, r"(?i)\b(?:refresh|reopen) (?:the |cited )?(?:results|evidence)\b")

    def test_repo_conventions_preserves_collapsed_playbooks(self):
        text = REPO_CONVENTIONS_SKILL.read_text(encoding="utf-8")
        self.assertIn("name: repo-conventions", text)
        for heading in (
            "## Repository-First Workflow",
            "## API Contracts",
            "## Backend Structure",
            "## Frontend Structure",
            "## Browser E2E",
            "## Current Research",
            "## Bounded Local Cycle",
            "## Output Contract",
        ):
            self.assertIn(heading, text)
        # Preserve what each playbook teaches without requiring a list of retired names.
        for practice in (
            "idempotency and conflict handling",
            "Are retries safe and bounded?",
            "Preserve focus order and complete keyboard access",
            "Do not hide deterministic bugs with global retries",
            "Separate sourced fact, inference, and recommendation",
            "Run the narrowest meaningful verification",
        ):
            self.assertIn(practice, " ".join(text.split()))

    def test_development_skills_remain_available_for_implicit_invocation(self):
        automatic = (
            "diagnosing-bugs",
            "docs-sync",
            "skill-authoring",
            "usage-stats",
        )
        for skill in automatic:
            text = (SKILLS / skill / "SKILL.md").read_text(encoding="utf-8")
            self.assertNotIn("disable-model-invocation:", text.split("---", 2)[1], skill)
            policy = SKILLS / skill / "agents" / "openai.yaml"
            if policy.exists():
                self.assertNotRegex(policy.read_text(encoding="utf-8"),
                                    r"allow_implicit_invocation:\s*false")

    def test_skill_descriptions_fit_codex_validation_limits(self):
        # The Agent Skills spec caps description at 1024 characters, Codex cuts
        # longer catalog lines, and skill validators reject angle brackets; an
        # unquoted YAML scalar must not contain ": " or " #" or it fails to parse.
        for skill_md in sorted(SKILLS.glob("*/SKILL.md")):
            skill = skill_md.parent.name
            frontmatter = skill_md.read_text(encoding="utf-8").split("---", 2)[1]
            line = next(l for l in frontmatter.splitlines() if l.startswith("description:"))
            value = line.removeprefix("description:").strip()
            if value.startswith('"'):
                self.assertTrue(value.endswith('"'), skill)
                description = value[1:-1]
            else:
                self.assertNotIn(": ", value, f"{skill}: quote a description that contains a colon")
                self.assertNotIn(" #", value, skill)
                description = value
            self.assertLessEqual(len(description), 1024, skill)
            self.assertNotRegex(description, r"[<>]", skill)

    def test_manager_uses_progressive_disclosure(self):
        manager = MANAGER_SKILL.read_text(encoding="utf-8")
        self.assertNotIn("### Phase 1: Load context", manager)
        reference_path = MANAGER_SKILL.parent / "references" / "planning-handoff.md"
        self.assertIn("references/planning-handoff.md", manager)
        planning = reference_path.read_text(encoding="utf-8")
        for step in ("planning-contract.md", "plan preflight", "plan create", "plan-add-agent",
                     "plan finalize", "plan approve", "plan execute", "go <plan-id> --json"):
            self.assertIn(step, planning)
        self.assertIn("Return the prepared plan for a plan-only request", planning)

    def test_collision_prone_skills_use_trigger_first_descriptions(self):
        for skill in (
            "deep-audit",
            "diagnosing-bugs",
            "qa",
            "manager",
            "review",
            "discover",
            "usage-stats",
        ):
            text = (SKILLS / skill / "SKILL.md").read_text(encoding="utf-8")
            description = next(line for line in text.splitlines() if line.startswith("description:"))
            description = description.removeprefix("description:").strip().strip('"')
            self.assertTrue(description.startswith("Use "), skill)
            self.assertIn("Do not use", description, skill)

    def test_diagnosing_bugs_attributes_hook_owner_and_exact_launcher(self):
        skill_text = DIAGNOSING_BUGS_SKILL.read_text(encoding="utf-8")
        skill_policy = " ".join(skill_text.split())
        for requirement in (
            "wrapped command and the hooks around it",
            "exact launcher token",
            "`python3` is not evidence about `python`",
            "Identify the owner before proposing a change",
            "installed plugin cache",
        ):
            self.assertIn(requirement, skill_policy)

    def test_browser_control_requires_devhome_cdp_attachment(self):
        skill_text = BROWSER_CONTROL_SKILL.read_text(encoding="utf-8")
        cdp_text = BROWSER_CONTROL_CDP.read_text(encoding="utf-8")
        integration_text = BROWSER_CONTROL_CODEX_INTEGRATION.read_text(encoding="utf-8")

        self.assertIn("--browser-url http://127.0.0.1:9000", skill_text)
        self.assertIn("use `9001` for the headless instance", skill_text)
        self.assertIn("Do not start it bare", skill_text)
        self.assertIn("MCP attachment preflight (required)", skill_text)
        self.assertIn("codex mcp get chrome-devtools --json", skill_text)
        self.assertIn("Do not call `list_pages`", skill_text)
        self.assertNotIn("one popup, acceptable", skill_text)
        self.assertIn("enabled plugin and visible MCP tools do not prove attachment", integration_text)
        self.assertIn("Never patch", integration_text)
        self.assertIn("codex mcp add chrome-devtools", integration_text)
        self.assertIn("Compare `list_pages` with `cdp.mjs tabs`", integration_text)
        for command in ("status", "tabs", "new", "goto", "eval", "text", "screenshot", "close"):
            self.assertIn(command, cdp_text)

    def test_browser_control_provider_lane_is_shared_headless_first_and_catalog_routed(self):
        skill_text = BROWSER_CONTROL_SKILL.read_text(encoding="utf-8")
        integration_text = BROWSER_CONTROL_CODEX_INTEGRATION.read_text(encoding="utf-8")

        for text in (" ".join(skill_text.split()), " ".join(integration_text.split())):
            self.assertIn("providerbrowser <provider>", text)
            self.assertIn("one shared browser process and endpoint per provider", text)
            self.assertIn("catalog-assigned", text)
            self.assertIn("headless by default", text)
            self.assertIn("login, CAPTCHA, consent, or attended work", text)
            self.assertIn("exact selected profile and configured executable", text)
            self.assertIn("open a new tab", text)
            self.assertIn("never start another browser merely to change its mode", text)
            self.assertIn("fail closed", text)
            self.assertIn("must not be described as isolated", text)
            self.assertIn("explicitly names or selects", text)
            self.assertIn("Do not infer", text)
        skill_policy = " ".join(skill_text.split())
        self.assertIn("$port = $browser.Port", skill_text)
        self.assertIn("node <skill-dir>/cdp.mjs --port $port tabs", skill_text)
        self.assertNotIn("--port 9010", skill_text)
        self.assertNotIn("127.0.0.1:9010", skill_text)
        self.assertIn("ProfileOwnerVerified = True", skill_policy)
        self.assertIn("Do not kill or restart", skill_policy)
        self.assertIn("Do not submit, send, post, purchase, delete, change account settings, or disclose data", skill_policy)
        self.assertIn("Do not call `list_pages`", integration_text)
        self.assertIn("ProfileOwnerVerified = True", integration_text)

    def test_current_docs_match_runtime_verify_surface(self):
        self.assertIn("validates build, tests, and readiness", README.read_text(encoding="utf-8"))
        manager_text = MANAGER_SKILL.read_text(encoding="utf-8")
        self.assertIn("optional follow-up audit findings", manager_text)
        self.assertIn("Do not claim that", manager_text)
        verify = (MANAGER_SKILL.parent / "references/verify.md").read_text(encoding="utf-8")
        self.assertIn("Criterion as written | PASS / FAIL / UNVERIFIED", verify)
        self.assertIn("separate backend gate result", verify)
        json_examples_text = JSON_OUTPUT_EXAMPLES.read_text(encoding="utf-8")
        self.assertIn("does not independently prove each natural-language", json_examples_text)
        self.assertIn("--poll SECONDS", PROGRAM_FLOW.read_text(encoding="utf-8"))

    def test_audit_packets_require_coverage_and_independent_evidence(self):
        skill = SKILLS / "audit-gated-subagents"
        checklist = "references/pass0-and-gates.md"
        self.assertIn(checklist, (skill / "SKILL.md").read_text(encoding="utf-8"))
        text = (skill / checklist).read_text(encoding="utf-8")
        self.assertIn("Deep / sampled / excluded / pending", text)
        self.assertIn("Work status | complete / partial / blocked", text)
        self.assertIn("confirmed | refuted | unverified", text)
        self.assertIn('Accept "no findings" only with', text)

    def test_audit_skill_keeps_every_review_step_open_to_the_fallback(self):
        # Sev's direction of 29 December 2026: the request authorizes dispatch.
        # No step may wait for an approval the owner did not offer, and a step
        # that requires a review must say what to do without a reviewer.
        skill = SKILLS / "audit-gated-subagents"
        skill_text = (skill / "SKILL.md").read_text(encoding="utf-8")
        text = (skill / "references/pass0-and-gates.md").read_text(encoding="utf-8")

        self.assertNotIn("Launch zero agents", skill_text)
        self.assertNotIn("user approval", skill_text)

        stopping = skill_text.split("## Establish the stopping point")[1].split("## Run the authorized phases")[0]
        step4 = skill_text.split("4. **Review the plan and specs.**")[1].split("5. **Implement")[0]
        step6 = skill_text.split("6. **Verify and report.**")[1]
        for section in (stopping, step4, step6):
            self.assertIn("no reviewer can run", section)
        self.assertIn("owner did not ask for one", stopping)
        self.assertIn("Otherwise review the plan in the controller thread", step4)
        self.assertIn("the same fallback as step 4", step6)

        gates = text.split("## Independent Review Gates")[1].split("## What To Skip")[0]
        self.assertIn("no reviewer can run", gates)
        skip = text.split("## What To Skip")[1].split("Keep:")[0]
        self.assertIn("fallback", skip)

    def test_deep_audit_guards_live_eval_regressions(self):
        skill_text = DEEP_AUDIT_SKILL.read_text(encoding="utf-8")
        self.assertIn("ceil(D / I)", skill_text)
        self.assertIn("redundant = total - required", skill_text)
        self.assertIn("explicit narrower user restriction", skill_text)
        self.assertIn("do not claim an activity was skipped", skill_text)
        state_text = DEEP_AUDIT_STATE_CONTRACT.read_text(encoding="utf-8")
        self.assertIn("every persisted state", state_text)
        mode_text = DEEP_AUDIT_MODE_CONTRACT.read_text(encoding="utf-8")
        self.assertIn("state transition, not an add-only note", mode_text)
        self.assertIn("denormalized current-state surfaces", mode_text)
        verify = DEEP_AUDIT_MODE_CONTRACT.parent / "modes" / "verify.md"
        verify_text = verify.read_text(encoding="utf-8")
        self.assertIn("live ownership and lifecycle accounting", verify_text)
        self.assertIn("MUST NOT recommend clearing", verify_text)
        self.assertIn("`Original:` or `Superseded:`", verify_text)

    def test_memory_management_uses_native_codex_surfaces(self):
        memory_text = MEMORY_MANAGEMENT_SKILL.read_text(encoding="utf-8")
        self.assertIn("Native `memory_summary.md`, generated and read-only", memory_text)
        self.assertIn("Native `MEMORY.md`, generated and read-only", memory_text)
        self.assertIn("extensions/ad_hoc/notes", memory_text)
        self.assertIn("explicitly asks to record, update, or retire", memory_text)
        self.assertIn("controller_machine_id", memory_text)
        self.assertIn("target_machine_ids", memory_text)
        self.assertIn("Current project trackers and verified live state outrank", memory_text)
        self.assertIn("Codex Authority First", memory_text)
        self.assertIn("If no write surface is declared, do not write", memory_text)
        self.assertIn("Remember handoff store", memory_text)
        self.assertNotIn("Codex has no per-project auto-memory directory", memory_text)
        self.assertNotIn("scripts/memory_audit.py", memory_text)

    def test_usage_stats_closeout_uses_native_codex_counters(self):
        usage_text = USAGE_STATS_SKILL.read_text(encoding="utf-8")
        self.assertIn("## Command: `closeout`", usage_text)
        self.assertIn("turn's `task_started` event", usage_text)
        self.assertIn("`event_msg` whose `payload.type` is `token_count`", usage_text)
        self.assertIn("Input already includes cached input", usage_text)
        self.assertIn("current final response is not included", usage_text)
        for field in ("Outcome", "Elapsed", "Tokens", "Execution", "Verification", "Remaining"):
            self.assertIn(field, usage_text)


    def test_current_docs_do_not_reference_removed_contracts(self):
        self.assertIn("historical", EXAMPLES_README.read_text(encoding="utf-8").lower())
        self.assertNotIn("verify --profile {fast,full,auto}", PRODUCT_BACKLOG.read_text(encoding="utf-8"))
        self.assertIn("verify --profile {default,fast,full}", PRODUCT_BACKLOG.read_text(encoding="utf-8"))
        self.assertNotIn("docs/developer-handoff.md", FILE_MAP.read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
