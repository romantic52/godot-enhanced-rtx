"""Capture per-process CPU usage, adapter telemetry and optional PresentMon ETW data."""
import argparse
import csv
import ctypes
from ctypes import wintypes
import os
from pathlib import Path
import subprocess
import time

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("executable", type=Path, help="Exported Windows game executable")
parser.add_argument("results", type=Path)
parser.add_argument("--mode", choices=("native", "dlss", "pt", "rr"), default="native")
parser.add_argument("--scene", choices=("room", "stress"), default="room")
parser.add_argument("--fg", action="store_true")
parser.add_argument("--presentmon", type=Path)
args = parser.parse_args()
args.results.mkdir(parents=True, exist_ok=True)
exe = args.executable.resolve()
prefix = args.results.resolve() / ((f"timing-{args.mode}" if args.scene == "room" else f"timing-{args.scene}-{args.mode}") + ("-x2" if args.fg else ""))
monitor = None
kernel = ctypes.WinDLL("kernel32", use_last_error=True)
kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
kernel.OpenProcess.restype = wintypes.HANDLE
kernel.GetProcessTimes.argtypes = [wintypes.HANDLE] + [ctypes.POINTER(wintypes.FILETIME)] * 4
kernel.CloseHandle.argtypes = [wintypes.HANDLE]


def cpu_seconds(handle):
    values = [wintypes.FILETIME() for _ in range(4)]
    if not kernel.GetProcessTimes(handle, *(ctypes.byref(v) for v in values)):
        raise ctypes.WinError(ctypes.get_last_error())
    return sum((v.dwHighDateTime << 32) + v.dwLowDateTime for v in values[2:]) * 1e-7


with prefix.with_suffix(".stdout").open("w") as log, prefix.with_suffix(".etw.log").open("w") as etw:
    if args.presentmon:
        monitor = subprocess.Popen([args.presentmon.resolve(), "--process_name", exe.name,
                                    "--session_name", f"EnhancedRTX-{os.getpid()}", "--no_console_stats",
                                    "--timed", "90", "--terminate_after_timed", "--terminate_on_proc_exit",
                                    "--output_file", str(prefix) + "-present.csv"], stdout=etw, stderr=etw)
    game = subprocess.Popen([exe, "--log-file", prefix.with_suffix(".log"), "--", "--demo=" + args.scene, "--measure", "--" + args.mode, *(["--fg"] if args.fg else [])],
                            stdout=log, stderr=log)
    handle = kernel.OpenProcess(0x1000, False, game.pid)
    try:
        if not handle:
            raise ctypes.WinError(ctypes.get_last_error())
        start = previous = time.monotonic()
        last_cpu = cpu_seconds(handle)
        with prefix.with_suffix(".csv").open("w", newline="") as out:
            writer = csv.writer(out)
            writer.writerow(["elapsed_s", "game_cpu_percent_all_cores", "adapter_gpu_percent", "adapter_vram_MiB"])
            while game.poll() is None:
                gpu = subprocess.check_output(["nvidia-smi", "-i", "0", "--query-gpu=utilization.gpu,memory.used",
                                               "--format=csv,noheader,nounits"], text=True).strip().split(",")
                now, cpu = time.monotonic(), cpu_seconds(handle)
                writer.writerow([now-start, 100*(cpu-last_cpu)/(now-previous)/os.cpu_count(), *gpu])
                last_cpu, previous = cpu, now
                if now-start > 120:
                    raise TimeoutError("Game exceeded measurement deadline")
                time.sleep(0.5)
        if game.returncode or "render_measure=" not in prefix.with_suffix(".log").read_text(encoding="utf-8"):
            raise RuntimeError("Game did not complete the measurement window")
    finally:
        if handle:
            kernel.CloseHandle(handle)
        if game.poll() is None:
            game.kill()
            game.wait()
        if monitor:
            try:
                monitor.wait(timeout=8)
            except subprocess.TimeoutExpired:
                monitor.terminate()
                monitor.wait()
