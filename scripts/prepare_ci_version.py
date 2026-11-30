"""Make the tag authoritative for CI builds without changing the checked-in version."""
import os
from pathlib import Path
import re


def version_from_tag(tag):
    # CFBundleShortVersionString must be numeric. Allow the project's existing
    # two-component versions as well as conventional three-component tags.
    match = re.fullmatch(r"v?([0-9]+\.[0-9]+(?:\.[0-9]+)?)", tag)
    if not match:
        raise ValueError(f"Unsupported release tag {tag!r}; use 1.2, v1.2, 1.2.3, or v1.2.3")
    return match.group(1)


def prepare(root, tag):
    version_file = root / "VERSION"
    if tag:
        version = version_from_tag(tag)
        version_file.write_text(version + "\n")
    else:
        version = version_file.read_text().strip()
        if version_from_tag(version) != version:
            raise ValueError("VERSION must contain a numeric version without a v prefix")
    return version


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    tag = os.environ.get("RELEASE_TAG", "")
    version = prepare(root, tag)
    if output := os.environ.get("GITHUB_OUTPUT"):
        with open(output, "a") as stream:
            stream.write(f"version={version}\nrelease_tag={tag}\n")
    print(f"Building Bluewake {version}" + (f" for tag {tag}" if tag else " (CI only; no release upload)"))
