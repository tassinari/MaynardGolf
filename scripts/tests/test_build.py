"""Exercise build.sh's test selection without starting Xcode or a simulator."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


SCRIPTS = Path(__file__).resolve().parents[1]


class BuildTests(unittest.TestCase):
    def test_release_paths_and_existing_archive_protection_without_uploading(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "repo"
            scripts = root / "scripts"
            scripts.mkdir(parents=True)
            for name in ["build.sh", "release.py"]:
                shutil.copy2(SCRIPTS / name, scripts / name)
            (scripts / "asc.py").write_text(
                'import sys\nif sys.argv[1] == "latest-build": print(41)\n')
            binaries = root / "bin"
            binaries.mkdir()
            commands = {
                "git": '''#!/bin/sh
case "$*" in
  *"rev-parse -q --verify"*) exit 1 ;;
  *"rev-parse --path-format=absolute --git-common-dir"*) echo "$TEST_GIT_DIR" ;;
  *"rev-parse HEAD"*) echo abc123 ;;
  *"branch --show-current"*) echo main ;;
  *"rev-list --count HEAD"*) echo 42 ;;
  *"log --no-merges"*) echo 'feat: example' ;;
esac
''',
                "xcodebuild": '''#!/bin/sh
case "$*" in
  *-showBuildSettings*) echo 'MARKETING_VERSION = 1.2' ;;
  *) echo 'Unexpected archive/upload' >&2; exit 99 ;;
esac
''',
            }
            for name, contents in commands.items():
                executable = binaries / name
                executable.write_text(contents)
                executable.chmod(0o755)
            key = Path(tmp) / "test.p8"
            key.write_text("fake; never sent to any service")
            env = dict(os.environ, PATH=str(binaries) + os.pathsep + os.environ["PATH"],
                       ASC_KEY_ID="test", ASC_ISSUER_ID="test", ASC_KEY_PATH=str(key),
                       TEST_GIT_DIR=str(root / ".git"))
            command = ["bash", str(scripts / "build.sh"), "release", "--dry-run", "--skip-tests"]
            result = subprocess.run(command, env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            release = root / "build/releases/MaynardGolf-1.2-42"
            self.assertIn(str(release / "MaynardGolf.xcarchive"), result.stdout)
            self.assertIn(str(release / "export"), result.stdout)
            notes = release / "release-notes.txt"
            self.assertIn("example", notes.read_text())
            archive = release / "MaynardGolf.xcarchive"
            archive.mkdir()
            marker = archive / "keep"
            marker.write_text("original")
            notes.write_text("original notes")
            result = subprocess.run(command, env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 4, result.stdout + result.stderr)
            self.assertIn("release artifacts already exist", result.stderr)
            self.assertEqual(marker.read_text(), "original")
            self.assertEqual(notes.read_text(), "original notes")

    def test_secret_credentials_are_private_exported_and_cleaned_on_exit(self):
        source = (SCRIPTS / "build.sh").read_text()
        credentials = source[source.index('ASC_TEMP_KEY_DIR=""'):source.index("\nrelease() {")]
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            fallback = root / "fallback.env"
            fallback.write_text("ASC_KEY_ID=local-id\nASC_ISSUER_ID=local-issuer\nASC_KEY_PATH=/missing-local-key\n")
            # Omit issuer from the environment to exercise fallback loading without replacing the secret.
            env = {key: value for key, value in os.environ.items() if not key.startswith("ASC_")}
            secret = "-----BEGIN PRIVATE KEY-----\nfake-test-key\n-----END PRIVATE KEY-----"
            env.update(ROOT=str(root), ASC_ENV_FILE=str(fallback), ASC_KEY_ID="ci-id",
                       ASC_PRIVATE_KEY=secret, EXPECTED_SECRET=secret)
            harness = ('fail_release() { echo "$*" >&2; exit 4; }\n' + credentials +
                       '\nload_credentials\n' +
                       "python3 - <<'CHECK'\n"
                       "import os, pathlib, stat\n"
                       "p = pathlib.Path(os.environ['ASC_KEY_PATH'])\n"
                       "assert p.read_text() == os.environ['EXPECTED_SECRET'] + '\\n'\n"
                       "assert stat.S_IMODE(p.stat().st_mode) == 0o600\n"
                       "assert stat.S_IMODE(p.parent.stat().st_mode) == 0o700\n"
                       "assert os.environ['ASC_KEY_ID'] == 'ci-id'\n"
                       "assert os.environ['ASC_ISSUER_ID'] == 'local-issuer'\n"
                       "assert 'ASC_PRIVATE_KEY' not in os.environ\n"
                       "print(p)\nCHECK\n")
            for exit_code in (0, 4):
                with self.subTest(exit_code=exit_code):
                    result = subprocess.run(["bash", "-eu", "-c", harness + f"exit {exit_code}\n"],
                                            env=env, capture_output=True, text=True)
                    self.assertEqual(result.returncode, exit_code, result.stdout + result.stderr)
                    key = Path(result.stdout.strip())
                    self.assertFalse(key.exists())
                    self.assertFalse(key.parent.exists())
            env["ASC_KEY_PATH"] = "/explicit-key.p8"
            result = subprocess.run(["bash", "-eu", "-c", harness], env=env,
                                    capture_output=True, text=True)
            self.assertEqual(result.returncode, 4)
            self.assertIn("set only one", result.stderr)
            self.assertNotIn(secret, result.stdout + result.stderr)

    def test_unit_command_runs_both_unit_targets_without_ui_automation(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            scripts = root / "scripts"
            scripts.mkdir()
            for name in ["build.sh", "coverage_gate.py", "coverage.json"]:
                shutil.copy2(SCRIPTS / name, scripts / name)
            binaries = root / "bin"
            binaries.mkdir()
            # The report intentionally misses every gate: a partial run must still exit successfully.
            report = root / "report.json"
            report.write_text(json.dumps({"targets": []}))
            args_file = root / "xcodebuild-args"
            commands = {
                "xcodebuild": '#!/bin/sh\nprintf "%s\\n" "$@" > "$TEST_BUILD_ARGS"\n',
                "xcrun": '#!/bin/sh\nif [ "$1" = xccov ]; then cat "$TEST_BUILD_REPORT"; fi\n',
            }
            for name, contents in commands.items():
                executable = binaries / name
                executable.write_text(contents)
                executable.chmod(0o755)
            env = dict(os.environ, PATH=str(binaries) + os.pathsep + os.environ["PATH"],
                       TEST_BUILD_ARGS=str(args_file), TEST_BUILD_REPORT=str(report))
            result = subprocess.run(["bash", str(scripts / "build.sh"), "test-unit", "--udid", "test-device",
                                     "--skip-testing", "MaynardGolfTests/BundleCourseDirectoryTests/theBudgetOnTheFullList()"],
                                    env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            args = args_file.read_text().splitlines()
            self.assertEqual([arg for arg in args if arg.startswith("-only-testing:")],
                             ["-only-testing:MaynardGolfTests", "-only-testing:MaynardUITests"])
            self.assertIn("-skip-testing:MaynardGolfTests/BundleCourseDirectoryTests/theBudgetOnTheFullList()", args)
            self.assertIn("Partial-suite coverage (report only)", result.stdout)
            self.assertIn("coverage (report only)", (root / "build/tests/test-unit-coverage.md").read_text())

    def test_optimized_command_runs_unit_targets_in_an_optimized_build(self):
        # #407: a SwiftData predicate crashed only in optimized builds, so the unit tests also run as Release.
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            scripts = root / "scripts"
            scripts.mkdir()
            shutil.copy2(SCRIPTS / "build.sh", scripts / "build.sh")
            binaries = root / "bin"
            binaries.mkdir()
            args_file = root / "xcodebuild-args"
            for name, contents in {"xcodebuild": '#!/bin/sh\nprintf "%s\\n" "$@" > "$TEST_BUILD_ARGS"\n',
                                   "xcrun": "#!/bin/sh\nexit 0\n"}.items():
                executable = binaries / name
                executable.write_text(contents)
                executable.chmod(0o755)
            env = dict(os.environ, PATH=str(binaries) + os.pathsep + os.environ["PATH"], TEST_BUILD_ARGS=str(args_file))
            result = subprocess.run(["bash", str(scripts / "build.sh"), "test-optimized", "--udid", "test-device"],
                                    env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            args = args_file.read_text().splitlines()
            self.assertEqual(args[args.index("-configuration") + 1], "Release")
            self.assertEqual(args[args.index("-derivedDataPath") + 1], str(root / "build/OptimizedDerivedData"))
            self.assertFalse(any(arg.startswith("-skip-testing:") for arg in args))
            self.assertIn("ENABLE_TESTABILITY=YES", args)
            self.assertIn("SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG", args)
            self.assertEqual([arg for arg in args if arg.startswith("-only-testing:")],
                             ["-only-testing:MaynardGolfTests", "-only-testing:MaynardUITests"])


if __name__ == "__main__":
    unittest.main()
