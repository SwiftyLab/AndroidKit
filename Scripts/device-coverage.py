"""Summarize LLVM's file statistics and check for missing SwiftPM test targets."""

from collections import Counter, defaultdict
import json
from pathlib import Path
import shutil
import subprocess
import sys


def write_functions(path, entries, summary):
    """Keep each LLVM symbol, even when several closures share a source location or display name."""
    entries.sort()
    symbols = [symbol for _, _, symbol, _ in entries]
    names = symbols
    swift = shutil.which("swift")
    if swift and symbols:
        result = subprocess.run([swift, "demangle", "--compact"], input="\n".join(symbols) + "\n",
                                text=True, stdout=subprocess.PIPE)
        decoded = result.stdout.splitlines()
        if result.returncode == 0 and len(decoded) == len(symbols):
            names = decoded
    counters = defaultdict(Counter)
    with path.open("w") as report:
        for (source, number, symbol, hit), name in zip(entries, names):
            if not hit:
                print(f"{source}:{number}", name, symbol, sep="\t", file=report)
            if names is symbols:
                kind = "Unclassified"
            elif name.startswith("implicit closure #"):
                kind = "Implicit"
            elif name.startswith("closure #"):
                kind = "Explicit"
            else:
                kind = "Other"
            for target in (source.parts[1], "TOTAL"):
                counters[target][kind, hit] += 1
                counters[target]["All", hit] += 1

    if summary:
        kinds = ["Unclassified"] if names is symbols else ["Implicit", "Explicit", "Other"]
        with summary.open("w") as report:
            print("LLVM instantiations reached / total", file=report)
            print(f"{'Target':32}" + "".join(f"{kind:>17}" for kind in [*kinds, "All"]), file=report)
            for target in [*sorted(counters.keys() - {"TOTAL"}), "TOTAL"]:
                values = []
                for kind in [*kinds, "All"]:
                    hits = counters[target][kind, True]
                    total = hits + counters[target][kind, False]
                    values.append(f"{hits}/{total}" if total else "-")
                print(f"{target:32}" + "".join(f"{value:>17}" for value in values), file=report)


def report_gaps(lines, functions, summary):
    """Group uncalled LLVM instantiations by first source line, including implicit accessors and closures."""
    entries = []
    for line in lines:
        if line.startswith("SF:"):
            source = Path(line[3:].strip()).relative_to("/src")
            starts = {}
            missed = Counter()
        elif line.startswith("FN:"):
            number, symbol = line[3:].strip().split(",", 1)
            starts[symbol] = int(number)
        elif line.startswith("FNDA:"):
            count, symbol = line[5:].strip().split(",", 1)
            hit = int(count) != 0
            if not hit:
                missed[starts[symbol]] += 1
            if summary or not hit:
                entries.append((source, starts[symbol], symbol, hit))
        elif line.startswith("end_of_record") and missed:
            code = source.read_text().splitlines()
            for number, count in sorted(missed.items()):
                snippet = code[number - 1].strip() if 0 < number <= len(code) else ""
                print(f"{source}:{number}  [{count}]  {snippet[:180]}")
    if functions:
        write_functions(functions, entries, summary)


if sys.argv[1:2] == ["gaps"]:
    report_gaps(sys.stdin, Path(sys.argv[2]) if len(sys.argv) > 2 else None,
                Path(sys.argv[3]) if len(sys.argv) > 3 else None)
    sys.exit()

combined = sys.argv[1:] == ["combined"]
coverage = json.load(sys.stdin)["data"][0]
targets = defaultdict(Counter)
tested = set()
for entry in coverage["files"]:
    path = Path(entry["filename"])
    if not path.is_relative_to("/src"):
        continue
    parts = path.relative_to("/src").parts
    if len(parts) < 3:
        continue
    directory, target = parts[:2]
    summary = entry["summary"]
    if directory == "Tests" and summary["functions"]["covered"]:
        tested.add(target)
    if directory != "Sources":
        continue
    for metric in ("functions", "lines"):
        for key in ("covered", "count"):
            targets[target][metric, key] += summary[metric][key]


def display(counts, metric):
    hit = counts[metric, "covered"]
    total = counts[metric, "count"]
    return f"{hit}/{total} ({hit / total:.1%})" if total else "-"


title = "Combined device coverage" if combined else "Package test coverage"
print(f"{title:36} {'Functions':>24} {'Lines':>24}")
for directory in sorted(Path("Sources").iterdir()):
    if directory.is_dir() and not directory.name.endswith(("MacrosCore", "Macros")):
        counts = targets[directory.name]
        print(f"{directory.name:36} {display(counts, 'functions'):>24} {display(counts, 'lines'):>24}")

expected = {p.name for p in Path("Tests").glob("*Tests") if p.is_dir() and not p.name.endswith("MacrosTests")}
if missing := expected - tested:
    sys.exit(f"No tests executed in {', '.join(sorted(missing))}")
print(f"Executed tests from all {len(expected)} device test targets.")

# These require a live activity. The APK runner checks the NDK's Vulkan presenter and exercises
# the Java bridges via WebKit, GLKit and other services. Header-only modules have no counters.
activity_only = {"AndroidJNIServices", "NDKPlatform", "VulkanRenderer"}
unreached = {
    name for name, counts in targets.items()
    if counts["functions", "count"] and not counts["functions", "covered"]
}
if combined:
    missing = unreached | (activity_only - targets.keys())
else:
    missing = unreached - activity_only
if missing:
    sys.exit(f"No instrumented functions executed in {', '.join(sorted(missing))}")
