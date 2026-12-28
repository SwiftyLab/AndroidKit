#!/usr/bin/env python3
"""Checks that the Markdown docs' references to the repo still hold.

Usage: Scripts/check-docs.py [FILE.md ...]   (default: README.md, CONTRIBUTING.md, AGENTS.md, CLAUDE.md and every .md under docs/ and Tools/)

It reports, with the line they're on:
- relative links whose file or folder doesn't exist, and `#anchors` that match no heading
  (in the same file or in the linked Markdown file), using GitHub's heading slugs;
- repo paths in backticks (`Sources/...`, `Tests/...`, `Scripts/...`, ...) that don't exist;
- file names in backticks (`Foo.swift`, `Bar.java`, ...) that no file in the repo (or the Makefile) has;
- `make <target>` with a target the Makefile doesn't define;
- `.product(name: "X", ...)` with a product Package.swift doesn't declare;
- `<details>` blocks that are unbalanced or nested, or whose Markdown GitHub wouldn't render (no blank line after
  `<summary>...</summary>` or before `</details>`).

Paths with placeholders (`<...>`, `*`, `...`, `$`) are skipped, and a path on a line that links a folder may
be relative to that folder. Agent skills (`Tools/*/skills/`) describe the app being ported, not this repo, so only
their links and `<details>` blocks are checked. It exits with 1 if it found anything.
"""

import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATH_ROOTS = ("Sources/", "Tests/", "Scripts/", "Android/", "Tools/", "Examples/", "Docker/", "Shaders/")
FILE_EXTENSIONS = (".swift", ".java", ".kts", ".sh", ".py", ".md", ".json", ".xml", ".c", ".h", ".modulemap")
SKIPPED_DIRS = {".build", ".git", "build", "cache", ".swiftpm", "node_modules"}


def repo_file_names():
    names = set()
    for directory, subdirectories, files in os.walk(ROOT):
        subdirectories[:] = [d for d in subdirectories if d not in SKIPPED_DIRS]
        names.update(files)
        names.update(subdirectories)
    # Files the build makes, such as build/symbols/values.json, count when the Makefile names them.
    with open(os.path.join(ROOT, "Makefile"), encoding="utf-8") as makefile:
        names.update(os.path.basename(word) for word in re.findall(r"[\w./-]+", makefile.read()))
    return names


def tracked_paths():
    """Every file git tracks and each folder above one, so a check sees what a fresh checkout has."""
    try:
        files = subprocess.run(["git", "ls-files", "-z"], cwd=ROOT, capture_output=True, check=True).stdout
    except (OSError, subprocess.CalledProcessError):
        return None
    paths = set()
    for name in files.decode("utf-8").split("\0"):
        parts = name.split("/")
        paths.update("/".join(parts[:i]) for i in range(1, len(parts) + 1))
    return paths


TRACKED = tracked_paths()


def in_checkout(path):
    """Whether a path is in the repository, or is a git-ignored one the build or setup makes (Docker/cache/)."""
    if TRACKED is None:
        return os.path.exists(path)
    relative = os.path.relpath(os.path.normpath(path), ROOT).replace(os.sep, "/")
    if relative == "." or relative in TRACKED:
        return True
    ignored = subprocess.run(["git", "check-ignore", "-q", "--no-index", relative + "/"], cwd=ROOT)
    return ignored.returncode == 0 or subprocess.run(["git", "check-ignore", "-q", "--no-index", relative], cwd=ROOT).returncode == 0


def slug(heading):
    text = re.sub(r"`|\*\*|__", "", heading.strip()).lower()
    text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"[^\w\- ]", "", text)
    return text.replace(" ", "-")


def anchors(path):
    found = set()
    counts = {}
    in_code = False
    with open(path, encoding="utf-8") as markdown:
        for line in markdown:
            if line.startswith("```"):
                in_code = not in_code
            if in_code:
                continue
            match = re.match(r"#{1,6}\s+(.*)", line)
            if match:
                base = slug(match.group(1))
                count = counts.get(base, 0)
                counts[base] = count + 1
                found.add(base if count == 0 else f"{base}-{count}")
            for explicit in re.findall(r"""<a\s+(?:name|id)=['"]([^'"]+)['"]""", line):
                found.add(explicit)
    return found


def make_targets():
    targets = set()
    with open(os.path.join(ROOT, "Makefile"), encoding="utf-8") as makefile:
        for line in makefile:
            match = re.match(r"^([A-Za-z0-9_.-]+(?:\s+[A-Za-z0-9_.-]+)*)\s*:(?!=)", line)
            if match:
                targets.update(match.group(1).split())
    return targets


