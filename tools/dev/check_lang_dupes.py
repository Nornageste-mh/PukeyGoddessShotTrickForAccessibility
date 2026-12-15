# 检查 lang.lua：每张语言表里的重复键，以及四种语言之间的键差异。
# 用法: python tools/dev/check_lang_dupes.py
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LANG = ROOT / "mod" / "PukeyGoddessA11y" / "Scripts" / "lang.lua"


def blocks(src: str) -> dict[str, str]:
    """返回 {语言代码: 表体文本}，按大括号配对切分。"""
    out: dict[str, str] = {}
    for m in re.finditer(r"^langs\.([a-z\-]+) = \{$", src, re.M):
        name = m.group(1)
        i = m.end()
        depth = 1
        start = i
        while i < len(src) and depth > 0:
            c = src[i]
            if c == "{":
                depth += 1
            elif c == "}":
                depth -= 1
            i += 1
        out[name] = src[start : i - 1]
    return out


def keys_of(body: str) -> list[str]:
    clean = re.sub(r"--[^\n]*", "", body)
    return re.findall(r"(?:^|,|\{)\s*([A-Za-z_][A-Za-z0-9_]*)\s*=", clean)


def main() -> int:
    src = LANG.read_text(encoding="utf-8")
    tables = blocks(src)
    if not tables:
        print("no language tables found")
        return 1

    ok = True
    all_keys: dict[str, list[str]] = {}
    for name, body in tables.items():
        ks = keys_of(body)
        all_keys[name] = ks
        seen: set[str] = set()
        dupes: list[str] = []
        for k in ks:
            if k in seen:
                dupes.append(k)
            seen.add(k)
        if dupes:
            ok = False
            print(f"{name}: duplicate keys -> {', '.join(sorted(set(dupes)))}")
        print(f"{name}: {len(ks)} keys")

    base = "zh"
    base_set = set(all_keys.get(base, []))
    for name, ks in all_keys.items():
        if name == base:
            continue
        missing = sorted(base_set - set(ks))
        extra = sorted(set(ks) - base_set)
        if missing:
            ok = False
            print(f"{name}: missing {len(missing)} -> {', '.join(missing[:20])}")
        if extra:
            ok = False
            print(f"{name}: extra {len(extra)} -> {', '.join(extra[:20])}")

    if ok:
        print("ok: no duplicates, all tables aligned")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
