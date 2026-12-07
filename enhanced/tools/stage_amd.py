"""Install the two pinned AMD Vulkan runtime libraries and their distribution notices."""
import argparse
import hashlib
from pathlib import Path
import shutil

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("sdk", type=Path, help="FSR SDK v2.4.0 checkout")
parser.add_argument("destination", type=Path)
args = parser.parse_args()
files = {
    "amd_fidelityfx_framegeneration_vk.dll": "d002dabff8c5e71eaa715fc99438cd4dc81230262a7897b16bc402efec3498b4",
    "amd_fidelityfx_loader_vk.dll": "38a56a01fb3565c0757d9f5c1e4e69de4b65e5f2e5769b323b200dc1f142bab9",
}
binaries = args.sdk / "Kits/FidelityFX/signedbin"
for name, digest in files.items():
    with (binaries / name).open("rb") as source:
        if hashlib.file_digest(source, "sha256").hexdigest() != digest:
            parser.error(f"Unexpected digest for {name}")
args.destination.mkdir(parents=True, exist_ok=True)
for name in files:
    shutil.copyfile(binaries / name, args.destination / name)
shutil.copyfile(args.sdk / "docs/license.md", args.destination / "AMD-FSR-LICENSE.md")
shutil.copyfile(args.sdk / "3rdpartynotice.md", args.destination / "AMD-FSR-THIRD-PARTY.md")
