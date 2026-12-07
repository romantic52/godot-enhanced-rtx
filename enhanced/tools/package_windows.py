"""Package the verified editor, Windows templates, runtime components and demo in their checkout layout."""
import argparse
from pathlib import Path
import subprocess
from zipfile import ZIP_DEFLATED, ZipFile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("archive", type=Path)
args = parser.parse_args()
root = Path(__file__).resolve().parents[2]
args.archive.parent.mkdir(parents=True, exist_ok=True)
tracked = subprocess.check_output(["git", "-C", root, "ls-files", "-z", "enhanced"], text=False)
files = {Path(name.decode("utf-8")) for name in tracked.split(b"\0") if name}
files.update(map(Path, ("LICENSE.txt", "COPYRIGHT.txt", "README.md")))
runtime = [
    "amd_fidelityfx_framegeneration_vk.dll", "amd_fidelityfx_loader_vk.dll",
    "AMD-FSR-LICENSE.md", "AMD-FSR-THIRD-PARTY.md", "sl.interposer.dll",
    "sl.common.dll", "sl.dlss.dll", "sl.dlss_d.dll", "sl.reflex.dll",
    "sl.nis.dll", "sl.pcl.dll", "NvLowLatencyVk.dll", "nvngx_dlss.dll", "nvngx_dlssd.dll",
    "Streamline-license.txt", "Streamline-3rd-party-licenses.md", "nvngx_dlss.license.txt",
    "nis.license.txt", "reflex.license.txt",
]
files.update(Path("bin") / name for name in runtime)
files.update(Path("enhanced/demo/build") / name for name in runtime)
for target in ("editor", "template_debug", "template_release"):
    for suffix in ("exe", "console.exe"):
        files.add(Path("bin") / f"godot.windows.{target}.x86_64.{suffix}")
for mode in ("debug", "release"):
    for ext in ("exe", "pck"):
        files.add(Path("enhanced/demo/build") / f"room-{mode}.{ext}")
files.add(Path("enhanced/demo/build/.gdignore"))
with ZipFile(args.archive, "w", ZIP_DEFLATED, compresslevel=5) as archive:
    for name in sorted(files):
        archive.write(root / name, name.as_posix())
    archive.writestr("Open-Editor.cmd", '@echo off\r\nstart "" "%~dp0bin\\godot.windows.editor.x86_64.exe" --editor --path "%~dp0enhanced\\demo"\r\n')
    archive.writestr("Run-Demo.cmd", '@echo off\r\nstart "" "%~dp0enhanced\\demo\\build\\room-release.exe"\r\n')
with ZipFile(args.archive) as archive:
    invalid = archive.testzip()
    if invalid is not None:
        raise RuntimeError(f"Archive CRC failed for {invalid}")
