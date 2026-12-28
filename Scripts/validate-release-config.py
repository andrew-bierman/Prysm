#!/usr/bin/env python3
"""Validate Prysm App Store Connect config, AppIcon catalog, and ExportOptions plist."""
from __future__ import annotations

import json
import plistlib
import re
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def png_info(path: Path) -> tuple[int, int, int]:
    """Return (width, height, color_type) from a PNG IHDR chunk without external dependencies."""
    data = path.read_bytes()
    if len(data) < 26 or data[:8] != PNG_SIGNATURE or data[12:16] != b"IHDR":
        raise ValueError(f"Not a valid PNG file: {path}")
    width, height, _bit_depth, color_type = struct.unpack(">IIBB", data[16:26])
    return width, height, color_type


def validate_asc_submit(root: Path) -> list[str]:
    problems: list[str] = []
    asc_path = root / ".github/asc-submit.json"
    if not asc_path.is_file():
        return ["Missing .github/asc-submit.json"]
    try:
        asc = json.loads(asc_path.read_text(encoding="utf-8"))
    except ValueError as err:
        return [f"Invalid JSON in .github/asc-submit.json: {err}"]

    bundle_id = str(asc.get("bundle_id") or "").strip()
    pbxproj = root / "Prysm.xcodeproj/project.pbxproj"
    if not bundle_id:
        problems.append("asc-submit.json: missing bundle_id")
    elif pbxproj.is_file() and f"PRODUCT_BUNDLE_IDENTIFIER = {bundle_id};" not in pbxproj.read_text(encoding="utf-8"):
        problems.append(f"asc-submit.json: bundle_id {bundle_id!r} not found in Prysm.xcodeproj/project.pbxproj")

    metadata_doc = str(asc.get("metadata_doc") or "").strip()
    if metadata_doc and not (root / metadata_doc).is_file():
        problems.append(f"asc-submit.json: metadata_doc not found: {metadata_doc}")

    platforms = asc.get("platforms") or {}
    for platform in ("ios", "macos"):
        if platform not in platforms:
            problems.append(f"asc-submit.json: missing platform {platform!r}")

    return problems


def validate_app_icons(root: Path) -> list[str]:
    problems: list[str] = []
    iconset = root / "Prysm/Assets.xcassets/AppIcon.appiconset"
    contents_path = iconset / "Contents.json"
    if not contents_path.is_file():
        return ["Missing Prysm/Assets.xcassets/AppIcon.appiconset/Contents.json"]
    try:
        contents = json.loads(contents_path.read_text(encoding="utf-8"))
    except ValueError as err:
        return [f"Invalid JSON in AppIcon Contents.json: {err}"]

    images = contents.get("images") or []
    if not images:
        return ["AppIcon Contents.json has no image entries"]

    referenced: set[str] = set()
    for entry in images:
        filename = entry.get("filename")
        if not filename:
            problems.append(f"AppIcon entry missing filename: {entry}")
            continue
        referenced.add(filename)
        png_path = iconset / filename
        if not png_path.is_file():
            problems.append(f"AppIcon missing file: {filename}")
            continue

        match = re.fullmatch(r"(\d+(?:\.\d+)?)x(\d+(?:\.\d+)?)", str(entry.get("size") or ""))
        scale_match = re.fullmatch(r"(\d+)x", str(entry.get("scale") or "1x"))
        if not match or not scale_match:
            problems.append(f"AppIcon invalid size/scale for {filename}: {entry.get('size')} @ {entry.get('scale')}")
            continue

        scale = int(scale_match.group(1))
        expected = (int(round(float(match.group(1)) * scale)), int(round(float(match.group(2)) * scale)))
        try:
            width, height, color_type = png_info(png_path)
        except ValueError as err:
            problems.append(str(err))
            continue

        if (width, height) != expected:
            problems.append(f"AppIcon {filename}: dimensions {(width, height)} do not match expected {expected}")

        if entry.get("platform") == "ios" and color_type in (4, 6):
            problems.append(
                f"AppIcon {filename}: iOS icon must be opaque (no alpha channel), got PNG color_type={color_type}"
            )

    for png in sorted(iconset.glob("*.png")):
        if png.name not in referenced:
            problems.append(f"AppIcon unreferenced PNG file: {png.name}")

    return problems


def validate_export_options(root: Path) -> list[str]:
    export_plist = root / "ExportOptions-AppStore.plist"
    if not export_plist.is_file():
        return ["Missing ExportOptions-AppStore.plist"]
    try:
        plist = plistlib.loads(export_plist.read_bytes())
    except Exception as err:  # noqa: BLE001
        return [f"Invalid plist in ExportOptions-AppStore.plist: {err}"]
    if plist.get("method") != "app-store-connect":
        return [f"ExportOptions-AppStore.plist: expected method 'app-store-connect', got {plist.get('method')!r}"]
    return []


def validate_all(root: Path = ROOT) -> list[str]:
    return validate_asc_submit(root) + validate_app_icons(root) + validate_export_options(root)


def main() -> int:
    problems = validate_all(ROOT)
    if problems:
        for problem in problems:
            print(f"ERROR: {problem}", file=sys.stderr)
        return 1
    print("OK: Prysm ASC config, AppIcon catalog, and ExportOptions-AppStore.plist are valid.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
