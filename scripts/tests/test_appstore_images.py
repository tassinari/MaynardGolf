"""Unit tests for scripts/appstore_images.py (#400): config parsing, palette colors, text colors, names, checks."""

import json
import os
import struct
import sys
import tempfile
import unittest
import zlib
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import appstore_images as ai  # noqa: E402


def png(width, height, color_type=2):
    """A minimal PNG: signature and IHDR (enough for png_info)."""
    ihdr = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    chunk = struct.pack(">I", len(ihdr)) + b"IHDR" + ihdr + struct.pack(">I", zlib.crc32(b"IHDR" + ihdr))
    return b"\x89PNG\r\n\x1a\n" + chunk


class PaletteTests(unittest.TestCase):
    def test_the_palette_is_the_design_systems(self):
        colors = ai.palette()
        self.assertEqual(colors["blue500"], "#0071E3")
        self.assertEqual(colors["gray900"], "#1D1D1F")
        self.assertEqual(colors["orange100"], "#FFEBCC")
        self.assertEqual(list(colors), ai.palette_names())
        self.assertNotIn("primaryAction", colors)  # semantic roles aren't palette colors

    def test_colorset_components_as_hex_or_fractions(self):
        with tempfile.TemporaryDirectory() as folder:
            sets = Path(folder)
            for name, components in [("a", {"red": "0x0A", "green": "0xFF", "blue": "0x00"}),
                                     ("b", {"red": "1.000", "green": "0.5", "blue": "0.000"})]:
                (sets / f"{name}.colorset").mkdir()
                dark = {"idiom": "universal", "appearances": [{"appearance": "luminosity", "value": "dark"}],
                        "color": {"components": {"red": "0x00", "green": "0x00", "blue": "0x00"}}}
                (sets / f"{name}.colorset" / "Contents.json").write_text(json.dumps(
                    {"colors": [dark, {"idiom": "universal", "color": {"components": components}}]}))
            self.assertEqual(ai.colorset_hex("a", sets), "#0AFF00")
            self.assertEqual(ai.colorset_hex("b", sets), "#FF8000")

    def test_light_colors_get_dark_text(self):
        self.assertFalse(ai.is_light("#0071E3"))
        self.assertFalse(ai.is_light("#1D1D1F"))
        self.assertTrue(ai.is_light("#FFEBCC"))
        self.assertTrue(ai.is_light("#F5F5F7"))


