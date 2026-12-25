"""Packs the addon and the project templates into one archive for the Android app.

Usage: package_addon.py <repository> <output.zip>

A single archive, because the Android packager drops files that start with a dot. Only files that
Git tracks or would track are included, in their current state.
"""

import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path


def tracked_files(repository: Path) -> list[str]:
    command = ["git", "-C", str(repository), "ls-files", "-z"]
    command += ["--cached", "--others", "--exclude-standard", "app"]
    output = subprocess.run(command, capture_output=True, check=True).stdout.decode()
    return [f for f in output.split("\0") if f and (repository / f).is_file()]


def main() -> None:
    repository, output = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve()
    with tempfile.TemporaryDirectory() as temporary:
        root = Path(temporary)
        app, new = root / "app", root / "new"
        for name in tracked_files(repository):
            (root / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(repository / name, root / name)
        script = repository / "platform" / "common" / "create_templates.py"
        subprocess.run([sys.executable, str(script), str(app), str(new)], check=True)

        output.parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as archive:
            for folder, base in [(app / "addons", app), (new, root)]:
                for path in sorted(p for p in folder.rglob("*") if p.is_file()):
                    archive.write(path, path.relative_to(base).as_posix())
            archive.write(repository / "LICENSE", "licences/GoPad.txt")
            archive.write(repository / "LICENSE-MIT", "licences/GoPad parts under MIT.txt")
            print(len(archive.namelist()), "files")


if __name__ == "__main__":
    main()