def products():
    with open(os.path.join(ROOT, "Package.swift"), encoding="utf-8") as manifest:
        text = manifest.read()
    return set(re.findall(r"\.library\(\s*name:\s*\"([^\"]+)\"", text))


def has_placeholder(text):
    return any(marker in text for marker in ("<", "*", "...", "…", "$", "{"))


def check_details(markdown_path, lines):
    problems = []
    depth, in_code = 0, False
    for number, line in enumerate(lines, 1):
        where = f"{os.path.relpath(markdown_path, ROOT)}:{number}"
        if line.startswith("```"):
            in_code = not in_code
        if in_code:
            continue
        stripped = line.strip()
        if stripped.startswith("<details"):
            depth += 1
            if depth > 1:
                problems.append(f"{where}: <details> nested inside another")
        if stripped.endswith("</summary>") and number < len(lines) and lines[number].strip():
            problems.append(f"{where}: no blank line after </summary>")
        if stripped == "</details>":
            if depth == 0:
                problems.append(f"{where}: </details> without <details>")
            depth = max(depth - 1, 0)
            if number > 1 and lines[number - 2].strip():
                problems.append(f"{where}: no blank line before </details>")
    if depth:
        problems.append(f"{os.path.relpath(markdown_path, ROOT)}: {depth} <details> not closed")
    return problems


def default_files():
    files = ["README.md", "CONTRIBUTING.md", "AGENTS.md", "CLAUDE.md"]
    for top in ("docs", "Tools"):
        for directory, subdirectories, names in os.walk(os.path.join(ROOT, top)):
            subdirectories[:] = sorted(d for d in subdirectories if d not in SKIPPED_DIRS)
            files += [os.path.relpath(os.path.join(directory, n), ROOT) for n in sorted(names) if n.endswith(".md")]
    return files


def check(markdown_path, names, targets, product_names, anchor_cache):
    problems = []
    base_directory = os.path.dirname(markdown_path)

    def anchors_of(path):
        if path not in anchor_cache:
            anchor_cache[path] = anchors(path)
        return anchor_cache[path]

    in_code = False
    with open(markdown_path, encoding="utf-8") as markdown:
        lines = markdown.readlines()
    problems += check_details(markdown_path, lines)
    # A skill's paths, files, targets and products are the app's (see the docstring).
    about_app = f"{os.sep}skills{os.sep}" in os.path.relpath(markdown_path, ROOT)
    for number, line in enumerate(lines, 1):
        if line.startswith("```"):
            in_code = not in_code
        where = f"{os.path.relpath(markdown_path, ROOT)}:{number}"

        for product in re.findall(r"\.product\(name:\s*\"([^\"]+)\",\s*package:\s*\"AndroidKit\"", line):
            if product not in product_names and not about_app:
                problems.append(f"{where}: no product {product!r} in Package.swift")
        if in_code:
            continue

        for target in sorted(set(re.findall(r"`make\s+([A-Za-z0-9_-]+)", line) + re.findall(r"\bmake\s+([a-z][a-z0-9-]+)`", line))):
            if target not in targets and target.upper() != target and not about_app:
                problems.append(f"{where}: no Makefile target {target!r}")

        links = re.findall(r"\]\(([^)\s]+)\)", line)
        for link in links:
            if re.match(r"[a-z]+:", link):
                continue
            path, _, anchor = link.partition("#")
            target_path = os.path.normpath(os.path.join(base_directory, path)) if path else markdown_path
            if path and not in_checkout(target_path):
                problems.append(f"{where}: link to missing {path}")
                continue
            if anchor and target_path.endswith(".md") and anchor not in anchors_of(target_path):
                problems.append(f"{where}: no heading for #{anchor} in {os.path.relpath(target_path, ROOT)}")

        for code in [] if about_app else re.findall(r"`([^`]+)`", line):
            code = code.strip()
            if has_placeholder(code) or " " in code:
                continue
            if "=" in code or code.startswith("."):
                continue
            if code.startswith(PATH_ROOTS):
                # A path in a row about a linked folder may be relative to that folder.
                bases = [ROOT] + [os.path.join(base_directory, link.partition("#")[0]) for link in links]
                if not any(in_checkout(os.path.join(base, code.rstrip("/"))) for base in bases):
                    problems.append(f"{where}: missing path {code}")
            elif "/" not in code and code.endswith(FILE_EXTENSIONS) and code not in names:
                problems.append(f"{where}: no file named {code}")
    return problems


def main(arguments):
    files = arguments or default_files()
    names = repo_file_names()
    targets = make_targets()
    product_names = products()
    anchor_cache = {}
    problems = []
    for file in files:
        problems += check(os.path.join(ROOT, file), names, targets, product_names, anchor_cache)
    for problem in problems:
        print(problem)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
