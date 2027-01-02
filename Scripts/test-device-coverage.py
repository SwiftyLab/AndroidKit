"""Regression tests for the raw LLVM reports."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


class DeviceCoverage(unittest.TestCase):
    def test_shared_lines_and_repeated_symbol_names(self):
        script = Path(__file__).with_name("device-coverage.py").resolve()
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            function_list = root / "misses.txt"
            profile = []
            for file in ("One", "Two"):
                source = Path(f"Sources/{file}/Example.swift")
                (root / source.parent).mkdir(parents=True)
                (root / source).write_text("let a = x ?? y\nlet b = 1\n")
                profile.extend([f"SF:/src/{source}", "FN:1,closure", "FN:2,called", "FN:1,accessor",
                                "FNDA:0,closure", "FNDA:1,called", "FNDA:0,accessor", "end_of_record"])
            totals = root / "summary.txt"
            result = subprocess.run([sys.executable, script, "gaps", function_list, totals], cwd=root,
                                    input="\n".join(profile), text=True, capture_output=True,
                                    check=True, env={"PATH": ""})
            rows = totals.read_text().splitlines()
            self.assertEqual(rows[1].split(), ["Target", "Unclassified", "All"])
            self.assertEqual(rows[-1].split(), ["TOTAL", "2/6", "2/6"])
            self.assertEqual(result.stdout.splitlines(), [
                f"Sources/{file}/Example.swift:1  [2]  let a = x ?? y" for file in ("One", "Two")
            ])
            self.assertEqual(function_list.read_text().splitlines(), [
                f"Sources/{file}/Example.swift:1\t{name}\t{name}"
                for file in ("One", "Two") for name in ("accessor", "closure")
            ])


    def test_closures_share_a_line_with_a_covered_parent(self):
        script = Path(__file__).with_name("device-coverage.py").resolve()
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = Path("Sources/Demo/Picker.swift")
            (root / source.parent).mkdir(parents=True)
            (root / source).write_text("items.map { $0 ?? 0 }\n")
            profile = [f"SF:/src/{source}", "FN:1,parent", "FN:1,inner", "FN:1,fallback",
                       "FNDA:5,parent", "FNDA:2,inner", "FNDA:0,fallback", "end_of_record"]
            swift = root / "swift"
            swift.write_text("#!/bin/sh\n/bin/cat >/dev/null\n"
                             "echo 'implicit closure #1 in map'\necho 'closure #1 in map'\necho 'map'\n")
            swift.chmod(0o755)
            subprocess.run([sys.executable, script, "gaps", "missed", "summary"], cwd=root,
                           input="\n".join(profile), text=True, capture_output=True, check=True,
                           env={"PATH": str(root)})
            rows = (root / "summary").read_text().splitlines()
            self.assertEqual(rows[1].split(), ["Target", "Implicit", "Explicit", "Other", "All"])
            self.assertEqual(rows[2].split(), ["Demo", "0/1", "1/1", "1/1", "2/3"])
            self.assertEqual((root / "missed").read_text(), f"{source}:1\timplicit closure #1 in map\tfallback\n")

if __name__ == "__main__":
    unittest.main()
