#!/usr/bin/env python3
"""The repo's code rules (CLAUDE.md, "Code standards") checked on what changed since HEAD.

Only changed lines and changed files are judged, so older code is not failed for rules written after it."""
import os
import re
import subprocess
import sys
from pathlib import Path

LINE_LIMIT = 300
FORBIDDEN_IN_ADDED_LINES = [
    (re.compile("[—–]"), "an em or en dash"),
    (re.compile(r"(?<![\w.])print\("), "print()"),
    (re.compile(r"\btry!"), "try!"),
    (re.compile(r"//\s*TODO(?!\s*\()"), "a TODO without a reason in parentheses"),
]


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True, check=True).stdout


def changed_swift_files():
    tracked = git("diff", "--name-only", "HEAD", "--", "*.swift").split()
    untracked = git("ls-files", "--others", "--exclude-standard", "--", "*.swift").split()
    # Vendor/ holds third-party pieces kept as their authors wrote them.
    paths = [p for p in tracked + untracked if Path(p).exists() and "/Vendor/" not in p]
    return [Path(p) for p in paths], set(untracked)


def added_lines(path, untracked):
    if str(path) in untracked:
        return list(enumerate(path.read_text().splitlines(), start=1))
    lines, number = [], 0
    for row in git("diff", "-U0", "HEAD", "--", str(path)).splitlines():
        hunk = re.match(r"@@ -\d+(?:,\d+)? \+(\d+)", row)
        if hunk:
            number = int(hunk.group(1))
        elif row.startswith("+") and not row.startswith("+++"):
            lines.append((number, row[1:]))
            number += 1
    return lines


def head_line_count(path):
    try:
        return len(git("show", f"HEAD:{path}").splitlines())
    except subprocess.CalledProcessError:
        return 0


def main():
    os.chdir(git("rev-parse", "--show-toplevel").strip())
    errors = []
    files, untracked = changed_swift_files()
    for path in files:
        for number, line in added_lines(path, untracked):
            for pattern, name in FORBIDDEN_IN_ADDED_LINES:
                if pattern.search(line):
                    errors.append(f"{path}:{number}: error: {name}")
        count = len(path.read_text().splitlines())
        before = head_line_count(path)
        # A file already over the limit may stay there, but may not grow; a file may not cross it.
        if count > LINE_LIMIT and count > max(before, LINE_LIMIT):
            errors.append(f"{path}: error: {count} lines (was {before}); split it by responsibility, the limit is about {LINE_LIMIT}")
    for error in errors:
        print(error)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
