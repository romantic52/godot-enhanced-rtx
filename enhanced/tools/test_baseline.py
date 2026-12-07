"""Run baseline GPU smoke tests; preserve console output and captures in the results directory."""
import argparse
from pathlib import Path
import shutil
import subprocess
import sys
import time

root = Path(__file__).resolve().parents[2]
project = root / "enhanced/demo"
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("results", type=Path)
parser.add_argument("--exports", action="store_true")
parser.add_argument("--runtime-archive", type=Path)
parser.add_argument("--amd-sdk", type=Path)
args = parser.parse_args()
results = args.results.resolve()
results.mkdir(parents=True, exist_ok=True)
editor = root / "bin/godot.windows.editor.x86_64.exe"


def run(label, exe, options, capture=False):
    logfile = results / (label + ".log")
    start = time.perf_counter()
    with logfile.open("w", encoding="utf-8") as log:
        proc = subprocess.run([exe, "--log-file", logfile.with_suffix(".engine.log"), *options],
                              stdout=log, stderr=subprocess.STDOUT, timeout=300)
    content = logfile.read_text(encoding="utf-8", errors="replace")
    engine_log = logfile.with_suffix(".engine.log")
    if engine_log.exists():
        content += engine_log.read_text(encoding="utf-8", errors="replace")
    if proc.returncode or "SCRIPT ERROR:" in content or "ERROR:" in content:
        raise RuntimeError(f"{label} failed, see {logfile}")
    if capture:
        lines = [line for line in content.splitlines() if line.startswith("capture=") and line.endswith(" result=0")]
        if not lines:
            raise RuntimeError(f"{label} did not confirm a rendered capture")
        image = Path(lines[-1].removeprefix("capture=").removesuffix(" result=0"))
        shutil.copyfile(image, results / (label + ".png"))
    print(f"{label} passed in {time.perf_counter()-start:.1f}s", flush=True)


if args.exports:
    output = project / "build"
    output.mkdir(exist_ok=True)
    (output / ".gdignore").touch()
    if args.amd_sdk:
        subprocess.run([sys.executable, root / "enhanced/tools/stage_amd.py", args.amd_sdk, output], check=True)
    if args.runtime_archive:
        subprocess.run([sys.executable, root / "enhanced/tools/stage_streamline.py",
                        args.runtime_archive, output], check=True)
    for variant in ["debug", "release"]:
        exe = output / f"room-{variant}.exe"
        run("export-" + variant, editor, ["--headless", "--path", project, "--export-" + variant, "Windows Desktop", exe])
        run("game-" + variant, exe, ["--", "--capture"], capture=True)
else:
    run("import", editor, ["--editor", "--path", project, "--import"])
    run("editor", editor, ["--editor", "--path", project, "--rendering-driver", "vulkan", "--quit-after", "60"])
    for mode in ["native", "dlss", "pt", "rr"]:
        run(mode, editor, ["--gpu-profile", "--path", project, "--rendering-driver", "vulkan", "--", "--capture", "--" + mode], capture=True)
