"""Checks the app's entitlements file (NR-CTA-04).

Unit and UI tests mock weather, and WeatherKit's failures only leave rounds without weather, so nothing else notices
when the entitlement is missing: it was removed as "unused" on 2026-11-15 and every TestFlight build until #442 had no
weather.
"""

import plistlib
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ENTITLEMENTS = "MaynardGolf/MaynardGolf.entitlements"


class EntitlementsTests(unittest.TestCase):
    def test_weatherkit_is_on(self):
        entitlements = plistlib.loads((ROOT / ENTITLEMENTS).read_bytes())
        self.assertIs(entitlements.get("com.apple.developer.weatherkit"), True,
                      f"{ENTITLEMENTS} needs com.apple.developer.weatherkit = true, or no round gets weather (NR-CTA-04)")

    def test_debug_and_release_sign_with_that_file(self):
        project = (ROOT / "MaynardGolf.xcodeproj" / "project.pbxproj").read_text()
        files = re.findall(r'CODE_SIGN_ENTITLEMENTS = "?([^";]+)"?;', project)
        self.assertEqual(files, [ENTITLEMENTS] * 2, "Debug and Release must both sign with the checked entitlements file")


if __name__ == "__main__":
    unittest.main()
