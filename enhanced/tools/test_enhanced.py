"""Run functional regressions through a Windows export; verify its own assertions and engine diagnostics."""
import argparse
from pathlib import Path
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("game", type=Path)
parser.add_argument("results", type=Path)
args = parser.parse_args()
args.results.mkdir(parents=True, exist_ok=True)
cases = [
    ("graphics", "room", ["--graphics-test"], "persistence_menu_pass=true"),
    ("comparison", "comparison", [], "Adapter="),
    ("generation", "generation", [], "FSR off generated=0"),
    ("native-x2", "room", ["--fg-test"], "FSR off generated=0"),
    ("dlss-x2", "room", ["--fg-test", "--dlss"], "FSR off generated=0"),
    ("rr-x2", "room", ["--fg-test", "--rr"], "FSR off generated=0"),
    ("wardrobe", "wardrobe", ["--wardrobe-test"], "wardrobe style=8"),
    ("layers", "layers", ["--cloth-test"], "peers=1"),
    ("tears", "tears", ["--cloth-test"], "damaged_after="),
    ("stress", "stress", ["--cloth-test"], "damaged_after="),
    ("cloth-pt", "layers", ["--cloth-test", "--pt"], "RT garment active=true"),
]
failures = []
for name, scene, options, marker in cases:
    log = (args.results / (name + ".engine.log")).resolve()
    extra = ["--verbose", "--gpu-profile"] if name in ("rr-x2", "cloth-pt") else []
    if name == "comparison":
        extra += ["--quit-after", "100"]
    with log.with_suffix(".stdout").open("wb") as stream:
        result = subprocess.run([args.game.resolve(), "--log-file", log, *extra,
                                 "--", "--demo=" + scene, *options], stdout=stream, stderr=stream, timeout=180)
    content = log.read_text(encoding="utf-8", errors="replace")
    if result.returncode or marker not in content or "ERROR:" in content or "Dumped failed shader" in content:
        failures.append(f"{name} returned {result.returncode}. Inspect {log}")
        continue
    print(f"{name} passed", flush=True)

if failures:
    raise RuntimeError("\n".join(failures))
