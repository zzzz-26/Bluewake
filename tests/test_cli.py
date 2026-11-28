"""Headless checks; no audio, media publication, or app UI is started."""
from pathlib import Path
import plistlib
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / 'build/Bluewake.app'
BINARY = APP / 'Contents/MacOS/Bluewake'


class CommandLineTests(unittest.TestCase):
    def test_help(self):
        result = subprocess.run([str(BINARY), '--help'], capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 0)
        self.assertIn('Bluewake', result.stdout)
        self.assertIn('--recover', result.stdout)

    def test_invalid_options_do_not_start_audio(self):
        for args in [
            ['--unknown'], ['--forward-controls'], ['--recover', '--interval', '-1'], ['--recover', '--helper'], ['--interval', '5'],
            ['--duration', '2'], ['--helper', '--duration', '0'],
            ['--helper', '--duration', 'nan'], ['--recover', '--interval', '1'],
            ['--recover', '--interval', '61'], ['--recover', '--interval'],
            ['--parent-pid', '42'], ['--helper', '--parent-pid', '2.5'],
        ]:
            with self.subTest(args=args):
                result = subprocess.run([str(BINARY), *args], capture_output=True, text=True, timeout=10)
                self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
                self.assertNotIn('Helper started', result.stdout)

    def test_bundle_identity_and_version(self):
        with (APP / 'Contents/Info.plist').open('rb') as stream:
            main = plistlib.load(stream)
        helper = APP / 'Contents/Helpers/Bluewake Audio.app'
        with (helper / 'Contents/Info.plist').open('rb') as stream:
            child = plistlib.load(stream)
        self.assertEqual(main['CFBundleShortVersionString'], (ROOT / 'VERSION').read_text().strip())
        self.assertTrue(main['LSUIElement'])
        self.assertIn('NSAppleEventsUsageDescription', main)
        self.assertNotEqual(main['CFBundleIdentifier'], child['CFBundleIdentifier'])
        self.assertTrue((helper / 'Contents/MacOS' / child['CFBundleExecutable']).is_file())
        self.assertTrue((APP / 'Contents/Resources/Bluewake.icns').is_file())
        subprocess.run(['codesign', '--verify', '--deep', '--strict', str(APP)], check=True, timeout=20)


if __name__ == '__main__':
    unittest.main()
