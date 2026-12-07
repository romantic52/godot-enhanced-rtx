"""Stage the pinned NVIDIA production runtime beside the executable for local testing."""
import argparse
import hashlib
from pathlib import Path
from zipfile import ZipFile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("archive", type=Path)
parser.add_argument("destination", type=Path)
args = parser.parse_args()
with args.archive.open("rb") as source:
    digest = hashlib.file_digest(source, "sha256").hexdigest()
if digest != "b0cc810c86b0335d4fd76a02d35fff53e528d2fb66c29860565130f76c9383b0":
    parser.error("Expected the official streamline-sdk-v2.10.0.zip")

plugins = (
    "sl.interposer.dll", "sl.common.dll", "sl.dlss.dll", "nvngx_dlss.dll",
    "sl.dlss_d.dll", "nvngx_dlssd.dll", "sl.nis.dll", "sl.pcl.dll",
    "sl.reflex.dll", "NvLowLatencyVk.dll", "nis.license.txt",
    "reflex.license.txt", "nvngx_dlss.license.txt",
)
args.destination.mkdir(parents=True, exist_ok=True)
with ZipFile(args.archive) as sdk:
    for name in plugins:
        (args.destination / name).write_bytes(sdk.read("bin/x64/" + name))
    for name in ("license.txt", "3rd-party-licenses.md"):
        (args.destination / ("Streamline-" + name)).write_bytes(sdk.read(name))
