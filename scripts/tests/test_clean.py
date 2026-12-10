"""Cleanup must preserve durable artifacts and refuse paths outside the build tree."""

from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from scripts import clean


class CleanTests(unittest.TestCase):
    def test_preview_and_apply_preserve_releases_and_inputs(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            disposable = root / "build/tests/result.log"
            durable = [root / "build/releases/release/archive", root / "local/artwork/master.png",
                       root / "build/appstore/marketing/approved.png"]
            for path in [disposable, *durable]:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("keep")
            with patch.object(clean, "ROOT", root):
                clean.main(["tests"])
                self.assertTrue(disposable.exists())
                clean.main(["tests", "--apply"])
            self.assertFalse(disposable.exists())
            self.assertTrue(all(path.exists() for path in durable))

    def test_refuses_symlinked_parent_or_target(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            outside = root / "outside"
            outside.mkdir()
            build = root / "build"
            build.mkdir()
            (build / "tests").symlink_to(outside, target_is_directory=True)
            with self.assertRaises(ValueError):
                clean.targets(root, "tests")
            (build / "appstore").symlink_to(outside, target_is_directory=True)
            with self.assertRaises(ValueError):
                clean.targets(root, "diagnostics")
