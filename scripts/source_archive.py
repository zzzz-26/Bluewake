"""Package only project sources; never package local logs, caches, or credentials."""
from pathlib import Path
import zipfile

root = Path(__file__).resolve().parents[1]
version = (root / 'VERSION').read_text().strip()
destination = root / 'dist' / f'Bluewake-{version}-source.zip'
destination.parent.mkdir(exist_ok=True)
allowed_dirs = {'Sources', 'Resources', 'scripts', 'tests', 'docs', '.github'}
allowed_files = {'README.md', 'LICENSE', 'VERSION', 'CHANGELOG.md', 'CONTRIBUTING.md', 'SECURITY.md', '.gitignore'}
with zipfile.ZipFile(destination, 'w', zipfile.ZIP_DEFLATED) as archive:
    for path in sorted(root.rglob('*')):
        relative = path.relative_to(root)
        if not path.is_file() or path.is_symlink():
            continue
        if relative.parts[0] not in allowed_dirs and str(relative) not in allowed_files:
            continue
        if '__pycache__' in relative.parts or path.name == '.DS_Store':
            continue
        archive.write(path, str(Path(f'Bluewake-{version}') / relative))
print(destination)
