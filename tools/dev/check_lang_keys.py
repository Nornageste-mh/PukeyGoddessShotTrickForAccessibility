# -*- coding: utf-8 -*-
"""检查：① 代码里用到的 L.t 键都在 zh 表；② zh/en/ja 三张表键集合完全一致。

用法：python tools/dev/check_lang_keys.py
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "mod" / "PukeyGoddessA11y" / "Scripts"
lines = (ROOT / "lang.lua").read_text(encoding="utf-8").splitlines()

starts, ends = {}, {}
for i, ln in enumerate(lines):
    m = re.match(r"langs\.([a-z-]+)\s*=\s*\{", ln)
    if m:
        starts[m.group(1)] = i
    m2 = re.match(r"(?:local|function|M\.|langs\[)", ln)
    if m2 and starts and not ln.startswith("langs."):
        for n, s in starts.items():
            if n not in ends and i > s:
                ends[n] = i

names = [n for n in ("zh", "en", "ja") if n in starts]
tables = {}
for n in names:
    lo, hi = starts[n] + 1, ends.get(n, len(lines))
    body = "\n".join(lines[lo:hi])
    tables[n] = set(re.findall(r"(?:^|,)\s*([a-z0-9_]+)\s*=", body, re.M))

base = tables["zh"]
bad = 0
for n in names[1:]:
    miss, extra = base - tables[n], tables[n] - base
    if miss or extra:
        bad += 1
        print(f"{n}: missing={sorted(miss)} extra={sorted(extra)}")

used = {}
for f in sorted(ROOT.glob("*.lua")):
    if f.name == "lang.lua":
        continue
    s = f.read_text(encoding="utf-8")
    for m in re.finditer(r"L\.t\(\s*'([a-z0-9_]+)'", s):
        used.setdefault(m.group(1), set()).add(f.name)

undef = {k: v for k, v in used.items() if k not in base}
for k, v in sorted(undef.items()):
    print("undefined key:", k, "in", ", ".join(sorted(v)))
bad += len(undef)

if bad:
    raise SystemExit(1)
print(f"lang ok: {len(base)} keys, {len(names)} tables aligned, all {len(used)} used keys defined")
