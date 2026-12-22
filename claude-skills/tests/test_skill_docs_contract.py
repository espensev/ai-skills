"""Contract tests for package docs and exported file layout."""

from __future__ import annotations

import json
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
LAND_SKILL = SKILLS / "land" / "SKILL.md"
AGENTS = ROOT / "agent-definitions"
DEEP_AUDIT_SKILL = SKILLS / "deep-audit" / "SKILL.md"
DIAGNOSING_BUGS_SKILL = SKILLS / "diagnosing-bugs" / "SKILL.md"
DEEP_AUDIT_MODE_CONTRACT = SKILLS / "deep-audit" / "references" / "mode-contracts.md"
DEEP_AUDIT_STATE_CONTRACT = SKILLS / "deep-audit" / "references" / "state-and-report-contracts.md"
BROWSER_CONTROL_SKILL = SKILLS / "browser-control" / "SKILL.md"
BROWSER_CONTROL_CDP = SKILLS / "browser-control" / "cdp.mjs"
USAGE_STATS_SKILL = SKILLS / "usage-stats" / "SKILL.md"


class TestSkillDocsContract(unittest.TestCase):
    def test_all_portable_skills_have_eval_cases(self):
        manifest = json.loads(INSTALL_MANIFEST.read_text(encoding="utf-8"))
        cases = json.loads((ROOT / "eval/cases/light-skill-cases.json").read_text(encoding="utf-8"))
        portable = set(manifest["default_skills"] + manifest["optional_skills"])
        covered = {case["skill"] for case in cases}

        self.assertEqual(portable, covered)

    def test_expected_export_files_exist(self):
        expected = [
            ROOT / "CLAUDE.md",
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
            SKILLS / "deep-audit" / "SKILL.md",
            SKILLS / "deep-audit" / "examples" / "depth-test.md",
            SKILLS / "deep-audit" / "references" / "mode-contracts.md",
            SKILLS / "deep-audit" / "references" / "state-and-report-contracts.md",
            SKILLS / "qa" / "SKILL.md",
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
        self.assertIn("For refactor plans", text)
        self.assertIn("skills/deep-audit", text)
        self.assertIn("skills/diagnosing-bugs", text)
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
        self.assertNotIn(".claude/skills/README.md", text)

    def test_plan_006_no_longer_points_at_missing_readme(self):
        plan = json.loads(PLAN_006.read_text(encoding="utf-8"))
        serialized = json.dumps(plan, ensure_ascii=False)
        self.assertNotIn(".claude/skills/README.md", serialized)
        self.assertNotIn("AiSupervision.Launcher", serialized)

    def test_install_manifest_lists_default_skill_set(self):
        manifest = json.loads(INSTALL_MANIFEST.read_text(encoding="utf-8"))
        self.assertIn("handoff", manifest["default_skills"])
        self.assertIn("qa", manifest["default_skills"])
        self.assertIn("land", manifest["default_skills"])
        self.assertIn("deep-audit", manifest["optional_skills"])
        self.assertIn("diagnosing-bugs", manifest["optional_skills"])
        self.assertIn("review", manifest["optional_skills"])
        self.assertIn("skill-authoring", manifest["optional_skills"])
        self.assertIn("usage-stats", manifest["optional_skills"])
        self.assertNotIn("telemetry-live-ops", manifest["optional_skills"])
        self.assertIn("telemetry-live-ops", manifest["source_only_skills"])
        for removed in (
            "cc-workflow-builder",
            "chief-operator",
            "codebase-design",
            "delegate",
            "discover",
            "docs-clean",
            "manager",
            "planner",
            "resolving-merge-conflicts",
            "review-controller",
            "smart-test",
            "agent-report",
            "observer-test",
            "refactor-planner",
            "session-stats",
            "token-audit",
            "worktree-manager",
        ):
            self.assertNotIn(removed, manifest["default_skills"])
            self.assertNotIn(removed, manifest["optional_skills"])
            self.assertNotIn(removed, manifest["source_only_skills"])
            self.assertFalse((SKILLS / removed).exists(), f"Deleted skill still present: {removed}")
        self.assertIn("scripts/task_manager.py", manifest["runtime_files"])
        self.assertIn("scripts/analysis", manifest["runtime_directories"])
        self.assertIn("scripts/hooks", manifest["runtime_directories"])
        self.assertIn("scripts/task_runtime", manifest["runtime_directories"])

    def test_installable_skills_are_not_source_only(self):
        manifest = json.loads(INSTALL_MANIFEST.read_text(encoding="utf-8"))
        installable = set(manifest["default_skills"] + manifest["optional_skills"])
        self.assertFalse(
            installable.intersection(manifest["source_only_skills"]),
            "Installable skills must not also be excluded as source-only",
        )

    def test_development_skills_allow_automatic_invocation_without_tool_grants(self):
        automatic = (
            "diagnosing-bugs",
            "docs-sync",
            "skill-authoring",
            "usage-stats",
        )
        for skill in automatic:
            text = (SKILLS / skill / "SKILL.md").read_text(encoding="utf-8")
            frontmatter = text.split("---", 2)[1]
            self.assertNotIn("disable-model-invocation: true", frontmatter, skill)
            self.assertNotIn("allowed-tools:", frontmatter, skill)

    def test_model_invocable_skills_carry_no_tool_grants_or_unknown_keys(self):
        # allowed-tools pre-approves tools for the invoking turn, so a skill Claude
        # may select on its own must not carry one; Claude Code silently ignores
        # unknown keys such as agent-invocable, so provenance lives under metadata.
        for skill_md in sorted(SKILLS.glob("*/SKILL.md")):
            skill = skill_md.parent.name
            frontmatter = skill_md.read_text(encoding="utf-8").split("---", 2)[1]
            self.assertNotIn("agent-invocable", frontmatter, skill)
            self.assertNotRegex(frontmatter, r"(?m)^(extracted-from|portable-since):", skill)
            if "disable-model-invocation: true" in frontmatter:
                continue
            self.assertNotIn("allowed-tools:", frontmatter, skill)

    def test_skill_descriptions_fit_listing_and_spec_limits(self):
        # The open Agent Skills spec and claude.ai upload cap description at 1024
        # characters with no angle brackets; an unquoted YAML scalar must not
        # contain ": " or " #" or the frontmatter fails to parse.
        for skill_md in sorted(SKILLS.glob("*/SKILL.md")):
            skill = skill_md.parent.name
            frontmatter = skill_md.read_text(encoding="utf-8").split("---", 2)[1]
            line = next(field for field in frontmatter.splitlines() if field.startswith("description:"))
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

    def test_validated_work_is_committed_and_normally_pushed_without_a_second_gate(self):
        land = LAND_SKILL.read_text(encoding="utf-8")
        builder = (AGENTS / "builder.md").read_text(encoding="utf-8")

        self.assertIn("does not require another confirmation", land)
        self.assertNotIn("Always confirms with the user first", land)
        self.assertNotIn("This is the ONE command that requires user confirmation", land)
        self.assertIn("create a focused commit", builder)
        self.assertIn("the orchestrator owns the reviewed normal push", builder)
        self.assertIn("End-to-end delivery includes delegated work", builder)
        self.assertIn("Do not push from the worker lane", builder)
        self.assertIn("The lead reviews the patch", builder)
        self.assertIn("required merge", builder)
        self.assertIn("explicit holds", builder)
        self.assertIn("no-commit hold", builder)
        self.assertIn("lead-owned integration", builder)
        self.assertIn("shell/powershell", builder)

    def test_review_specialist_lists_required_inputs_before_dispatch(self):
        header = (AGENTS / "review-specialist.md").read_text(encoding="utf-8").split("---", 2)[1]
        description = next(line for line in header.splitlines() if line.startswith("description:"))
        for term in (
            "supported role", "objective", "evidence IDs", "locations",
            "Verification", "Adversarial", "named claims", "adversarial-critic",
        ):
            self.assertIn(term, description)

    def test_claude_worker_verdicts_match_assignment_guide(self):
        guide = (AGENTS / "README.md").read_text(encoding="utf-8")
        self.assertIn("agent-definitions/README.md", README.read_text(encoding="utf-8"))
        self.assertIn("scripts/compare_claude_agents.py", guide)
        self.assertIn("CLAUDE_CONFIG_DIR", guide)
        for role, verdicts in {
            "adversarial-critic": "ACCEPT | REJECT | BLOCKED",
            "builder": "DONE | PARTIAL | BLOCKED",
            "qa-engineer": "PASS | FAIL | BLOCKED",
            "research-scout": "DONE | PARTIAL | BLOCKED",
            "review-specialist": "DONE | STOP",
            "system-fixer": "DONE | PARTIAL | BLOCKED",
        }.items():
            with self.subTest(role=role):
                definition = (AGENTS / f"{role}.md").read_text(encoding="utf-8")
                _, header, body = definition.split("---", 2)
                self.assertIn(f"name: {role}", header.splitlines())
                self.assertIn(f"status: {verdicts}".lower(), body.lower())
                row = next(line for line in guide.splitlines() if f"`{role}.md`" in line)
                self.assertIn(verdicts.replace(" | ", "/"), row)
                if role in {"adversarial-critic", "research-scout", "review-specialist"}:
                    tools = next(line for line in header.splitlines() if line.startswith("tools:"))
                    self.assertNotRegex(tools, r"\b(?:Edit|Write|Agent|Skill)\b")

    def test_standing_workers_default_to_sonnet_unless_the_lead_overrides(self):
        for definition in sorted(AGENTS.glob("*.md")):
            if definition.name == "README.md":
                continue
            with self.subTest(role=definition.stem):
                header = definition.read_text(encoding="utf-8").split("---", 2)[1]
                models = [line.split(":", 1)[1].strip() for line in header.splitlines() if line.startswith("model:")]
                self.assertEqual(models, ["sonnet"])
        guide = " ".join((AGENTS / "README.md").read_text(encoding="utf-8").split())
        self.assertIn("overrides the default", guide)

    def test_memory_checks_cover_full_and_skills_only_installs(self):
        skill = SKILLS / "memory-management"
        guide = (skill / "SKILL.md").read_text(encoding="utf-8")
        check = (skill / "references/compress.md").read_text(encoding="utf-8")
        manifest = json.loads(INSTALL_MANIFEST.read_text(encoding="utf-8"))
        self.assertIn("scripts/memory_audit.py", manifest["runtime_files"])
        self.assertTrue((ROOT / "scripts/memory_audit.py").is_file())
        self.assertTrue((skill / "scripts/verify_memory.py").is_file())
        self.assertIn("skills-only", guide)
        self.assertIn("claude-skills/scripts/memory_audit.py", guide)
        self.assertIn("CLAUDE_CONFIG_DIR", guide)
        self.assertIn("scripts/verify_memory.py", check)
        for text in (guide, check):
            self.assertIn("--dir", text)
            self.assertIn("CLAUDE_MEMORY_DIR", text)
            self.assertNotIn('|| audit="$HOME/.claude', text)
            self.assertNotIn('|| skills_root="$HOME/.claude', text)

    def test_project_workers_are_explicit_and_keep_role_specific_tools(self):
        skill = SKILLS / "project-workers"
        manifest = json.loads(INSTALL_MANIFEST.read_text(encoding="utf-8"))
        self.assertIn(skill.name, manifest["source_only_skills"])
        _, header, guide = (skill / "SKILL.md").read_text(encoding="utf-8").split("---", 2)
        self.assertIn(f"name: {skill.name}", header.splitlines())
        self.assertIn("disable-model-invocation: true", header.splitlines())
        self.assertIn("user-invocable: true", header.splitlines())
        self.assertNotIn("allowed-tools:", header)
        self.assertTrue((skill / "references/pilot.md").is_file())
        guide = " ".join(guide.split())
        for term in (
            "verdict and revision", "gaps", "evidence", "next decision", "every blocker inline",
            "requested list inline", "cited answer inline", "inputs change", "contradicts a claim",
        ):
            self.assertIn(term, guide)
        for text in (guide, (skill / "README.md").read_text(encoding="utf-8")):
            self.assertNotRegex(text, r"(?i)\b(?:four|4)[\s-]+(?:short[\s-]+)?lines?\b")
            self.assertNotRegex(text, r"(?i)\b(?:refresh|reopen) (?:the |cited )?(?:results|evidence)\b")

        read = {"Read", "Glob", "Grep"}
        docs = read | {"Edit", "Write"}
        code = docs | {"Bash", "PowerShell"}
        expected = {
            "implementer": ("sonnet", code),
            "researcher": ("sonnet", docs),
            "inventory": ("haiku", read),
            "release-engineer": ("opus", code),
            "independent-reviewer": ("opus", read),
        }
        reports = {
            "implementer": ("changed paths", "check that exercises", "skipped checks"),
            "independent-reviewer": ("reviewed head", "every blocker inline", "path:line", "trigger and impact"),
            "inventory": ("requested list inline", "count", "filters", "recount method", "Withhold the total"),
            "release-engineer": ("previews", "completed operations", "exit zero"),
            "researcher": ("answer inline", "cite paths and lines", "edited paths"),
        }
        templates = {p.stem: p for p in (skill / "workers").glob("*.md")}
        self.assertEqual(set(templates), set(expected))
        for role, (model, tools) in expected.items():
            with self.subTest(role=role):
                self.assertFalse((AGENTS / f"{role}.md").exists())
                self.assertIn(f"[{role}](workers/{role}.md) | {model} |", guide)
                _, front, body = templates[role].read_text(encoding="utf-8").split("---", 2)
                lines = front.strip().splitlines()
                fields = dict(line.split(": ", 1) for line in lines)
                self.assertEqual(len(lines), len(fields), "duplicate agent metadata")
                self.assertEqual(set(fields), {"name", "description", "model", "tools"})
                self.assertEqual(fields["name"], role)
                self.assertTrue(fields["description"].strip())
                self.assertEqual(fields["model"], model)
                self.assertCountEqual([t.strip() for t in fields["tools"].split(",")], tools)
                body = " ".join(body.split())
                self.assertNotRegex(body, r"(?i)\b(?:four|4)[\s-]+(?:short[\s-]+)?lines?\b")
                self.assertNotRegex(body, r"(?i)\b(?:refresh|reread|recheck) (?:the )?(?:results|evidence|inputs)\b")
                verdicts = ("ACCEPT", "REJECT") if role == "independent-reviewer" else ("DONE", "PARTIAL")
                for term in (*reports[role], *verdicts, "BLOCKED", "revision", "gaps", "evidence", "next decision"):
                    self.assertIn(term, body)

    def test_claude_workers_respect_scope_and_missing_evidence(self):
        def instructions(role):
            return " ".join((AGENTS / f"{role}.md").read_text(encoding="utf-8").split())

        qa = instructions("qa-engineer")
        self.assertIn("only within explicit write scope", qa)
        self.assertIn("Never change product code", qa)
        self.assertIn("FAIL if any criterion demonstrably fails", qa)
        self.assertIn("BLOCKED for missing proof", qa)
        critic = instructions("adversarial-critic")
        self.assertIn("Never substitute another diff", critic)
        self.assertIn("BLOCKED if missing evidence prevents a decision", critic)
        specialist = instructions("review-specialist")
        self.assertIn("STATUS: STOP", specialist)
        self.assertIn("CONFIRMED | REFUTED | UNVERIFIABLE", specialist)
        fixer = instructions("system-fixer")
        self.assertIn("CLAUDE_CONFIG_DIR", fixer)
        self.assertIn("Never patch installed projections", fixer)
        for role in ("qa-engineer", "system-fixer"):
            self.assertIn("no-commit hold", instructions(role))

    def test_collision_prone_skills_use_trigger_first_descriptions(self):
        for skill in (
            "deep-audit",
            "diagnosing-bugs",
            "qa",
            "review",
            "usage-stats",
            # 2026-10-26 audit: 7 of 25 automatic selections of this skill,
            # then named `verify`, were in projects unrelated to the DevHome
            # shell profile.
            "devhome-shell-verify",
        ):
            text = (SKILLS / skill / "SKILL.md").read_text(encoding="utf-8")
            description = next(line for line in text.splitlines() if line.startswith("description:"))
            description = description.removeprefix("description:").strip().strip('"')
            self.assertTrue(description.startswith("Use "), skill)
            self.assertIn("Do not use", description, skill)

    def test_deep_audit_routes_single_regressions_without_a_required_dependency(self):
        routing = DEEP_AUDIT_SKILL.read_text(encoding="utf-8").split("## Modes", 1)[0]
        policy = " ".join(routing.split())
        self.assertIn("`diagnosing-bugs` if available", policy)
        self.assertIn("Otherwise, reproduce the symptom directly", policy)

    def test_diagnosing_bugs_preserves_reproduction_evidence(self):
        policy = " ".join(DIAGNOSING_BUGS_SKILL.read_text(encoding="utf-8").split())
        for term in (
            "exact command, inputs", "control relevant variables", "reproduction rate",
            "observed failure matches the user's symptom", "repeated runs",
            "measured flaky rate", "original unminimized loop", "Run the original Phase 1 loop",
        ):
            self.assertIn(term, policy)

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

        self.assertIn("--browser-url http://127.0.0.1:9000", skill_text)
        self.assertIn("use `9001` for the headless instance", skill_text)
        self.assertIn("Do not start it bare", skill_text)
        self.assertIn("MCP attachment preflight (required)", skill_text)
        self.assertIn("effective MCP command in the active Claude configuration", skill_text)
        self.assertIn("Do not call `list_pages`", skill_text)
        self.assertNotIn("one popup, acceptable", skill_text)
        for command in ("status", "tabs", "new", "goto", "eval", "text", "screenshot", "close"):
            self.assertIn(command, cdp_text)

    def test_browser_control_provider_lane_is_shared_headless_first_and_catalog_routed(self):
        skill_text = BROWSER_CONTROL_SKILL.read_text(encoding="utf-8")
        skill_policy = " ".join(skill_text.split())

        self.assertIn("providerbrowser <provider>", skill_policy)
        self.assertIn("one shared browser process and endpoint per provider", skill_policy)
        self.assertIn("catalog-assigned", skill_policy)
        self.assertIn("headless by default", skill_policy)
        self.assertIn("login, CAPTCHA, consent, or attended work", skill_policy)
        self.assertIn("exact selected profile and configured executable", skill_policy)
        self.assertIn("open a new tab", skill_policy)
        self.assertIn("never start another browser merely to change its mode", skill_policy)
        self.assertIn("fail closed", skill_policy)
        self.assertIn("must not be described as isolated", skill_policy)
        self.assertIn("explicitly names or selects", skill_policy)
        self.assertIn("Do not infer", skill_policy)
        self.assertIn("$port = $browser.Port", skill_text)
        self.assertIn("node <skill-dir>/cdp.mjs --port $port tabs", skill_text)
        self.assertNotIn("--port 9010", skill_text)
        self.assertNotIn("127.0.0.1:9010", skill_text)
        self.assertIn("ProfileOwnerVerified = True", skill_policy)
        self.assertIn("Do not kill or restart", skill_policy)
        self.assertIn("Do not submit, send, post, purchase, delete, change account settings, or disclose data", skill_policy)

    def test_current_docs_match_runtime_verify_surface(self):
        self.assertIn("validates build, tests, and readiness", README.read_text(encoding="utf-8"))
        json_examples_text = JSON_OUTPUT_EXAMPLES.read_text(encoding="utf-8")
        self.assertIn("does not independently prove each natural-language", json_examples_text)
        self.assertIn("--poll SECONDS", PROGRAM_FLOW.read_text(encoding="utf-8"))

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

    def test_usage_stats_closeout_contract_is_portable(self):
        usage_text = USAGE_STATS_SKILL.read_text(encoding="utf-8")
        self.assertIn("Claude native `input_tokens` excludes", usage_text)
        self.assertIn("`cache_read_input_tokens`", usage_text)
        self.assertIn("`cache_creation_input_tokens`", usage_text)
        self.assertIn("Add those three lanes to form total input", usage_text)
        self.assertIn("## Command: `closeout`", usage_text)
        self.assertIn("current user message timestamp", usage_text)
        self.assertIn("unambiguously bound the current turn", usage_text)
        for field in ("Outcome", "Elapsed", "Tokens", "Execution", "Verification", "Remaining"):
            self.assertIn(field, usage_text)
        self.assertNotIn("task_started", usage_text)
        self.assertNotIn("`event_msg` whose `payload.type` is `token_count`", usage_text)

    def test_current_docs_do_not_reference_removed_contracts(self):
        self.assertIn("historical", EXAMPLES_README.read_text(encoding="utf-8").lower())
        self.assertNotIn("verify --profile {fast,full,auto}", PRODUCT_BACKLOG.read_text(encoding="utf-8"))
        self.assertIn("verify --profile {default,fast,full}", PRODUCT_BACKLOG.read_text(encoding="utf-8"))
        self.assertNotIn("docs/developer-handoff.md", FILE_MAP.read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
