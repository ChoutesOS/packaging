#!/usr/bin/env python3
"""The package tools are in /usr/lib/choutes/pkg, on nobody's PATH. A file that calls one by its old
place works before that move and fails after it: call it by its name, with that folder first in PATH."""
import pathlib, re, sys
root = pathlib.Path(__file__).resolve().parents[2] / "packages"
tools = re.compile(r"/usr/bin/(pacman|pacman-key|pacman-conf|makepkg|repo-add|paru|checkupdates|paccache|pactree)\b")
# These two know both places.
both = {"choutes-settings/choutes-settings.install", "choutes-system-settings/app/data/libexec/windows-support"}
wrong = []
for file in sorted(root.rglob("*")):
    if not file.is_file() or str(file.relative_to(root)) in both:
        continue
    try:
        lines = file.read_text().splitlines()
    except UnicodeDecodeError:
        continue
    wrong += [f"{file.relative_to(root)}:{n}: {line.strip()[:120]}" for n, line in enumerate(lines, 1)
              if tools.search(line) and not line.lstrip().startswith(("#", "//"))]
print("\n".join(wrong) or "no package tool is called by its old place")
sys.exit(bool(wrong))
