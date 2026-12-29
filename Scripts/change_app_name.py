#!/usr/bin/env python3
"""Update app branding while keeping Xcode's internal product name stable."""

import re
import sys
from pathlib import Path


def is_valid_brand_name(name):
    return name.isprintable() and bool(name.strip()) and not any(char in name for char in '"\\')


def replace_project_setting(content, setting, current_values, new_value, preserve_suffix=False):
    values = [re.escape(value) for value in current_values if value]
    if not values:
        return content
    alternatives = "|".join(values)
    suffix = r"(\.[A-Za-z0-9._-]+)?" if preserve_suffix else ""
    quoted_pattern = rf'^(\s*{re.escape(setting)}\s*=\s*)"(?:{alternatives}){suffix}"(?=;)'
    unquoted_pattern = rf'^(\s*{re.escape(setting)}\s*=\s*)(?:{alternatives}){suffix}(?=;)'

    def replace(match):
        extra_suffix = match.group(2) if preserve_suffix else ""
        return f'{match.group(1)}"{new_value}{extra_suffix or ""}"'

    content = re.sub(quoted_pattern, replace, content, flags=re.MULTILINE)
    return re.sub(unquoted_pattern, replace, content, flags=re.MULTILINE)


def update_app_name(new_name, new_short_name=None, project_root=None):
    """Update the app name in AppConfig.swift and Xcode project"""

    safe_bundle_name = new_name.lower().replace(" ", "-").replace("'", "")
    if not is_valid_brand_name(new_name) or not re.fullmatch(
        r"[a-z0-9-]+(?:\.[a-z0-9-]+)*", safe_bundle_name
    ):
        print("The full name must be printable and form a valid bundle identifier.", file=sys.stderr)
        return False

    if new_short_name is not None and not is_valid_brand_name(new_short_name):
        print("The short name must be printable and contain text without quotes or backslashes.", file=sys.stderr)
        return False

    short_name = new_short_name if new_short_name is not None else new_name.split()[0]
    bundle_id = f"andrewbierman.{safe_bundle_name}"
    root = Path(project_root) if project_root is not None else Path(__file__).resolve().parent.parent
    config_path = root / "Prysm" / "Constants" / "AppConfig.swift"
    project_path = root / "Prysm.xcodeproj" / "project.pbxproj"

    try:
        content = config_path.read_text(encoding="utf-8")
        project_content = project_path.read_text(encoding="utf-8")
    except OSError as error:
        print(error, file=sys.stderr)
        return False

    current_names = re.findall(r'static let app(?:Short)?Name = "([^"]*)"', content)
    current_bundle_ids = re.findall(r'static let bundleIdBase = "([^"]*)"', content)

    branding = {
        "appName": new_name,
        "appShortName": short_name,
        "assistantName": new_name,
        "bundleIdBase": bundle_id,
    }
    for setting, value in branding.items():
        content = re.sub(
            rf'static let {setting} = "[^"]*"',
            lambda match: f'static let {setting} = "{value}"',
            content,
        )

    project_content = replace_project_setting(
        project_content, "INFOPLIST_KEY_CFBundleDisplayName", current_names, new_name
    )
    project_content = replace_project_setting(
        project_content,
        "PRODUCT_BUNDLE_IDENTIFIER",
        current_bundle_ids,
        bundle_id,
        preserve_suffix=True,
    )
    config_path.write_text(content, encoding="utf-8")
    project_path.write_text(project_content, encoding="utf-8")

    print("✅ Updated Xcode project settings")
    print(f"✅ Updated app name to: {new_name}")
    print(f"   Short name: {short_name}")
    print(f"   Bundle ID: {bundle_id}")

    return True


def main():
    if len(sys.argv) < 2:
        print("Usage: python3 change_app_name.py 'New App Name' [short_name]")
        print("\nExamples:")
        print("  python3 change_app_name.py 'Spectrum AI' 'Spectrum'")
        print("  python3 change_app_name.py 'Prysm'")
        print("\nSuggested unique names:")
        print("  • Prysm")
        print("  • Spectrum AI")
        print("  • Refract AI")
        print("  • Flux AI")
        print("  • Radiant AI")
        print("  • Photon AI")
        print("  • Aurora AI")
        return

    new_name = sys.argv[1]
    short_name = sys.argv[2] if len(sys.argv) > 2 else None

    if not update_app_name(new_name, short_name):
        return 1

    print("\n📝 Next steps:")
    print("1. Clean build folder in Xcode (Cmd+Shift+K)")
    print("2. Build and run (Cmd+R)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
