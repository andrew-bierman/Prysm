"""Unit tests for Scripts/validate-release-config.py."""
from __future__ import annotations

import importlib.util
import json
import plistlib
import struct
import tempfile
import unittest
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "Scripts/validate-release-config.py"

spec = importlib.util.spec_from_file_location("validate_release_config", SCRIPT)
assert spec and spec.loader
validator = importlib.util.module_from_spec(spec)
spec.loader.exec_module(validator)


def make_png(width: int, height: int, color_type: int) -> bytes:
    ihdr = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    ihdr_chunk = (
        struct.pack(">I", len(ihdr))
        + b"IHDR"
        + ihdr
        + struct.pack(">I", zlib.crc32(b"IHDR" + ihdr) & 0xFFFFFFFF)
    )
    iend_chunk = struct.pack(">I", 0) + b"IEND" + struct.pack(">I", zlib.crc32(b"IEND") & 0xFFFFFFFF)
    return b"\x89PNG\r\n\x1a\n" + ihdr_chunk + iend_chunk


class ValidateReleaseConfigTests(unittest.TestCase):
    def test_repo_passes_validation(self) -> None:
        self.assertEqual(validator.validate_all(ROOT), [])

    def test_bundle_id_mismatch_and_missing_doc_caught(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / ".github").mkdir()
            (root / "Prysm.xcodeproj").mkdir()
            (root / "Prysm.xcodeproj/project.pbxproj").write_text(
                "PRODUCT_BUNDLE_IDENTIFIER = com.example.other;\n", encoding="utf-8"
            )
            asc = {
                "bundle_id": "andrewbierman.prysm",
                "metadata_doc": "docs/missing.md",
                "platforms": {"ios": {}},
            }
            (root / ".github/asc-submit.json").write_text(json.dumps(asc), encoding="utf-8")
            problems = validator.validate_asc_submit(root)
            self.assertTrue(any("not found in Prysm.xcodeproj/project.pbxproj" in p for p in problems), problems)
            self.assertTrue(any("metadata_doc not found" in p for p in problems), problems)
            self.assertTrue(any("missing platform 'macos'" in p for p in problems), problems)

    def test_ios_alpha_icon_and_orphan_caught(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            iconset = root / "Prysm/Assets.xcassets/AppIcon.appiconset"
            iconset.mkdir(parents=True)
            (iconset / "ios-marketing-1024x1024@1x.png").write_bytes(make_png(512, 512, color_type=6))
            (iconset / "orphan.png").write_bytes(make_png(1024, 1024, color_type=2))
            contents = {
                "images": [
                    {
                        "filename": "ios-marketing-1024x1024@1x.png",
                        "idiom": "universal",
                        "platform": "ios",
                        "size": "1024x1024",
                    }
                ],
                "info": {"author": "xcode", "version": 1},
            }
            (iconset / "Contents.json").write_text(json.dumps(contents), encoding="utf-8")
            problems = validator.validate_app_icons(root)
            self.assertTrue(any("dimensions (512, 512)" in p for p in problems), problems)
            self.assertTrue(any("must be opaque" in p for p in problems), problems)
            self.assertTrue(any("unreferenced PNG file: orphan.png" in p for p in problems), problems)

    def test_bad_export_plist_caught(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "ExportOptions-AppStore.plist").write_bytes(plistlib.dumps({"method": "development"}))
            problems = validator.validate_export_options(root)
            self.assertTrue(any("app-store-connect" in p for p in problems), problems)

    def test_invalid_or_missing_age_rating_caught(self) -> None:
        for age_rating, expected in (
            (None, "missing age_rating"),
            ({"preset": "99+"}, "not one of"),
        ):
            with self.subTest(age_rating=age_rating):
                with tempfile.TemporaryDirectory() as tmp:
                    root = Path(tmp)
                    (root / ".github").mkdir()
                    asc = {
                        "bundle_id": "andrewbierman.prysm",
                        "platforms": {"ios": {}, "macos": {}},
                    }
                    if age_rating is not None:
                        asc["age_rating"] = age_rating
                    (root / ".github/asc-submit.json").write_text(json.dumps(asc), encoding="utf-8")
                    problems = validator.validate_asc_submit(root)
                    self.assertTrue(any(expected in p for p in problems), problems)

    def test_screenshot_spec_and_asc_mapping_drift_caught(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / ".github").mkdir()
            (root / "Scripts").mkdir()
            asc = {
                "bundle_id": "andrewbierman.prysm",
                "platforms": {
                    "ios": {"screenshots": {"iphone-6-9": "APP_IPHONE_67", "missing-target": "APP_IPAD"}},
                    "macos": {},
                },
            }
            (root / ".github/asc-submit.json").write_text(json.dumps(asc), encoding="utf-8")
            spec = {
                "app": {"bundle_id": "com.example.other", "scheme": "Prysm"},
                "targets": {
                    "iphone-6-9": {"label": "iPhone", "width": 1320, "height": 2868},
                },
                "slides": [
                    {"id": "chat", "filename": "01-chat.png", "title": "Chat"},
                    {"id": "chat", "filename": "01-chat.png", "title": ""},
                ],
            }
            (root / "Scripts/screenshots.json").write_text(json.dumps(spec), encoding="utf-8")

            problems = validator.validate_screenshots(root)
            self.assertTrue(any("does not match asc-submit.json" in p for p in problems), problems)
            self.assertTrue(any("missing-target" in p and "not defined" in p for p in problems), problems)
            self.assertTrue(any("duplicate slide id" in p for p in problems), problems)
            self.assertTrue(any("duplicate slide filename" in p for p in problems), problems)
            self.assertTrue(any("missing title" in p for p in problems), problems)

    def test_malformed_screenshot_spec_caught(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "Scripts").mkdir()
            (root / "Scripts/screenshots.json").write_text(
                json.dumps({"targets": {"iphone-6-9": {"label": "iPhone", "width": 0, "height": 100}}, "slides": []}),
                encoding="utf-8",
            )
            problems = validator.validate_screenshots(root)
            self.assertTrue(any("invalid width" in p for p in problems), problems)
            self.assertTrue(any("missing or empty slides" in p for p in problems), problems)


if __name__ == "__main__":
    unittest.main()
