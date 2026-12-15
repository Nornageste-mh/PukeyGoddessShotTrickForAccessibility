"""Lua 语法自检：解析 mod 脚本目录下所有 .lua。

用法：python tools/dev/check_lua.py [目录]
返回码 0 = 全部通过，1 = 有失败。
"""
import sys
from pathlib import Path

from luaparser import ast


def main() -> int:
    here = Path(__file__).resolve().parent
    root = here.parent.parent / "mod" / "PukeyGoddessA11y" / "Scripts"
    if len(sys.argv) > 1:
        root = Path(sys.argv[1])
    files = sorted(root.glob("*.lua"))
    if not files:
        print(f"no lua files under {root}")
        return 1
    failed = 0
    for f in files:
        src = f.read_text(encoding="utf-8")
        try:
            ast.parse(src)
            print(f"ok   {f.name}")
        except Exception as exc:  # noqa: BLE001 - 语法错误类型随库变化
            failed += 1
            print(f"FAIL {f.name}: {exc}")
    print(f"\n{len(files) - failed}/{len(files)} ok")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
