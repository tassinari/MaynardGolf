"""Unit tests for tools/make-course-directory.py (20-course-search CS-DIR, #297)."""

import importlib.util
import unittest
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
_spec = importlib.util.spec_from_file_location("make_course_directory", ROOT / "tools" / "make-course-directory.py")
tool = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(tool)

CSV = (
    "id,name,latitude,longitude,country,state,city,type,holes,par,phone\n"
    "0e1e596d-8e86-4ff8-90e9-6a439a0ba271,  Stow\tAcres  Country Club ,42.4185123,-71.5233,US,MA,Stow,Public,36,72,+1\n"
    "c4ba81b6-ac7b-4158-808a-1806500b665b,Cedar Ridge,42.39,-71.56,US,MA,,Public,,70,\n"
    "missing-coords,No Place,,,US,MA,Nowhere,Public,18,72,\n"
    ",No Id,42,-71,US,MA,Stow,Public,18,72,\n"
)


class MakeCourseDirectoryTests(unittest.TestCase):
    def test_rows_keep_only_what_search_needs(self):
        self.assertEqual(tool.rows(CSV), [
            ["0e1e596d8e864ff890e96a439a0ba271", "Stow Acres Country Club", "Stow", "MA", "36", "42.4185", "-71.5233"],
            ["c4ba81b6ac7b4158808a1806500b665b", "Cedar Ridge", "", "MA", "", "42.3900", "-71.5600"],
        ])

    def test_a_resource_round_trips_and_checks_clean(self):
        compact = tool.rows(CSV)
        resource = tool.encode(compact)
        info, body = tool.decode(resource)
        self.assertEqual(info["format"], tool.FORMAT)
        self.assertEqual(info["tag"], tool.TAG)
        self.assertEqual(info["rows"], "2")
        self.assertEqual(body, tool.body(compact))
        self.assertEqual(tool.problems(resource), [])
        self.assertIn("OpenGolfAPI", zlib.decompress(resource, -15).split(b"\n")[0].decode())

    def test_a_stale_or_edited_resource_is_caught(self):
        compact = tool.rows(CSV)
        self.assertTrue(any("pinned" in p for p in tool.problems(tool.encode(compact, tag="v1.0.0"))))
        self.assertTrue(any("source checksum" in p for p in tool.problems(tool.encode(compact, source="0" * 64))))
        text = zlib.decompress(tool.encode(compact), -15).replace(b"Cedar Ridge", b"Cedar Rigde")
        edited = zlib.compressobj(9, zlib.DEFLATED, -15)
        self.assertTrue(any("edited" in p for p in tool.problems(edited.compress(text) + edited.flush())))
        self.assertEqual(tool.problems(b"not deflate")[0].split(":")[0], "not a course directory")

    def test_the_bundled_resource_is_the_pinned_release(self):
        # The release step (CS-DIR-03): raise TAG and SOURCE_SHA256, run the tool, commit the resource.
        self.assertEqual(tool.problems(tool.OUTPUT.read_bytes()), [],
                         "Run python3 tools/make-course-directory.py and commit MaynardGolf/CourseSearch/.")


    def test_a_local_csv_must_be_the_pinned_release(self):
        # #307's review: an unrelated or older CSV would be stamped with the pinned tag and pass --check.
        import contextlib, io, tempfile
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "opengolfapi-us.csv"
            path.write_text(CSV)
            with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as refused:
                tool.source_csv(path)
            self.assertIn("isn't OpenGolf", str(refused.exception.code))
            output = Path(folder) / "out.deflate"
            with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                tool.main(["--csv", str(path), "--output", str(output)])
            self.assertFalse(output.exists())


if __name__ == "__main__":
    unittest.main()
