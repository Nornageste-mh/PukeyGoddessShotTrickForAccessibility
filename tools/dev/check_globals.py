"""Heuristic check: module-table names used without a local declaration.

Catches the class of bug where a module is referenced as `Focus.foo()` but the
file never did `local Focus = require('focus')` (Lua silently reads a global
that is nil, and the call fails only at runtime).
"""
import pathlib
import re
import sys

SCRIPTS = pathlib.Path(__file__).resolve().parents[2] / "mod" / "PukeyGoddessA11y" / "Scripts"

# names that are genuinely provided by the host/loaders
ALLOW = {
    "UObject", "UClass", "UWorld", "UE4SS", "FName", "FString", "TArray",
    "RegisterKeyBind", "ExecuteWithDelay", "FindAllOf", "FindFirstOf",
    "StaticFindObject", "CreateInvalidObject", "LoopAsync", "ExecuteInGameThread",
    "IterateGameDirectories", "NewObject", "Mod", "print", "type", "tostring",
    "pcall", "require", "ipairs", "pairs", "string", "table", "math", "io", "os",
    "next", "select", "unpack", "error", "assert", "tonumber", "rawget", "setmetatable",
    "Key", "RegisterHook",
}

USE = re.compile(r"(?<![\w.:])([A-Z][A-Za-z0-9_]*)\s*[.:]\s*[A-Za-z_]")
DECL = re.compile(r"\blocal\s+([A-Za-z_][A-Za-z0-9_]*(?:\s*,\s*[A-Za-z_][A-Za-z0-9_]*)*)")
LOCAL_FN = re.compile(r"\blocal\s+function\s+([A-Za-z_][A-Za-z0-9_]*)")
PARAM = re.compile(r"\bfunction\s*[A-Za-z0-9_.:]*\s*\(([^)]*)\)")
ASSIGN_LOCAL = re.compile(r"\b([A-Za-z_][A-Za-z0-9_]*)\s*=")


def strip_code(line: str) -> str:
    """Drop comments and string literals so only executable code is inspected."""
    out = []
    i = 0
    quote = None
    while i < len(line):
        ch = line[i]
        if quote is not None:
            if ch == "\\":
                i += 2
                continue
            if ch == quote:
                quote = None
            i += 1
            continue
        if ch in "'\"":
            quote = ch
            i += 1
            continue
        if ch == "-" and line[i:i + 2] == "--":
            break
        out.append(ch)
        i += 1
    return "".join(out)


def scan(path: pathlib.Path):
    text = path.read_text(encoding="utf-8")
    lines = text.splitlines()
    declared = set()
    for group in DECL.findall(text):
        for name in group.split(","):
            name = name.strip()
            if name:
                declared.add(name)
    declared |= set(LOCAL_FN.findall(text))
    for params in PARAM.findall(text):
        for p in params.split(","):
            p = p.strip()
            if p:
                declared.add(p.split("=")[0].strip())
    hits = []
    for no, line in enumerate(lines, 1):
        code = strip_code(line)
        if "require(" in code and "=" in code:
            continue
        for name in USE.findall(code):
            if name in declared or name in ALLOW:
                continue
            hits.append((no, name, line.strip()))
    return hits


def main() -> int:
    bad = 0
    for path in sorted(SCRIPTS.glob("*.lua")):
        hits = scan(path)
        if not hits:
            continue
        bad += 1
        print(f"{path.name}:")
        for no, name, line in hits:
            print(f"  {no}: {name}  <- {line[:110]}")
    if bad:
        print(f"\nsuspect files: {bad}")
        return 1
    print("ok: no undeclared module-table usage")
    return 0


if __name__ == "__main__":
    sys.exit(main())
