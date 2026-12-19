# Codex agent definitions

The `.toml` files here are generated. Author the workers in
[`claude-skills/agent-definitions/`](../../claude-skills/agent-definitions/README.md),
which also describes each worker's assignment and verdict. `source.json` lists
the workers Codex gets and the exact text that differs for Codex.
`review-specialist` is not generated: no Codex workflow dispatches it.

The [project worker templates](../skills/project-workers/README.md) belong to a separate,
opt-in skill. Keep them out of this directory and the standing agent list.

Each file carries `name`, `description` and `developer_instructions`. The
Claude `tools` and `model` fields are not carried over. A worker inherits the
parent's model, reasoning effort and sandbox unless the spawn names a `model`
or `reasoning_effort`, so the parent decides for each launch. A `model` or
`model_reasoning_effort` in an agent file would override the spawn, so the
generator writes neither. A cost-careful default belongs in
`[agents] default_subagent_model` or `default_subagent_reasoning_effort` in
the Codex config, which an explicit spawn value overrides. On a DevHome
machine, DevHome's `provider-config` sets `default_subagent_reasoning_effort`
to `high` in every Codex home, so a worker whose spawn names no effort runs
at `high`.

## Generate and check

From the Ai-Skills repository root:

```sh
python -B scripts/build_codex_agents.py
python -B scripts/build_codex_agents.py --check
```

`--check` exits 1 when a committed file differs from the generated output or
an unplanned `.toml` is present, and 2 when a source or `source.json` cannot
be read. A replacement whose old text is missing from the source, or occurs
more than once, is an error.

## Install and compare

The skill installer skips agents. Copy the `.toml` files into the `agents`
directory of each Codex home in use, then compare each with `CODEX_HOME` set
to that home:

```sh
python -B scripts/build_codex_agents.py --installed
```

It prints a status for each file. Exit 0 means all match and 1 means changed
or missing files. The check ignores CRLF differences and extra local files.
It does not verify which definitions a session loaded.
