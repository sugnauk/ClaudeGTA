#!/usr/bin/env python3
"""Auto-fix GDScript 'Cannot infer the type of "x"' parse errors by replacing
`var x :=` with `var x =` on the reported line. Re-runs the checker until clean."""
import re, subprocess, sys
for it in range(12):
    subprocess.run(["bash", "tools/check.sh", "400"], capture_output=True)
    txt = open("/tmp/godot_check.txt").read()
    errs = re.findall(r'Cannot infer the type of "(\w+)".*?\n\s+at: GDScript::reload \(res://(.+?):(\d+)\)', txt)
    if not errs:
        break
    changed = 0
    for name, path, line in errs:
        lines = open(path).read().split("\n")
        i = int(line) - 1
        new = re.sub(r'\bvar\s+%s\s*:=' % name, 'var %s =' % name, lines[i])
        if new != lines[i]:
            lines[i] = new; changed += 1
            open(path, "w").write("\n".join(lines))
    print("iteration", it, "fixed", changed)
    if changed == 0:
        break
print(subprocess.run(["bash", "-c", "grep -E 'SCRIPT ERROR|FAILED|checked' -A1 /tmp/godot_check.txt | grep -v '^--$' | grep -v 'GDScript backtrace' | head -40"], capture_output=True, text=True).stdout)
