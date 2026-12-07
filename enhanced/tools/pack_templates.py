"""Pack the Windows x64 export templates for the matching enhanced editor."""
import argparse
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("archive", type=Path)
args = parser.parse_args()
root = Path(__file__).resolve().parents[2]
args.archive.parent.mkdir(parents=True, exist_ok=True)
with ZipFile(args.archive, "w", ZIP_DEFLATED, compresslevel=5) as archive:
    archive.writestr("templates/version.txt", "4.8.dev\n")
    for mode in ("debug", "release"):
        for console in (False, True):
            suffix = ".console.exe" if console else ".exe"
            dest = "_console.exe" if console else ".exe"
            source = root / "bin" / f"godot.windows.template_{mode}.x86_64{suffix}"
            archive.write(source, f"templates/windows_{mode}_x86_64{dest}")
with ZipFile(args.archive) as archive:
    if archive.testzip() is not None:
        raise RuntimeError("Export template archive failed CRC verification")
