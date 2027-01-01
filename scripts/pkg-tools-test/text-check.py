#!/usr/bin/env python3
"""Every line of the choutes command, its helpers and the guards has a translation in every language,
with the same number of %s; and every line of SYSTEM_TEXT is a line that the helper really writes."""
import pathlib, re, sys
root = pathlib.Path(__file__).resolve().parents[2] / "packages"
src = root / "choutes-settings"
wrong = []
ids = set()
call = re.compile(r"""(?:\bt|title|problem|ask|gettext --|say "[^"]*"|row '[^']*')\s+(?:'([^']+)'|([yn])\b)""")
for name in ("choutes-command", "choutes-update", "choutes-pacman-guard", "choutes-remove-guard"):
    for line in (src / name).read_text().splitlines():
        if not line.lstrip().startswith("#"):
            ids |= {a or b for a, b in call.findall(line)}
text = (src / "choutes-text.sh").read_text()
system = re.findall(r"^  '(.+)'$", text[text.index("SYSTEM_TEXT=("):], re.M)
ids |= set(system)
helper = re.sub(r"\$\{[^}]*\}|\$\*|\$#", "%s", (root / "choutes-apps/choutes-system-update").read_text())
wrong += [f"the helper does not write: {s}" for s in system if f'"{s}"' not in helper]
unquote = lambda s: s.replace('\\"', '"').replace("\\\\", "\\")
for po in sorted(src.glob("choutes-text.*.po")):
    got = {unquote(a): unquote(b) for a, b in re.findall(r'^msgid "(.+)"\nmsgstr "(.*)"$', po.read_text(), re.M)}
    wrong += [f"{po.name}: no translation: {i}" for i in sorted(ids) if not got.get(i)]
    wrong += [f"{po.name}: not used any more: {i}" for i in sorted(set(got) - ids)]
    wrong += [f"{po.name}: %s differs: {i}" for i, s in got.items() if i.count("%s") != s.count("%s")]
print("\n".join(wrong) or f"{len(ids)} lines, {len(list(src.glob('choutes-text.*.po')))} languages: all right")
sys.exit(bool(wrong))
