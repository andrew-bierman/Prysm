"""Linux-runnable behavior tests for release shell scripts using stubbed Xcode tools."""
from __future__ import annotations

import os
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILD_SH = ROOT / "build.sh"
CI_PRE = ROOT / "ci_scripts/ci_pre_xcodebuild.sh"


def write_executable(path: Path, content: str) -> None:
    path.write_text(content, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)


def make_build_stubs(tmp: Path) -> Path:
    bin_dir = tmp / "bin"
    bin_dir.mkdir()
    write_executable(
        bin_dir / "xcodebuild",
        """#!/bin/sh
{
  printf 'CALL\\n'
  printf '%s\\n' "$@"
} >> "$STUB_LOG"
exit "${STUB_XCODEBUILD_EXIT:-0}"
""",
    )
    return bin_dir


class BuildScriptTests(unittest.TestCase):
    def run_build(self, *args: str, exit_code: str = "0") -> tuple[subprocess.CompletedProcess[str], str]:
        with tempfile.TemporaryDirectory() as tmp_name:
            tmp = Path(tmp_name)
            bin_dir = make_build_stubs(tmp)
            log = tmp / "calls.log"
            env = os.environ.copy()
            env["PATH"] = f"{bin_dir}:{env['PATH']}"
            env["STUB_LOG"] = str(log)
            env["STUB_XCODEBUILD_EXIT"] = exit_code
            result = subprocess.run(
                ["bash", str(BUILD_SH), *args],
                cwd=ROOT,
                env=env,
                text=True,
                capture_output=True,
                check=False,
            )
            calls = log.read_text(encoding="utf-8") if log.exists() else ""
            return result, calls

    def test_builds_requested_platforms(self) -> None:
        for platform, expected_destination in (
            ("iOS", "platform=iOS Simulator,name=iPhone 15 Pro"),
            ("macOS", "platform=macOS"),
            ("visionOS", "platform=visionOS Simulator,name=Apple Vision Pro"),
        ):
            with self.subTest(platform=platform):
                result, calls = self.run_build(platform)
                self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
                self.assertIn(expected_destination, calls)
                self.assertIn("Build successful", result.stdout)

    def test_default_platform_is_ios(self) -> None:
        result, calls = self.run_build()
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("platform=iOS Simulator,name=iPhone 15 Pro", calls)

    def test_failure_prints_banner_and_propagates_nonzero_status(self) -> None:
        result, calls = self.run_build("macOS", exit_code="65")
        self.assertEqual(result.returncode, 65)
        self.assertIn("Build failed", result.stdout + result.stderr)
        self.assertNotIn("Build successful", result.stdout)
        self.assertIn("platform=macOS", calls)

    def test_unknown_platform_fails_without_invoking_xcodebuild(self) -> None:
        result, calls = self.run_build("windows")
        self.assertEqual(result.returncode, 1)
        self.assertIn("Unknown platform", result.stdout + result.stderr)
        self.assertEqual(calls, "")

    def test_all_builds_each_platform(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_name:
            tmp = Path(tmp_name)
            bin_dir = make_build_stubs(tmp)
            log = tmp / "calls.log"
            env = os.environ.copy()
            env["PATH"] = f"{bin_dir}:{env['PATH']}"
            env["STUB_LOG"] = str(log)
            env["STUB_XCODEBUILD_EXIT"] = "0"
            result = subprocess.run(
                ["bash", str(BUILD_SH), "all"],
                cwd=tmp,
                env=env,
                text=True,
                capture_output=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            calls = log.read_text(encoding="utf-8")
            self.assertEqual(calls.count("CALL"), 3)
            for destination in (
                "platform=iOS Simulator,name=iPhone 15 Pro",
                "platform=macOS",
                "platform=visionOS Simulator,name=Apple Vision Pro",
            ):
                self.assertIn(destination, calls)


class XcodeCloudPreBuildHookTests(unittest.TestCase):
    def run_hook(
        self,
        sdk_version: str = "27.2",
        *,
        action: str = "archive",
        platform: str = "iOS",
    ) -> tuple[subprocess.CompletedProcess[str], str]:
        with tempfile.TemporaryDirectory() as tmp_name:
            tmp = Path(tmp_name)
            bin_dir = tmp / "bin"
            bin_dir.mkdir()
            log = tmp / "xcrun.log"
            write_executable(
                bin_dir / "xcodebuild",
                "#!/bin/sh\necho 'Xcode 27.3'\n",
            )
            write_executable(
                bin_dir / "swift",
                "#!/bin/sh\necho 'Swift 6.4'\n",
            )
            write_executable(
                bin_dir / "xcrun",
                """#!/bin/sh
printf '%s\\n' "$@" >> "$STUB_LOG"
if [ "$1" = "--sdk" ] && [ "$2" = "iphoneos" ] && [ "$3" = "--show-sdk-version" ]; then
  printf '%s\\n' "$STUB_SDK_VERSION"
  exit 0
fi
exit 1
""",
            )
            env = os.environ.copy()
            env["PATH"] = f"{bin_dir}:{env['PATH']}"
            env["STUB_LOG"] = str(log)
            env["STUB_SDK_VERSION"] = sdk_version
            env["CI_XCODEBUILD_ACTION"] = action
            env["CI_PRODUCT_PLATFORM"] = platform
            result = subprocess.run(
                ["bash", str(CI_PRE)],
                cwd=ROOT,
                env=env,
                text=True,
                capture_output=True,
                check=False,
            )
            xcrun_calls = log.read_text(encoding="utf-8") if log.exists() else ""
            return result, xcrun_calls

    def test_archive_ios_accepts_sdk_27_or_newer(self) -> None:
        for sdk in ("27", "27.0", "27.2", "28.0"):
            with self.subTest(sdk=sdk):
                result, calls = self.run_hook(sdk)
                self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
                self.assertIn("--show-sdk-version", calls)

    def test_archive_ios_rejects_old_or_malformed_sdk(self) -> None:
        for sdk in ("26.5", "18.0", "notaversion", ""):
            with self.subTest(sdk=sdk):
                result, _ = self.run_hook(sdk)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("iPhoneOS SDK", result.stderr + result.stdout)

    def test_non_archive_or_non_ios_build_skips_sdk_gate(self) -> None:
        for action, platform in (("build", "iOS"), ("archive", "macOS")):
            with self.subTest(action=action, platform=platform):
                result, calls = self.run_hook("26.5", action=action, platform=platform)
                self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
                self.assertEqual(calls, "")


if __name__ == "__main__":
    unittest.main()
