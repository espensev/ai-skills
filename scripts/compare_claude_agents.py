"""Compare authored Claude agents with CLAUDE_CONFIG_DIR/agents without writing files."""

import argparse
import os
import sys
from pathlib import Path

SOURCE = Path(__file__).resolve().parents[1] / "claude-skills" / "agent-definitions"


def normalized(path: Path) -> bytes:
    return path.read_bytes().replace(b"\r\n", b"\n")


def main() -> int:
    config = Path(os.environ.get("CLAUDE_CONFIG_DIR", ""))
    if not config.is_absolute() or not config.is_dir():
        print("Set CLAUDE_CONFIG_DIR to an existing absolute directory.", file=sys.stderr)
        return 2

    agents = config / "agents"
    if agents.exists() and not agents.is_dir():
        print("CLAUDE_CONFIG_DIR/agents is not a directory.", file=sys.stderr)
        return 2
    sources = sorted(
        p for p in SOURCE.glob("*.md") if p.name.lower() != "readme.md" and p.is_file()
    )
    if not sources:
        print("No authored Claude agent definitions found.", file=sys.stderr)
        return 2

    drift = False
    for source in sources:
        installed = agents / source.name
        try:
            if not installed.is_file():
                status = "missing"
            elif normalized(source) == normalized(installed):
                status = "match"
            else:
                status = "changed"
        except OSError:
            print(f"Cannot compare {source.name}", file=sys.stderr)
            return 2
        print(f"{status}\t{source.name}")
        drift |= status != "match"
    return int(drift)


if __name__ == "__main__":
    argparse.ArgumentParser(description=__doc__).parse_args()
    sys.exit(main())
