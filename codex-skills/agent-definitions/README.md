# Codex agent definitions

The `.toml` files here are generated. Author the workers in
[`claude-skills/agent-definitions/`](../../claude-skills/agent-definitions/README.md),
which also describes each worker's assignment and verdict. `source.json` lists
the workers Codex gets and the exact text that differs for Codex.
`review-specialist` is not generated: no Codex workflow dispatches it.

Each file carries `name`, `description` and `developer_instructions`. The
Claude `tools` and `model` fields are not carried over. A worker inherits the
parent's model, reasoning effort and sandbox unless the spawn names a `model`
or `reasoning_effort`, so the parent decides for each launch.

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
directory under `CODEX_HOME`, then compare:

```sh
python -B scripts/build_codex_agents.py --installed
```

It prints a status for each file. Exit 0 means all match and 1 means changed
or missing files. The check ignores CRLF differences and extra local files.
It does not verify which definitions a session loaded.