class ConfigTests(unittest.TestCase):
    colors = {"blue500": "#0071E3", "gray900": "#1D1D1F", "gray50": "#F5F5F7"}

    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.base = Path(self.folder.name)
        (self.base / "shots").mkdir()
        (self.base / "shots" / "a.png").write_bytes(png(1320, 2868))

    def tearDown(self):
        self.folder.cleanup()

    def screen(self, **changes):
        screen = {"color": "blue500", "chipText": " Golf scoring ", "headline": "Keep Score", "img": "shots/a.png"}
        screen.update(changes)
        return screen

    def test_a_good_config(self):
        screens = ai.parse_config({"screens": [self.screen(), self.screen(img=str(self.base / "shots" / "a.png"))]},
                                  self.base, self.colors)
        self.assertEqual(len(screens), 2)
        self.assertEqual(screens[0].chip, "Golf scoring")
        self.assertEqual(screens[0].img, (self.base / "shots" / "a.png").resolve())
        self.assertEqual(screens[1].img, self.base / "shots" / "a.png")

    def test_bad_configs_say_what_to_fix(self):
        cases = [([], "non-empty \"screens\""), ({"screens": []}, "non-empty"), ({"screens": ["x"]}, "isn't an object"),
                 ({"screens": [self.screen(headline="")]}, "needs headline"),
                 ({"screens": [{"color": "blue500"}]}, "needs chipText, headline, img"),
                 ({"screens": [self.screen(img="shots/missing.png")]}, "no image at"),
                 ({"screens": [self.screen(color="primaryAction")]}, "unknown color 'primaryAction'; use one of blue500, gray900, gray50")]
        for data, message in cases:
            with self.subTest(data=data), self.assertRaises(ai.ConfigError) as caught:
                ai.parse_config(data, self.base, self.colors)
            self.assertIn(message, str(caught.exception))

    def test_jobs_number_slug_and_color_the_text(self):
        screens = ai.parse_config({"screens": [self.screen(), self.screen(color="gray50", headline="Every round, saved.")]},
                                  self.base, self.colors)
        work = ai.jobs(screens, self.colors, Path("/out"))
        self.assertEqual((work[0]["width"], work[0]["height"]), (1320, 2868))
        self.assertEqual(ai.jobs(screens, self.colors, Path("/out"), (1242, 2688))[1]["width"], 1242)
        self.assertEqual([job["out"] for job in work], ["/out/01-keep-score.png", "/out/02-every-round-saved.png"])
        self.assertEqual((work[0]["headlineColor"], work[0]["chipBackground"], work[0]["chipText"]),
                         ("#FFFFFF", "#FFFFFF", "#0071E3"))
        self.assertEqual((work[1]["headlineColor"], work[1]["chipBackground"], work[1]["chipText"]),
                         ("#1D1D1F", "#1D1D1F", "#F5F5F7"))

    def test_the_output_folder(self):
        self.assertEqual(ai.output_folder({}, self.base, None), ai.DEFAULT_OUT)
        self.assertEqual(ai.output_folder({"output": "out"}, self.base, None), (self.base / "out").resolve())
        self.assertEqual(ai.output_folder({"output": "out"}, self.base, Path("/x")), Path("/x"))

    def test_slugs(self):
        self.assertEqual(ai.slug("Keep Score on Your Phone"), "keep-score-on-your-phone")
        self.assertEqual(ai.slug("¡!"), "screen")

    def test_check_finds_wrong_sizes_and_alpha(self):
        good, other, retina, alpha = (self.base / n for n in ("good.png", "other.png", "retina.png", "alpha.png"))
        good.write_bytes(png(1320, 2868))
        other.write_bytes(png(1290, 2796))
        retina.write_bytes(png(2640, 5736))  # a @2x drawing of the default size
        alpha.write_bytes(png(1320, 2868, color_type=6))
        problems = ai.check([good, other, retina, alpha])
        self.assertEqual(len(problems), 3)
        self.assertIn("1290×2796, not 1320×2868", problems[0])
        self.assertIn("2640×5736", problems[1])
        self.assertIn("alpha", problems[2])
        self.assertEqual(ai.check([other], (1290, 2796)), [])
        self.assertEqual(len(ai.check([good], (1242, 2688))), 1)

    def test_sizes(self):
        self.assertEqual(ai.DEFAULT_SIZE, (1320, 2868))
        self.assertEqual(ai.parse_size("1320x2868"), (1320, 2868))
        self.assertEqual(ai.parse_size(" 1242 × 2688 "), (1242, 2688))
        self.assertEqual(ai.parse_size("1206x2622"), (1206, 2622))  # App Store Connect's 6.1"/6.3" slot
        self.assertEqual(ai.parse_size("1179x2556"), (1179, 2556))
        for bad in ["2580x5592", "1290", "big", "2868x1320"]:
            with self.subTest(bad=bad), self.assertRaises(ai.ConfigError):
                ai.parse_size(bad)
        # Every size is one App Store Connect accepts for iPhone.
        for width, height in ai.SIZES:
            self.assertIsNotNone(ai.screenshots.display_for(width, height))
        self.assertEqual(ai.screenshots.display_for(1206, 2622), 'iPhone 6.3" (Dynamic Island, medium)')

    def test_the_starter_config_is_valid_once_shot(self):
        data = json.loads(ai.DEFAULT_CONFIG.read_text())
        self.assertTrue(data["screens"])  # any number of screens; people edit it
        colors = ai.palette()
        for screen in data["screens"]:
            self.assertIn(screen["color"], colors)
            self.assertTrue(all(isinstance(screen.get(k), str) for k in ("chipText", "headline", "img")))


if __name__ == "__main__":
    unittest.main()
