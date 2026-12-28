#!/usr/bin/env python3
"""Flags test changes that make the tests weaker or chase coverage instead of behavior.

Usage: Scripts/lint-tests.py [--base REF]

It compares the working tree, untracked files included, with REF (default: the merge base with origin/main, or
HEAD when there's no origin/main), and reports, with the line they're on:

- `--wrap=` linker flags in any Package.swift: interposing symbols breaks silently on a rename and tests nothing
  an app can see;
- new test files, or suites in them, named after coverage rather than behavior (Coverage, LLVM, Residual,
  ServicePath, Reachability, SecondPass);
- in test files that already existed:
  - an expectation that was removed and not replaced;
  - an expectation moved inside a new `#if` (the `#if` hides it on some platform);
  - an expectation loosened: `==` turned into `<=`, `>=` or `contains`, or a bound in `<`, `<=`, `>`, `>=` or
    `abs(...)` made wider;
- in added lines of any test file:
  - an expectation on `description`, `debugDescription` or `String(describing:)`, whose format isn't API;
- in new test files, a file whose expectations are mostly on `_`-prefixed internals.

A line `// lint-allow: <rule>: <reason>` added to a file waives that rule for that file, where the reason says why
the change is right. The rules are: wrap, name, removed, platform, loosened, description, internals.
Exits with 1 if it found anything.
"""

import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEST_ROOTS = ("Tests/", "Examples/EmulatorTests/Sources/")
COVERAGE_WORDS = re.compile(r"Coverage|LLVM|Residual|ServicePath|Reachability|SecondPass")
EXPECTATION = re.compile(r"#(expect|require)\s*\(|XCTAssert\w*\s*\(")
# A description string, not a property or method that iOS API happens to call description (an intent's
# IntentDescription, a widget's .description(_:)): calls, comparisons with nil and member access other than string
# operations don't count, and neither does String(describing:) interpolated into a failure message.
STRING_OPERATIONS = r"(?:contains|hasPrefix|hasSuffix|isEmpty|count|starts|range|lowercased|uppercased)\b"
DESCRIPTION = re.compile(
    r"\.(?:description|debugDescription)\b"
    r"(?!\s*\()(?!\s*[!=]=\s*nil)(?!\??\.(?!" + STRING_OPERATIONS + r")\w)"
    r"|(?<!\\\()String\(describing:")
INTERNAL = re.compile(r"(?<![\w\"])_[a-zA-Z]\w*|\._[a-zA-Z]")
ALLOW = re.compile(r"//[ \t]*lint-allow:[ \t]*(\w+)[ \t]*:[ \t]*\S")
BOUND = re.compile(r"(<=|>=|<|>)\s*(-?\d+(?:\.\d+)?)")


def git(*args):
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=True).stdout


def default_base():
    try:
        return git("merge-base", "HEAD", "origin/main").strip()
    except subprocess.CalledProcessError:
        return "HEAD"


def is_test(path):
    return path.endswith(".swift") and path.startswith(TEST_ROOTS)


def changed_files(base):
    """(path, status) for every changed or untracked file, status 'A' for added, 'M' for modified."""
    files = {}
    for line in git("diff", "--name-status", "--no-renames", base).splitlines():
        status, path = line.split("\t", 1)
        if status != "D":
            files[path] = "A" if status == "A" else "M"
    for path in git("ls-files", "--others", "--exclude-standard").splitlines():
        files[path] = "A"
    return files


def read(path):
    with open(os.path.join(ROOT, path), encoding="utf-8", errors="replace") as handle:
        return handle.read()


def old_text(base, path):
    try:
        return git("show", f"{base}:{path}")
    except subprocess.CalledProcessError:
        return ""


def hunks(base, path):
    """Pairs of (removed lines, added lines with their new line numbers) for each hunk of the file's diff."""
    diff = git("diff", "-U0", base, "--", path)
    result, removed, added, number = [], [], [], 0
    for line in diff.splitlines():
        header = re.match(r"@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@", line)
        if header:
            if removed or added:
                result.append((removed, added))
            removed, added, number = [], [], int(header.group(1))
        elif line.startswith("-") and not line.startswith("---"):
            removed.append(line[1:])
        elif line.startswith("+") and not line.startswith("+++"):
            added.append((number, line[1:]))
            number += 1
    if removed or added:
        result.append((removed, added))
    return result


def normalized(line):
    return re.sub(r"\s+", "", line)


def loosened(before, after):
    """Whether `after` is `before` with an equality relaxed or a bound widened."""
    if "==" in before and "==" not in after and re.search(r"<=|>=|\.contains\(", after):
        return True
    old_bounds, new_bounds = BOUND.findall(before), BOUND.findall(after)
    if len(old_bounds) != len(new_bounds) or not old_bounds:
        return False
    if BOUND.sub("", normalized(before)) != BOUND.sub("", normalized(after)):
        return False
    for (old_op, old_value), (new_op, new_value) in zip(old_bounds, new_bounds):
        old_value, new_value = float(old_value), float(new_value)
        if old_op[0] == "<" and new_value > old_value:
            return True
        if old_op[0] == ">" and new_value < old_value:
            return True
    return False


