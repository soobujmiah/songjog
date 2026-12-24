"""Static source-set checks; device/merged-manifest verification is still required."""

import unittest
from pathlib import Path
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "apps/android/android/app/src"
ANDROID = "{http://schemas.android.com/apk/res/android}"
TOOLS = "{http://schemas.android.com/tools}"


class AndroidDebugBoundaryTest(unittest.TestCase):
    def test_release_activity_has_no_test_control_entrypoints(self):
        path = APP / "main/kotlin/com/songjog/songjog/MainActivity.kt"
        source = path.read_text(encoding="utf-8")
        # FlutterFragmentActivity: the app lock (local_auth) needs a FragmentActivity.
        self.assertIn("open class MainActivity : FlutterFragmentActivity()", source)
        for marker in ("test_action", "com.songjog/debug", "seedProfile", "seedSale", "resetApp"):
            self.assertNotIn(marker, source)
        # Profile builds share main, not debug, sources; neither may contain test controls.
        for source_set in ("main", "profile", "release"):
            for candidate in (APP / source_set).rglob("*.kt"):
                code = candidate.read_text(encoding="utf-8")
                for marker in ("test_action", "com.songjog/debug", "seedProfile", "seedSale", "resetApp"):
                    self.assertNotIn(marker, code, f"{marker} in {candidate}")

    def test_launcher_source_sets_are_separate(self):
        main = ET.parse(APP / "main/AndroidManifest.xml").getroot()
        debug = ET.parse(APP / "debug/AndroidManifest.xml").getroot()
        main_activities = main.find("application").findall("activity")
        self.assertTrue(any(a.get(ANDROID + "name") == ".MainActivity" and
                            a.get(ANDROID + "exported") == "true" for a in main_activities))
        debug_activities = debug.find("application").findall("activity")
        self.assertTrue(any(a.get(ANDROID + "name") == ".MainActivity" and
                            a.get(TOOLS + "node") == "remove" for a in debug_activities))
        self.assertTrue(any(a.get(ANDROID + "name") == ".DebugMainActivity" and
                            a.get(ANDROID + "exported") == "true" for a in debug_activities))

    def test_debug_controls_are_debug_only_and_no_intent_dispatch(self):
        path = APP / "debug/kotlin/com/songjog/songjog/DebugMainActivity.kt"
        source = path.read_text(encoding="utf-8")
        self.assertIn("class DebugMainActivity : MainActivity()", source)
        self.assertIn('"com.songjog/debug"', source)
        for marker in ("test_action", "getStringExtra", "_nativeSeedProfile", "_nativeSeedSale"):
            self.assertNotIn(marker, source)


if __name__ == "__main__":
    unittest.main()
