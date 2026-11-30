#!/usr/bin/env python3
"""Check local Markdown links and backtick paths. No network."""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
FILES = [ROOT / "README.md", ROOT / "SKILL.md"]
FILES += sorted((ROOT / "references").glob("*.md"))
FILES += sorted((ROOT / "examples").rglob("*.md"))
FILES += sorted((ROOT / "evals").glob("*.md"))

missing = []

for path in FILES:
    text = path.read_text()

    # [text](target) is relative to the file's directory.
    for match in re.finditer(r"\[[^\]]*\]\(([^)]+)\)", text):
        link = match.group(1).strip()
        if link.startswith(("http://", "https://", "#", "mailto:")):
            continue
        target = (path.parent / link.split("#", 1)[0]).resolve()
        if not target.exists():
            missing.append((path, link))

    # `references/x.md`, `examples/...`, `evals/` are relative to the repo root.
    for match in re.finditer(r"`((?:references|examples|evals)/[^`\s]+)`", text):
        link = match.group(1).rstrip(".,;:")
        if not (ROOT / link).exists():
            missing.append((path, link))

if missing:
    print("missing local links:")
    for path, link in missing:
        print(f"  {path.relative_to(ROOT)}: {link}")
    sys.exit(1)

print(f"links ok ({len(FILES)} files)")
