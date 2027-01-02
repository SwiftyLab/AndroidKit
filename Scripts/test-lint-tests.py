#!/usr/bin/env python3
"""Tests for lint-tests.py, each in a throwaway git repository. Usage: Scripts/test-lint-tests.py"""

import os
import shutil
import subprocess
import sys
import tempfile
import unittest

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "lint-tests.py")

BASE_TEST = """import Testing

struct FrameTests {
    @Test func widthFollowsBounds() {
        let width = 10.0
        #expect(width == 10)
        #expect(abs(width - 10) < 0.001)
        #expect(width > 1)
    }
}
"""


class LintTests(unittest.TestCase):
    def setUp(self):
        self.repo = tempfile.mkdtemp(prefix="lint-tests-")
        os.makedirs(os.path.join(self.repo, "Scripts"))
        shutil.copy(SCRIPT, os.path.join(self.repo, "Scripts", "lint-tests.py"))
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST)
        self.write("Package.swift", "// swift-tools-version: 6.0\n")
        self.git("init", "-q")
        self.commit()

    def commit(self):
        self.git("add", ".")
        self.git("-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false",
                 "commit", "-q", "-m", "base")

    def tearDown(self):
        shutil.rmtree(self.repo)

    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.repo, check=True, capture_output=True)

    def write(self, path, text):
        full = os.path.join(self.repo, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w") as handle:
            handle.write(text)

    def lint(self):
        result = subprocess.run([sys.executable, "Scripts/lint-tests.py", "--base", "HEAD"], cwd=self.repo,
                                capture_output=True, text=True)
        return result.returncode, result.stdout

    def rules(self):
        code, output = self.lint()
        return code, sorted({line.split("[", 1)[1].split("]", 1)[0] for line in output.splitlines() if "[" in line})

    def test_clean_change_passes(self):
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST.replace("#expect(width > 1)",
                                                                           "#expect(width > 1)\n        #expect(width < 20)"))
        self.write("Tests/UIKitTests/BoundsTests.swift", BASE_TEST.replace("FrameTests", "BoundsTests"))
        self.assertEqual(self.lint(), (0, ""))

    def test_expectation_hidden_behind_a_new_platform_check(self):
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST.replace(
            "        #expect(width > 1)\n", "        #if !os(Android)\n        #expect(width > 1)\n        #endif\n"))
        self.assertEqual(self.rules(), (1, ["platform"]))

    def test_widened_tolerance_and_relaxed_equality(self):
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST.replace("< 0.001", "< 0.5"))
        self.assertEqual(self.rules(), (1, ["loosened"]))
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST.replace("#expect(width == 10)", "#expect(width <= 10)"))
        self.assertEqual(self.rules(), (1, ["loosened"]))
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST.replace("#expect(width > 1)", "#expect(width > 0)"))
        self.assertEqual(self.rules(), (1, ["loosened"]))

    def test_tightened_bound_passes(self):
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST.replace("< 0.001", "< 0.0001"))
        self.assertEqual(self.lint(), (0, ""))

    def test_removed_expectation(self):
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST.replace("        #expect(width > 1)\n", ""))
        self.assertEqual(self.rules(), (1, ["removed"]))

    def test_expectation_moved_to_a_helper_is_not_removed(self):
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST.replace(
            "        #expect(width > 1)\n", "        check(width)\n") + "\nfunc check(_ width: Int) {\n    #expect(width > 1)\n}\n")
        self.assertEqual(self.lint(), (0, ""))

    def test_description_assertion(self):
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST.replace(
            "#expect(width > 1)", "#expect(width > 1)\n        #expect(width.description == \"10.0\")"))
        self.assertEqual(self.rules(), (1, ["description"]))

    def test_dropping_a_description_assertion_is_not_removal(self):
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST.replace(
            "#expect(width > 1)", "#expect(width > 1)\n        #expect(width.description == \"10.0\")"))
        self.commit()
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST)
        self.assertEqual(self.lint(), (0, ""))

    def test_description_api_members_are_not_strings(self):
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST.replace(
            "#expect(width > 1)", "#expect(width > 1)\n        #expect(intent.description == nil)"
            "\n        #expect(item.description?.title == \"A\")\n        #expect(Parser.description(\"{}\") != nil)"))
        self.assertEqual(self.lint(), (0, ""))
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST.replace(
            "#expect(width > 1)", "#expect(width > 1)\n        #expect(item.description.contains(\"A\"))"))
        self.assertEqual(self.rules(), (1, ["description"]))

    def test_coverage_names_and_internals_in_new_files(self):
        self.write("Tests/UIKitTests/FrameResidualTests.swift", """import Testing
struct FrameLLVMJourneyTests {
    @Test func reaches() {
        #expect(view._layer != nil)
        #expect(view._engine.passes == 1)
        #expect(_LayoutEngine.fullPasses == 0)
        #expect(view.frame.width == 1)
    }
}
""")
        self.assertEqual(self.rules(), (1, ["internals", "name"]))

    def test_linker_wraps(self):
        self.write("Package.swift", '// swift-tools-version: 6.0\nlet flags = ["-Xlinker", "--wrap=malloc"]\n')
        self.assertEqual(self.rules(), (1, ["wrap"]))

    def test_allow_comment_waives_a_rule_for_its_file(self):
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST.replace("< 0.001", "< 0.5").replace(
            "import Testing", "import Testing\n// lint-allow: loosened: the emulator's clock is coarser than 1 ms"))
        self.assertEqual(self.lint(), (0, ""))
        # A reason is required.
        self.write("Tests/UIKitTests/FrameTests.swift", BASE_TEST.replace("< 0.001", "< 0.5").replace(
            "import Testing", "import Testing\n// lint-allow: loosened:"))
        self.assertEqual(self.rules(), (1, ["loosened"]))

    def test_files_outside_the_tests_are_ignored(self):
        self.write("Sources/UIKit/View.swift", "#if os(Android)\nlet x = 1\n#endif\n")
        self.assertEqual(self.lint(), (0, ""))


if __name__ == "__main__":
    unittest.main()
