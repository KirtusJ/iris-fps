"""Assemble the Windows profile launcher and its processed assets for offline play."""
import argparse
import json
from pathlib import Path
import shutil


def configure_portable_storage(bootstrap):
    """Use the cross-platform file reader for loose assets on fixed and removable disks."""
    settings = json.loads(bootstrap.read_bytes())
    streamer = settings["Amazon"]["AzCore"]["Streamer"]
    streamer["UseAllHardware"] = True
    for profile in streamer["Profiles"].values():
        profile["Stack"]["Drive"] = {"$type": "AZ::IO::StorageDriveConfig", "MaxFileHandles": 64}
    bootstrap.write_text(json.dumps(settings, separators=(",", ":")), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True, help="a new, empty package path")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    binaries = root / "build/windows/bin/profile"
    cache = root / "Cache/pc"
    if not (binaries / "O3DE.GameLauncher.exe").is_file() or not (cache / "assetcatalog.xml").is_file():
        parser.error("prepare the Windows build and asset cache first")
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    ignore = shutil.ignore_patterns("*.pdb", "*.lib", "*.exp", "*.ilk", "*.lock", "*.ServerLauncher.exe",
                                    "*.HeadlessServerLauncher.exe", "*.UnifiedLauncher.exe")
    shutil.copytree(binaries, output, dirs_exist_ok=True, ignore=ignore)
    shutil.copytree(cache, output / "Cache/pc")
    filetags = output / "Assets/Engine"
    filetags.mkdir(parents=True, exist_ok=True)
    shutil.copy2(cache / "exclude.filetag", filetags)
    configure_portable_storage(output / "Cache/pc/bootstrap.client.profile.setreg")
    shutil.copytree(root / "Registry", output / "Registry", dirs_exist_ok=True)
    patch = args.engine / "scripts/o3de/ExportScripts/IgnoreAssetProcessor.profile.setregpatch"
    shutil.copy2(patch, output / "Registry")
    project = json.loads((root / "project.json").read_text())
    (output / "project.json").write_text(json.dumps({k: project[k] for k in ("project_name", "display_name")}))
    for notice in ("NOTICES.txt", "LICENSE.txt", "SPDX-License.json"):
        shutil.copy2(args.engine / notice, output)
    shutil.copytree(root / "ThirdParty", output / "ThirdParty", dirs_exist_ok=True)
    shutil.copy2(root / "README.md", output)


if __name__ == "__main__":
    main()
