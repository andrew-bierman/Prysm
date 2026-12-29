"""Unit tests for Scripts/change_app_name.py."""
from __future__ import annotations

import importlib.util
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "Scripts/change_app_name.py"

spec = importlib.util.spec_from_file_location("change_app_name", SCRIPT)
assert spec and spec.loader
change_app_name = importlib.util.module_from_spec(spec)
spec.loader.exec_module(change_app_name)

APP_CONFIG = """import Foundation

enum AppConfig {
    static let appName = "Prysm AI"
    static let appShortName = "Prysm"
    static let assistantName = "Prysm AI"
    static let bundleIdBase = "andrewbierman.prysm"
}
"""

PBXPROJ = """\
		INFOPLIST_KEY_CFBundleDisplayName = Prysm;
		PRODUCT_BUNDLE_IDENTIFIER = andrewbierman.prysm;
		PRODUCT_BUNDLE_IDENTIFIER = andrewbierman.prysm.tests;
		PRODUCT_BUNDLE_IDENTIFIER = andrewbierman.prysm.uitests;
"""


def make_project(tmp: str) -> Path:
    root = Path(tmp)
    (root / "Prysm/Constants").mkdir(parents=True)
    (root / "Prysm.xcodeproj").mkdir()
    (root / "Prysm/Constants/AppConfig.swift").write_text(APP_CONFIG, encoding="utf-8")
    (root / "Prysm.xcodeproj/project.pbxproj").write_text(PBXPROJ, encoding="utf-8")
    return root


class ChangeAppNameTests(unittest.TestCase):
    def test_rename_updates_branding_and_preserves_test_bundle_suffixes(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_project(tmp)
            self.assertTrue(change_app_name.update_app_name("Spectrum AI", "Spectrum", project_root=root))

            config = (root / "Prysm/Constants/AppConfig.swift").read_text(encoding="utf-8")
            self.assertIn('static let appName = "Spectrum AI"', config)
            self.assertIn('static let appShortName = "Spectrum"', config)
            self.assertIn('static let assistantName = "Spectrum AI"', config)
            self.assertIn('static let bundleIdBase = "andrewbierman.spectrum-ai"', config)

            pbxproj = (root / "Prysm.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
            self.assertIn("INFOPLIST_KEY_CFBundleDisplayName = \"Spectrum AI\";", pbxproj)
            self.assertIn("PRODUCT_BUNDLE_IDENTIFIER = \"andrewbierman.spectrum-ai\";", pbxproj)
            self.assertIn("PRODUCT_BUNDLE_IDENTIFIER = \"andrewbierman.spectrum-ai.tests\";", pbxproj)
            self.assertIn("PRODUCT_BUNDLE_IDENTIFIER = \"andrewbierman.spectrum-ai.uitests\";", pbxproj)
            self.assertNotIn("andrewbierman.prysm", pbxproj)

    def test_short_name_defaults_to_first_word(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_project(tmp)
            self.assertTrue(change_app_name.update_app_name("Aurora AI", project_root=root))
            config = (root / "Prysm/Constants/AppConfig.swift").read_text(encoding="utf-8")
            self.assertIn('static let appShortName = "Aurora"', config)

    def test_quoted_project_values_are_replaced(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_project(tmp)
            project = root / "Prysm.xcodeproj/project.pbxproj"
            project.write_text(
                '\t\tINFOPLIST_KEY_CFBundleDisplayName = "Prysm AI";\n'
                '\t\tPRODUCT_BUNDLE_IDENTIFIER = "andrewbierman.prysm";\n'
                '\t\tPRODUCT_BUNDLE_IDENTIFIER = "andrewbierman.prysm.tests";\n',
                encoding="utf-8",
            )
            self.assertTrue(change_app_name.update_app_name("Flux AI", "Flux", project_root=root))
            pbxproj = project.read_text(encoding="utf-8")
            self.assertIn('INFOPLIST_KEY_CFBundleDisplayName = "Flux AI";', pbxproj)
            self.assertIn('PRODUCT_BUNDLE_IDENTIFIER = "andrewbierman.flux-ai";', pbxproj)
            self.assertIn('PRODUCT_BUNDLE_IDENTIFIER = "andrewbierman.flux-ai.tests";', pbxproj)

    def test_invalid_names_leave_project_untouched(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = make_project(tmp)
            config_path = root / "Prysm/Constants/AppConfig.swift"
            project_path = root / "Prysm.xcodeproj/project.pbxproj"
            before_config = config_path.read_text(encoding="utf-8")
            before_project = project_path.read_text(encoding="utf-8")

            for bad_name in ("", "   ", 'Bad"Name', "Bad\\Name", "Bad\nName"):
                self.assertFalse(change_app_name.update_app_name(bad_name, project_root=root))
            self.assertFalse(change_app_name.update_app_name("Spectrum AI", 'Bad"Short', project_root=root))

            self.assertEqual(config_path.read_text(encoding="utf-8"), before_config)
            self.assertEqual(project_path.read_text(encoding="utf-8"), before_project)

    def test_missing_files_return_false(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            self.assertFalse(change_app_name.update_app_name("Spectrum AI", project_root=Path(tmp)))


if __name__ == "__main__":
    unittest.main()