def platform_blocks(text):
    """Line ranges (start, end), 1-based, of each `#if` block in the text, with the `#if` line's text."""
    blocks, stack = [], []
    for number, line in enumerate(text.splitlines(), 1):
        stripped = line.strip()
        if stripped.startswith("#if"):
            stack.append((number, stripped))
        elif stripped.startswith("#endif") and stack:
            start, condition = stack.pop()
            blocks.append((start, number, condition))
    return blocks


def lint(base):
    problems = []
    files = changed_files(base)
    for path, status in sorted(files.items()):
        if not os.path.isfile(os.path.join(ROOT, path)):
            continue
        if os.path.basename(path) == "Package.swift":
            for number, line in enumerate(read(path).splitlines(), 1):
                if "--wrap=" in line or "\"--wrap\"" in line:
                    problems.append((path, number, "wrap", "linker --wrap interposes symbols: test through API instead"))
        if not is_test(path):
            continue
        text = read(path)
        lines = text.splitlines()
        allowed = set(ALLOW.findall(text))

        def report(number, rule, message):
            if rule not in allowed:
                problems.append((path, number, rule, message))

        if status == "A":
            name = os.path.basename(path)
            if COVERAGE_WORDS.search(name):
                report(1, "name", f"{name} is named after coverage: name it after the behavior it tests")
            for number, line in enumerate(lines, 1):
                suite = re.search(r"\b(?:struct|class|extension|enum)\s+(\w+)", line)
                if suite and COVERAGE_WORDS.search(suite.group(1)) and not line.lstrip().startswith("//"):
                    report(number, "name", f"suite {suite.group(1)} is named after coverage")
            expectations = [line for line in lines if EXPECTATION.search(line)]
            internal = [line for line in expectations if INTERNAL.search(line)]
            if len(expectations) >= 4 and len(internal) * 2 > len(expectations):
                report(1, "internals", f"{len(internal)} of {len(expectations)} expectations are on _ internals: "
                       "test what an app can observe")
            added = list(enumerate(lines, 1))
        else:
            added = []
            new_blocks = platform_blocks(text)
            old_lines = {normalized(line) for line in old_text(base, path).splitlines()}
            # Count across the whole file, so an expectation moved to a helper isn't reported as removed.
            all_removed, all_added, first_loss = [], [], None
            for removed, added_lines in hunks(base, path):
                added += added_lines
                # Dropping an assertion on a description string is what the description rule asks for.
                old_expectations = [line for line in removed if EXPECTATION.search(line) and not DESCRIPTION.search(line)]
                new_expectations = [(n, line) for n, line in added_lines if EXPECTATION.search(line)]
                all_removed += old_expectations
                all_added += new_expectations
                if first_loss is None and len(new_expectations) < len(old_expectations):
                    first_loss = (added_lines[0][0] if added_lines else 0, old_expectations[0])
                for before, (number, after) in zip(old_expectations, new_expectations):
                    if loosened(before, after):
                        report(number, "loosened", f"expectation loosened: {before.strip()} -> {after.strip()}")
            if len(all_added) < len(all_removed):
                at, first = first_loss or (0, all_removed[0])
                report(at, "removed", f"{len(all_removed) - len(all_added)} expectation(s) removed: "
                       + normalized(first)[:80])
            added_numbers = {number for number, _ in added}
            # A new `#if` around an expectation the file already had hides it on some platform.
            for start, end, condition in new_blocks:
                if start not in added_numbers:
                    continue
                inside = lines[start:end - 1]
                if any(EXPECTATION.search(line) and normalized(line) in old_lines for line in inside):
                    report(start, "platform", f"an existing expectation is now inside {condition}: "
                           "fix the platform or say why with lint-allow")
        for number, line in added:
            if EXPECTATION.search(line) and DESCRIPTION.search(line):
                report(number, "description", "expectation on a description string: check the properties instead")
    return problems


def main(arguments):
    base = default_base()
    if arguments[:1] == ["--base"] and len(arguments) == 2:
        base = arguments[1]
    elif arguments:
        print(__doc__.strip().splitlines()[2], file=sys.stderr)
        return 2
    problems = lint(base)
    for path, number, rule, message in problems:
        print(f"{path}:{number}: [{rule}] {message}")
    if problems:
        print(f"\n{len(problems)} problem(s). Fix them, or add `// lint-allow: <rule>: <reason>` to the file "
              "when the change is right (see AGENTS.md, \"Writing tests\").", file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
