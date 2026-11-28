"""Build, process assets, and launch the grey room with the O3DE 26.10 SDK."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", type=Path, required=True, help="SDK directory containing engine.json")
    parser.add_argument("--prepare", action="store_true", help="Build and process assets, then exit")
    parser.add_argument("--launch-only", action="store_true", help="Use the existing build and asset cache")
    args = parser.parse_args()
    if args.prepare and args.launch_only:
        parser.error("choose one operation")
    root = Path(__file__).resolve().parents[1]
    engine = args.engine.resolve()
    manifest = engine / "engine.json"
    if not manifest.is_file():
        parser.error(f"missing SDK manifest at {manifest}")
    project = json.loads((root / "project.json").read_text())["project_name"]
    platform = {"win32": "Windows", "linux": "Linux"}.get(sys.platform)
    if not platform:
        parser.error("use the Windows or Linux x86-64 SDK")
    exe = ".exe" if platform == "Windows" else ""
    build = root / "build" / platform.lower()
    tools = engine / "bin" / platform / "profile" / "Default"
    launcher = project + ".GameLauncher"
    def run(command):
        print("+", subprocess.list2cmdline([str(arg) for arg in command]), flush=True)
        subprocess.run(command, cwd=root, check=True)
    if not args.launch_only:
        if not shutil.which("cmake") or not shutil.which("ninja"):
            parser.error("add CMake and Ninja to PATH")
        run(["cmake", "-S", root, "-B", build, "-G", "Ninja Multi-Config",
             "-DCMAKE_MODULE_PATH=" + (engine / "cmake").as_posix()])
        run(["cmake", "--build", build, "--config", "profile", "--target", launcher])
        run([tools / ("AssetProcessorBatch" + exe), "--project-path=" + str(root),
             "--engine-path=" + str(engine), "--platforms=" + ("pc" if exe else "linux")])
    if not args.prepare:
        executable = build / "bin" / "profile" / ("O3DE.GameLauncher" + exe)
        if not executable.is_file():
            parser.error(f"missing script-only launcher at {executable}")
        run([executable, "--project-path=" + str(root), "--engine-path=" + str(engine), "-rhi=vulkan"])


if __name__ == "__main__":
    main()
