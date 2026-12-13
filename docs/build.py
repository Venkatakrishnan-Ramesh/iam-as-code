#!/usr/bin/env python3
"""Build docs/index.html from docs/template.html.

Code shown on the page is pulled from the real source files so it cannot drift:

  @@file:path@@                      whole file
  @@snip:path|start|end@@            from the first line containing `start`
                                     through the first later line equal to `end`
                                     (exact match after rstrip; empty end = blank line)
  @@snip:path|start@@                just the one line containing `start`

The build fails if an anchor is missing. Usage: python3 docs/build.py [--check]
"""
from __future__ import annotations

import html
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
TOKEN = re.compile(r"@@(file|snip):(.+?)@@")


def render_block(path: str, lines: list[str]) -> str:
    body = html.escape("\n".join(lines).rstrip("\n"))
    return (
        f'<details class="code" open><summary>{html.escape(path)}</summary>'
        f"<pre><code>{body}</code></pre></details>"
    )


def expand(match: re.Match[str]) -> str:
    kind, arg = match.group(1), match.group(2)
    parts = arg.split("|")
    path = parts[0]
    src = ROOT / path
    if not src.is_file():
        raise SystemExit(f"build error: {path} does not exist")
    lines = src.read_text().splitlines()
    if kind == "file":
        return render_block(path, lines)

    start = parts[1]
    end = parts[2] if len(parts) > 2 else None
    for i, line in enumerate(lines):
        if start in line:
            break
    else:
        raise SystemExit(f"build error: anchor {start!r} not found in {path}")
    if end is None:
        return render_block(path, [lines[i]])
    for j in range(i + 1, len(lines)):
        if lines[j].rstrip() == end:
            return render_block(path, lines[i : j + 1] if end else lines[i:j])
    raise SystemExit(f"build error: end marker {end!r} not found after {start!r} in {path}")


def build() -> str:
    template = (DOCS / "template.html").read_text()
    return TOKEN.sub(expand, template)


def main() -> int:
    out = build()
    target = DOCS / "index.html"
    if "--check" in sys.argv:
        if not target.exists() or target.read_text() != out:
            print("docs/index.html is stale: run `make docs`", file=sys.stderr)
            return 1
        print("docs up to date")
        return 0
    target.write_text(out)
    print(f"wrote {target.relative_to(ROOT)} ({len(out):,} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
