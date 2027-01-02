"""Index Android Swift declarations and match executable accessors and functions by their mangled names."""

from collections import Counter, defaultdict
from functools import lru_cache
import gzip
import json
from pathlib import Path
import re
import shlex
import sys


def commands(root, destination):
    # Reuse the compiler's module maps for each target. SwiftPM has already resolved the C dependencies.
    manifest = json.loads((root / "description.json").read_text())
    print("set -euo pipefail")
    print("dest=" + shlex.quote(str(destination)))
    print('host=$(dirname "$(command -v swiftc)")/../lib/swift/host')
    print('swiftc -I "$host" -L "$host" -Xlinker -rpath -Xlinker "$host" '
          'Scripts/device-property-kinds.swift -o "$dest/property-kinds"')
    print("find Sources -name '*.swift' ! -path '*/Generated/*' "
          '| "$dest/property-kinds" > "$dest/properties.tsv"')
    for target in manifest["swiftCommands"].values():
        name = target["moduleName"]
        if not (Path("Sources") / name).is_dir() or name.endswith(("MacrosCore", "Macros")):
            continue
        args = target["otherArguments"]
        triple = args[args.index("-target") + 1]
        if "android" not in triple:
            continue
        sdk = Path(args[args.index("-sdk") + 1])
        resources = sdk.parent / "swift-resources/usr/lib" / ("swift-" + triple.split("-")[0])
        command = ["swift-symbolgraph-extract", "-module-name", name, "-target", triple, "-sdk", str(sdk),
                   "-resource-dir", str(resources), "-I", str(root / "Modules"), "-minimum-access-level", "public",
                   "-skip-synthesized-members", "-output-dir", str(destination)]
        for index, value in enumerate(args):
            if value == "-Xcc":
                command.extend([value, args[index + 1]])
        print(shlex.join(command))


def index(directory, output):
    properties = dict(row.split("\t") for row in (directory / "properties.tsv").read_text().splitlines())
    requirements = set()
    declarations = {}
    kinds = {"swift.func", "swift.method", "swift.type.method", "swift.init", "swift.func.op",
             "swift.property", "swift.type.property", "swift.var", "swift.subscript", "swift.type.subscript"}
    for graph in sorted(directory.glob("*.symbols.json")):
        data = json.loads(graph.read_text())
        requirements.update(edge["source"] for edge in data["relationships"]
                            if edge["kind"] in ("requirementOf", "optionalRequirementOf"))
        for symbol in data["symbols"]:
            location = symbol.get("location", {})
            path = location.get("uri", "").removeprefix("file:///src/")
            if not path.startswith("Sources/") or "/Generated/" in path or symbol["kind"]["identifier"] not in kinds:
                continue
            if any(entry.get("isUnconditionallyUnavailable") and entry.get("domain") in ("Android", "*", None)
                   for entry in symbol.get("availability", [])):
                continue
            key = symbol["identifier"]["precise"]
            if key.startswith("s:"):
                pos = location["position"]
                line = pos["line"] + 1
                kind = symbol["kind"]["identifier"]
                if kind in ("swift.property", "swift.type.property", "swift.var"):
                    kind = properties.get(f"{path}:{line}:{pos['character']}", "unknown")
                declarations[key[2:]] = [path, line, ".".join(symbol["pathComponents"]), kind]
    for key in declarations:
        if "s:" + key in requirements:
            declarations[key][-1] = "requirement"
    if not declarations:
        sys.exit("No Android Swift declarations found")
    with gzip.open(output, "wt") as stream:
        json.dump(declarations, stream, sort_keys=True)


@lru_cache(maxsize=128)
def source_lines(path):
    return Path(path).read_text().splitlines()


def traps_immediately(path, number):
    # Only skip an unconditional first statement in the declaration's own body.
    # Keep conditional failures, assertions and properties with separate accessors.
    lines = source_lines(path)
    body = "\n".join(lines[number - 1:number + 4])
    return bool(re.match(r"^[^{}\n]*\{\s*(?:fatalError\(|preconditionFailure\(|_unimplemented\(|switch\s+self\s*\{\s*\})", body))


ACCESSORS = {"g": "get", "s": "set", "M": "modify", "r": "read", "w": "willSet", "W": "didSet"}


