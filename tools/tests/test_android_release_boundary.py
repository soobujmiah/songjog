"""Exercise the release artifact check with synthetic manifests and APKs."""

import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from tools.verify_android_release_boundary import verify_apk, verify_manifest


MANIFEST = '''<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.songjog.songjog">
<application {application_attrs}><activity android:name=".MainActivity" android:exported="true">
<intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter>
</activity>{extra}</application></manifest>'''


class ReleaseBoundaryTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.manifest = Path(self.temp.name) / 'AndroidManifest.xml'
        self.apk = Path(self.temp.name) / 'release.apk'

    def write_manifest(self, **kwargs):
        self.manifest.write_text(MANIFEST.format(application_attrs=kwargs.get('application_attrs', ''), extra=kwargs.get('extra', '')))

    def write_apk(self, entries):
        with ZipFile(self.apk, 'w') as apk:
            for name, data in entries.items():
                apk.writestr(name, data)

    def test_valid_release_artifacts(self):
        self.write_manifest()
        self.write_apk({'classes.dex': b'normal', 'classes2.dex': b'normal'})
        verify_manifest(self.manifest)
        verify_apk(self.apk)

    def test_debug_activity_and_alias_are_rejected(self):
        for extra in ('<activity android:name=".DebugMainActivity"/>',
                      '<activity-alias android:name=".Alias" android:targetActivity=".DebugMainActivity"/>'):
            with self.subTest(extra=extra):
                self.write_manifest(extra=extra)
                with self.assertRaises(ValueError):
                    verify_manifest(self.manifest)

    def test_debuggable_or_extra_launcher_is_rejected(self):
        self.write_manifest(application_attrs='android:debuggable="true"')
        with self.assertRaises(ValueError):
            verify_manifest(self.manifest)
        self.write_manifest(extra='''<activity android:name=".Other" android:exported="true"><intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter></activity>''')
        with self.assertRaises(ValueError):
            verify_manifest(self.manifest)

    def test_debug_class_in_secondary_dex_or_missing_dex_is_rejected(self):
        self.write_apk({'classes.dex': b'normal', 'classes2.dex': b'Lcom/songjog/songjog/DebugMainActivity;'})
        with self.assertRaises(ValueError):
            verify_apk(self.apk)
        self.write_apk({'assets/data': b'no dex'})
        with self.assertRaises(ValueError):
            verify_apk(self.apk)


if __name__ == '__main__':
    unittest.main()
