import importlib.util
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('ci_version', Path(__file__).resolve().parents[1] / 'scripts/prepare_ci_version.py')
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class VersionTests(unittest.TestCase):
    def test_supported_tags(self):
        for tag, expected in [('1.0', '1.0'), ('v1.2', '1.2'), ('1.2.3', '1.2.3'), ('v10.20.30', '10.20.30')]:
            with self.subTest(tag=tag):
                self.assertEqual(module.version_from_tag(tag), expected)

    def test_invalid_tags(self):
        for tag in ['', 'main', 'refs/tags/v1.2', 'v1', 'v1.2.3-beta', '1.2\nrelease_tag=bad', '../1.2']:
            with self.subTest(tag=tag), self.assertRaises(ValueError):
                module.version_from_tag(tag)

    def test_tag_overrides_stale_version_for_packaging(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'VERSION').write_text('1.0\n')
            self.assertEqual(module.prepare(root, 'v1.2.3'), '1.2.3')
            self.assertEqual((root / 'VERSION').read_text(), '1.2.3\n')

    def test_branch_build_leaves_version_unchanged(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'VERSION').write_text('1.0\n')
            self.assertEqual(module.prepare(root, ''), '1.0')
            self.assertEqual((root / 'VERSION').read_text(), '1.0\n')


if __name__ == '__main__':
    unittest.main()
