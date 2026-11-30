"""Prepare a disposable O3DE project and verify airborne motion from its game log."""
import argparse
import math
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
TRIALS = ("straight", "look_held", "look_release", "steer", "brake", "ground_after")


def prepare(destination, expedition=False, hops=False, strafes=False, damage=False, pin=False):
    destination = destination.resolve()
    if destination.exists():
        raise ValueError(f"choose a new directory for the test project: {destination}")
    files = subprocess.check_output(["git", "-c", "safe.directory=" + ROOT.as_posix(), "ls-files", "-z"], cwd=ROOT)
    if not files:
        raise ValueError("prepare the scene test from a Git checkout")
    destination.mkdir(parents=True)
    for name in files.decode().split("\0"):
        if name:
            target = destination / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / name, target)
    level, module, export, probe_name = (
        ("weir", "weir", "Weir", "weir_scene.test") if expedition else
        ("spillway", "walk", "Walk", "air_scene_probe.test")
    )
    if hops:
        level, module, export, probe_name = "weir", "walk", "Walk", "hop_scene.test"
    if strafes:
        level, module, export, probe_name = "weir", "walk", "Walk", "strafe_scene.test"
    if damage:
        level, module, export, probe_name = "weir", "weir", "Weir", "weir_damage.test"
    if pin:
        level, module, export, probe_name = "weir", "weir", "Weir", "weir_pin.test"
    (destination / "autoexec.cfg").write_text(f"LoadLevel {level}\n", encoding="utf-8")
    script = destination / "Scripts" / (module + ".lua")
    source = script.read_text(encoding="utf-8").rstrip()
    end = "return " + export
    if not source.endswith(end):
        raise ValueError(f"{module} must export {export}")
    probe = (ROOT / "tools" / probe_name).read_text(encoding="utf-8")
    script.write_text(source.removesuffix(end) + probe + "\n" + end + "\n", encoding="utf-8")
    print(f"Test project ready in {destination}")


def velocity(rows, start, end, heading):
    # Fixed-step PhysX positions can repeat across render ticks. Fit displacement
    # over the whole interval instead of dividing one frame by its duration.
    points = [r for r in rows if start <= r[0] <= end]
    if len(points) < 3 or points[-1][0] - points[0][0] < 0.10:
        raise ValueError(f"too few physics samples between {start} and {end} seconds")
    center = sum(r[0] for r in points) / len(points)
    variance = sum((r[0] - center) ** 2 for r in points)
    vx, vy, vz = [sum((r[0] - center) * r[i] for r in points) / variance for i in (2, 3, 4)]
    hx, hy = heading
    return (vx * hx + vy * hy, -vx * hy + vy * hx, vz)


def check(log):
    text = log.read_text(encoding="utf-8", errors="replace")
    if "IRIS_MOTION_DONE" not in text or "root spawnable" not in text:
        raise ValueError("the game log contains no completed scene test")
    trials = {name: {"flight": [], "land": []} for name in TRIALS}
    for line in text.splitlines():
        if "IRIS_SAMPLE," in line:
            name, phase, *fields = line.split("IRIS_SAMPLE,", 1)[1].split(",")
            if phase in ("flight", "land"):
                trials[name][phase].append(tuple(float(v) for v in fields))

    for name, phases in trials.items():
        flight = phases["flight"]
        air = [r for r in flight if r[5] == 0]
        land = [r for r in phases["land"] if r[5] == 1]
        if not air or not land or max(r[4] for r in air) - flight[0][4] < 0.65:
            raise ValueError(f"{name}: a jump and landing were not observed")
        hx, hy = flight[0][6:8]
        length = math.hypot(hx, hy)
        heading = hx / length, hy / length
        cx, cy = air[-1][6:8]
        if name != "straight" and abs((cx * heading[0] + cy * heading[1]) / math.hypot(cx, cy)) > 0.13:
            raise ValueError(f"{name}: the camera did not turn through a quarter turn")
        late = velocity(air, 0.62, 0.82, heading)
        if name == "steer":
            mid = velocity(air, 0.35, 0.56, heading)
            passed = 0.15 < mid[1] < 2 and 2.5 < mid[0] < 4.9 and late[1] > mid[1] + 0.8 and late[0] < mid[0] - 0.8
        elif name == "brake":
            mid = velocity(air, 0.35, 0.56, heading)
            passed = 0.5 < mid[0] < 4.3 and math.hypot(*late[:2]) < 0.08 and late[2] < -0.5
        else:
            passed = 4.4 < late[0] < 5.6 and abs(late[1]) < 0.35
        if name == "ground_after":
            ground = velocity(land, 0.04, 0.22, heading)
            passed = passed and 4.2 < ground[1] < 5.8 and abs(ground[0]) < 0.4
        if not passed:
            raise ValueError(f"{name}: unexpected trajectory, late velocity {late}")
        print(f"{name:12s}  launch {late[0]:6.2f}  left {late[1]:6.2f}  vertical {late[2]:6.2f} m/s")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    prep = commands.add_parser("prepare")
    prep.add_argument("destination", type=Path)
    trial = prep.add_mutually_exclusive_group()
    trial.add_argument("--expedition", action="store_true")
    trial.add_argument("--hops", action="store_true")
    trial.add_argument("--strafes", action="store_true")
    trial.add_argument("--pin", action="store_true", help="exercise pin flight and switching in Weir")
    trial.add_argument("--damage", action="store_true")
    commands.add_parser("check").add_argument("log", type=Path)
    args = parser.parse_args()
    if args.command == "prepare":
        prepare(args.destination, args.expedition, args.hops, args.strafes, args.damage, args.pin)
    else:
        check(args.log)
