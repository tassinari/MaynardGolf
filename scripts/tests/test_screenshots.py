"""Unit tests for scripts/screenshots.py (#400): types, sizes, PNG checks, attachment names."""

import contextlib
import io
import os
import re
import struct
import subprocess
import sys
import tempfile
import unittest
import zlib
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import screenshots  # noqa: E402


def png(width, height, color_type=2):
    """A minimal PNG header: signature and IHDR (enough for png_info)."""
    ihdr = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    chunk = struct.pack(">I", len(ihdr)) + b"IHDR" + ihdr + struct.pack(">I", zlib.crc32(b"IHDR" + ihdr))
    return b"\x89PNG\r\n\x1a\n" + chunk


class TypeTests(unittest.TestCase):
    def test_types_parse_in_order(self):
        self.assertEqual(screenshots.parse_types("homeScreen, hole4,scoreEntry,roundDetail"),
                         ["homeScreen", "hole4", "scoreEntry", "roundDetail"])

    def test_unknown_types_are_refused(self):
        for bad in ["home", "hole0", "hole19", "hole<N>", "", "holeX"]:
            with self.assertRaises(ValueError, msg=bad):
                screenshots.parse_types(bad)

    def test_all_expands_to_every_type_in_order(self):
        self.assertEqual(screenshots.parse_types("all"),
                         ["homeScreen", "hole1", "hole4", "scoreEntry", "courseMap", "scorecard", "roundDetail", "playerCard",
                          "handicap", "newRound", "allRounds", "allPlayers", "settings"])

    def test_all_combines_with_other_types(self):
        self.assertEqual(screenshots.parse_types("all,hole7"), screenshots.ALL_TYPES + ["hole7"])

    def test_a_type_named_twice_is_shot_once(self):
        self.assertEqual(screenshots.parse_types("all,homeScreen"), screenshots.ALL_TYPES)
        self.assertEqual(screenshots.parse_types("all,hole1"), screenshots.ALL_TYPES)
        self.assertEqual(len(screenshots.ALL_TYPES), 13)
        self.assertEqual(screenshots.parse_types("scorecard,homeScreen,scorecard"), ["scorecard", "homeScreen"])

    def test_list_names_all(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.assertEqual(screenshots.main(["--list"]), 0)
        self.assertIn("all (every type above, hole1 and hole4 for hole<N>)", out.getvalue().splitlines())

    def test_the_default_types_are_known(self):
        self.assertEqual(screenshots.parse_types(",".join(screenshots.DEFAULT_TYPES)), screenshots.DEFAULT_TYPES)

    def test_types_match_the_swift_enumeration(self):
        source = screenshots.UI_TEST_SOURCE.read_text()
        body = source[source.index("var description: String {"):source.index("/// The `-uiTestRoute`")]
        swift = re.findall(r'case \.(\w+)(?:\(let \w+\))?: "(\w+)(?:\\\(\w+\))?"', body)
        names = [("hole<N>" if name == "hole" else name) for _, name in swift]
        self.assertEqual(names, screenshots.TYPES)

    def test_dash_types_is_accepted(self):
        # Parsing only: an unknown type stops before any simulator work.
        self.assertEqual(screenshots.main(["-types", "nope"]), screenshots.EXIT_USAGE)

    def test_list_and_help_exit_zero(self):
        with open(os.devnull, "w") as null:
            stdout, sys.stdout = sys.stdout, null
            try:
                self.assertEqual(screenshots.main(["--list"]), 0)
                self.assertEqual(screenshots.main(["--help"]), 0)
            finally:
                sys.stdout = stdout

    def test_appearances(self):
        self.assertEqual(screenshots.appearances("both"), ["light", "dark"])


class SizeTests(unittest.TestCase):
    def test_accepted_sizes_in_either_orientation(self):
        self.assertEqual(screenshots.display_for(1320, 2868), 'iPhone 6.9" (Dynamic Island, large)')
        self.assertEqual(screenshots.display_for(2868, 1320), 'iPhone 6.9" (Dynamic Island, large)')
        self.assertEqual(screenshots.display_for(1206, 2622), 'iPhone 6.3" (Dynamic Island, medium)')
        self.assertEqual(screenshots.display_for(1284, 2778), 'iPhone 6.5" (Face ID, large)')

    def test_other_sizes_are_refused(self):
        for size in [(1320, 2869), (440, 956), (2048, 2732), (0, 0)]:
            self.assertIsNone(screenshots.display_for(*size), size)

    def test_png_info_reads_size_and_alpha(self):
        self.assertEqual(screenshots.png_info(png(1320, 2868)), (1320, 2868, False))
        self.assertEqual(screenshots.png_info(png(1320, 2868, color_type=6)), (1320, 2868, True))
        with self.assertRaises(ValueError):
            screenshots.png_info(b"GIF89a" + b"\0" * 40)

    def test_check_sizes_reports_wrong_sizes_and_alpha(self):
        import tempfile
        from pathlib import Path
        with tempfile.TemporaryDirectory() as folder:
            good, small, alpha = Path(folder, "good.png"), Path(folder, "small.png"), Path(folder, "alpha.png")
            good.write_bytes(png(1320, 2868))
            small.write_bytes(png(440, 956))
            alpha.write_bytes(png(1320, 2868, color_type=6))
            with open(os.devnull, "w") as null:
                stdout, sys.stdout = sys.stdout, null
                try:
                    problems = screenshots.check_sizes([good, small, alpha])
                finally:
                    sys.stdout = stdout
        self.assertEqual(len(problems), 2)
        self.assertIn("isn't a size", problems[0])
        self.assertIn("alpha", problems[1])


class AttachmentTests(unittest.TestCase):
    def test_default_capture_destination_and_diagnostics_are_separate(self):
        with tempfile.TemporaryDirectory() as tmp:
            build = Path(tmp) / "build"
            diagnostics = build / "appstore/diagnostics"
            def capture(device, udid, types, looks, store, out):
                self.assertTrue(diagnostics.is_dir())
                self.assertEqual(out, build / "appstore/screenshots/iPhone-18-Pro-Max")
                out.mkdir(parents=True)
                shot = out / "01-homeScreen.png"
                shot.write_bytes(png(1320, 2868))
                return [shot]
            with patch.object(screenshots, "BUILD", build), \
                    patch.object(screenshots, "DIAGNOSTICS", diagnostics), \
                    patch.object(screenshots, "simulator_udid", return_value="test-device"), \
                    patch.object(screenshots, "shoot", side_effect=capture):
                self.assertEqual(screenshots.main(["--types", "homeScreen", "--seed"]), 0)

    def test_output_names(self):
        self.assertEqual(screenshots.output_name("01-homeScreen-light_0_1A2B.png"), "01-homeScreen.png")
        self.assertEqual(screenshots.output_name("02-hole4-dark_0_1A2B.png"), "02-hole4-dark.png")
        self.assertIsNone(screenshots.output_name("Screenshot 2026-12-09.png"))

    def test_manifest_entries_are_found_at_any_depth(self):
        manifest = [{"testIdentifier": "ScreenshotUITests/testScreenshots()", "attachments": [
            {"exportedFileName": "A.png", "suggestedHumanReadableName": "01-homeScreen-light_0_A.png"},
            {"exportedFileName": "B.png", "suggestedHumanReadableName": "02-hole4-light_0_B.png"}]}]
        self.assertEqual(list(screenshots.attachment_entries(manifest)),
                         [("A.png", "01-homeScreen-light_0_A.png"), ("B.png", "02-hole4-light_0_B.png")])

    def test_device_folders(self):
        self.assertEqual(screenshots.device_folder("iPhone 18 Pro Max"), "iPhone-18-Pro-Max")


class DefaultStoreTests(unittest.TestCase):
    def test_the_given_store_wins_then_seed_then_the_default_file(self):
        with tempfile.TemporaryDirectory() as folder:
            default = Path(folder) / "appstore.store"
            other = Path(folder) / "other.store"
            self.assertIsNone(screenshots.default_store(None, False, default))  # no file yet: the seed
            default.write_bytes(b"db")
            self.assertEqual(screenshots.default_store(None, False, default), default)
            self.assertIsNone(screenshots.default_store(None, True, default))
            self.assertEqual(screenshots.default_store(other, False, default), other.resolve())

    def test_a_missing_default_store_is_generated(self):
        with tempfile.TemporaryDirectory() as folder:
            default = Path(folder) / "appstore.store"
            self.assertTrue(screenshots.needs_default_store(None, False, default))
            self.assertFalse(screenshots.needs_default_store(None, True, default))  # --seed
            self.assertFalse(screenshots.needs_default_store(Path("x.store"), False, default))  # --store
            calls = []

            def writes(command, cwd):
                calls.append((command, cwd))
                default.write_bytes(b"db")
                return subprocess.CompletedProcess(command, 0)

            with contextlib.redirect_stdout(io.StringIO()) as out:
                self.assertTrue(screenshots.generate_default_store(default, run=writes))
            self.assertEqual(calls, [([str(screenshots.MAKE_STORE)], screenshots.ROOT)])
            self.assertIn("make-appstore-store.sh", out.getvalue())
            self.assertFalse(screenshots.needs_default_store(None, False, default))

    def test_a_failed_generation_is_reported(self):
        with tempfile.TemporaryDirectory() as folder:
            default = Path(folder) / "appstore.store"
            fails = lambda command, cwd: subprocess.CompletedProcess(command, 1)
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertFalse(screenshots.generate_default_store(default, run=fails))
            # Exit 0 without a file still counts as a failure.
            quiet = lambda command, cwd: subprocess.CompletedProcess(command, 0)
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertFalse(screenshots.generate_default_store(default, run=quiet))

    def test_store_and_seed_together_is_a_usage_error(self):
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(screenshots.main(["--store", "x.store", "--seed"]), screenshots.EXIT_USAGE)


if __name__ == "__main__":
    unittest.main()