def counter(symbol, kinds):
    # The graph uses the non-allocating spelling even for a generic allocating init.
    if symbol.endswith(("cfC", "ufC")):
        return symbol[:-1] + "c", ""
    if match := re.search(r"([vi])([gsMrwW])(Z?)$", symbol):
        return symbol[:match.start()] + match[1] + "p" + match[3], ACCESSORS[match[2]]
    if symbol.endswith(("vpfi", "vpZfi")):
        return symbol[:-2], "initialValue"
    # Only the outer closure of a literal callback or immediately invoked closure.
    # Nested closures and arguments passed to other functions have their own counters.
    if symbol.count("fU_") == 1 and (match := re.fullmatch(r"(.+vpZ?)fi.*fU_", symbol)):
        key = match[1]
        if kinds.get(key) in ("callback", "immediate"):
            return key, "callback" if kinds[key] == "callback" else "initializerClosure"
    return symbol, ""


def report(source, results):
    with gzip.open(source, "rt") as stream:
        declarations = json.load(stream)
    if not declarations or any(len(item) != 4 for item in declarations.values()):
        sys.exit("Regenerate the Android declaration index with make api-tests-index")
    # Some extension implementations have one graph entry per conformer even when
    # -skip-synthesized-members is set. Require a shared USR and source location.
    implementations = {}
    for key, declaration in declarations.items():
        base = key.partition("::SYNTHESIZED::")[0]
        original = implementations.setdefault(base, declaration)
        if original[:2] != declaration[:2]:
            sys.exit(f"Conflicting source locations for {base}")
        if key == base:
            implementations[base] = declaration
    kinds = {key: value[3] for key, value in implementations.items()}
    counters = defaultdict(Counter)
    for line in sys.stdin:
        if not line.startswith("FNDA:"):
            continue
        hits, symbol = line[5:].rstrip().split(",", 1)
        if symbol.startswith("$s"):
            key, accessor = counter(symbol[2:], kinds)
            if key in implementations:
                counters[key][accessor] += int(hits)
    if not counters:
        sys.exit("No Swift symbol identifiers matched LLVM counters")

    totals = defaultdict(Counter)
    missed = []
    skipped = []
    unmapped = []
    unresolved = []
    for key, (path, number, name, kind) in implementations.items():
        target = path.split("/")[1]
        location = (path, number, name)
        if key not in counters:
            totals[target]["unmapped"] += 1
            entry = (path, number, f"{name}  [{kind}]")
            unmapped.append(entry)
            if kind not in ("constant", "stored", "requirement"):
                unresolved.append(entry)
            continue
        if not any(counters[key].values()) and traps_immediately(path, number):
            totals[target]["skipped"] += 1
            skipped.append(location)
            continue
        totals[target]["mapped"] += 1
        if all(counters[key].values()):
            totals[target]["hit"] += 1
        for accessor, hits in counters[key].items():
            if not hits:
                missed.append((path, number, name + ("." + accessor if accessor else "")))

    # Keep each graph entry visible, including conformer aliases. Include the counter
    # names so an initial value can never be mistaken for a tested getter or setter.
    with (results / "public-api-audit.txt").open("w") as stream:
        print("location\tdeclaration\tkind\tcounter hits\tUSR", file=stream)
        for key, (path, number, name, kind) in sorted(declarations.items(), key=lambda item: item[1]):
            base = key.partition("::SYNTHESIZED::")[0]
            values = counters.get(base, {})
            detail = ", ".join(f"{part or 'function'}={n}" for part, n in sorted(values.items()))
            print(f"{path}:{number}", name, kind, detail or "-", "s:" + key, sep="\t", file=stream)
    for filename, entries in [("public-api-gaps.txt", missed), ("public-api-unmapped.txt", unmapped),
                              ("public-api-unresolved.txt", unresolved), ("public-api-skipped.txt", skipped)]:
        with (results / filename).open("w") as stream:
            for path, number, name in sorted(entries):
                print(f"{path}:{number}  {name}", file=stream)
    excluded = Counter(kinds[key] for key in implementations if key not in counters)
    with (results / "public-api.txt").open("w") as stream:
        print(f"{'Public Swift declarations':36} {'All mapped accessors reached':>30} {'Skipped':>10} {'Unmapped':>12}", file=stream)
        for module, counts in sorted(totals.items()) + [("TOTAL", sum(totals.values(), Counter()))]:
            hit, mapped = counts["hit"], counts["mapped"]
            ratio = f"{hit}/{mapped} ({hit/mapped:.2%})" if mapped else "-"
            print(f"{module:36} {ratio:>30} {counts['skipped']:>10} {counts['unmapped']:>12}", file=stream)

        print("\nWithout counters  " + ", ".join(f"{kind}={n}" for kind, n in sorted(excluded.items())), file=stream)
        print(f"Unresolved executable or unknown declarations  {len(unresolved)}", file=stream)
        print(f"Duplicate conformer aliases  {len(declarations) - len(implementations)}", file=stream)


if __name__ == "__main__":
    operation, source, output = sys.argv[1:]
    {"commands": commands, "index": index, "report": report}[operation](Path(source), Path(output))
