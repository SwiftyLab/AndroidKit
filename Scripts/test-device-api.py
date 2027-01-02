"""Exercise the graph-to-LLVM join without an Android SDK or a device."""
import io
import json
from pathlib import Path
import runpy
import tempfile
import unittest
from unittest.mock import patch


api = runpy.run_path(str(Path(__file__).with_name("device-api.py")))


class DeviceAPI(unittest.TestCase):
    def test_mangled_accessor_names(self):
        examples = {
            "ArrayufC": ("Arrayufc", ""),
            "ItemcfC": ("Itemcfc", ""),
            "Ratevr": ("Ratevp", "read"),
            "CountvW": ("Countvp", "didSet"),
            "IndexiwZ": ("IndexipZ", "willSet"),
            "Countvpfi": ("Countvp", "initialValue"),
            "DonevpZfiyXEfU_": ("DonevpZ", "callback"),
            "TitlevpZfiSSyXEfU_": ("TitlevpZ", "initializerClosure"),
        }
        kinds = {"DonevpZ": "callback", "TitlevpZ": "immediate"}
        for symbol, expected in examples.items():
            with self.subTest(symbol=symbol):
                self.assertEqual(api["counter"](symbol, kinds), expected)
        for other in ["DonevpZfiyXEfU_yXEfU_", "BodyvpZfiyXEfU_", "CountvpfiSiyXEfU_"]:
            self.assertEqual(api["counter"](other, kinds), (other, ""))

    def test_only_unconditional_traps_are_skipped(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "Fallback.swift"
            path.write_text('func unsupported() { fatalError("unavailable") }\n'
                            'func validate() { if invalid { preconditionFailure() } }\n'
                            'var flag: Bool { get { fatalError() } set {} }\n')
            self.assertTrue(api["traps_immediately"](path, 1))
            self.assertFalse(api["traps_immediately"](path, 2))
            self.assertFalse(api["traps_immediately"](path, 3))

    def test_graph_entries_do_not_share_line_coverage(self):
        def symbol(key, column, kind="swift.property"):
            return {"identifier": {"precise": "s:" + key}, "kind": {"identifier": kind},
                    "pathComponents": [key.split("::")[0]], "location": {
                        "uri": "file:///src/Sources/Sample/Sample.swift",
                        "position": {"line": 0, "character": column}}}

        data = {
            "symbols": [symbol("Avp", 4), symbol("Bvp", 8), symbol("Cvp", 12), symbol("Dvp", 16),
                        symbol("Eufc", 20, "swift.init"), symbol("Run::SYNTHESIZED::s:X", 30, "swift.method"),
                        symbol("Run::SYNTHESIZED::s:Y", 30, "swift.method")],
            "relationships": [{"source": "s:Cvp", "kind": "requirementOf"}]
        }
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            index = root / "index.json.gz"
            (root / "sample.symbols.json").write_text(json.dumps(data))
            (root / "properties.tsv").write_text("Sources/Sample/Sample.swift:1:4\tobserved\n"
                                                 "Sources/Sample/Sample.swift:1:8\tconstant\n"
                                                 "Sources/Sample/Sample.swift:1:16\tcomputed\n")
            api["index"](root, index)
            profile = "FNDA:2,$sAvpfi\nFNDA:0,$sAvW\nFNDA:1,$sEufC\nFNDA:3,$sRun\n"
            with patch("sys.stdin", io.StringIO(profile)):
                api["report"](index, root)
            self.assertIn("2/3", (root / "public-api.txt").read_text())
            self.assertIn("Avp.didSet", (root / "public-api-gaps.txt").read_text())
            self.assertIn("Cvp  [requirement]", (root / "public-api-unmapped.txt").read_text())
            self.assertEqual((root / "public-api-unresolved.txt").read_text(),
                             "Sources/Sample/Sample.swift:1  Dvp  [computed]\n")
            self.assertEqual((root / "public-api-audit.txt").read_text().count("function=3"), 2)


if __name__ == "__main__":
    unittest.main()
