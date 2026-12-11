"""Run this mod's checks in a temporary user profile against a Linux export."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
MOD_ID = "vr_interaction_fixes"
COMPANION = "vr_action_wheel"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("release", type=Path, help="Directory containing HomeEquestria.x86_64")
    parser.add_argument("--pack", type=Path, default=ROOT / "dist" / (MOD_ID + ".pck"))
    parser.add_argument("--companion", type=Path, help="Add the other VR mod for a combined check")
    parser.add_argument("--dj", type=Path, help="Add the optional Vinyl Party provider")
    parser.add_argument("--load-only", action="store_true", help="Only check the mounted packs and their scripts")
    parser.add_argument("--worlds", action="store_true", help="Also create a world, resume it, then resume with this mod off")
    parser.add_argument("--log-dir", type=Path, help="Override the output directory for logs")
    args = parser.parse_args()
    if args.load_only and args.worlds:
        parser.error("--load-only and --worlds select different checks")
    release = args.release.resolve()
    packs = {MOD_ID: args.pack}
    if args.companion:
        packs[COMPANION] = args.companion
    if args.dj:
        packs["vinyl_party"] = args.dj
    label = "-with-".join(packs)
    logs = args.log_dir or ROOT / "dist" / "checks" / release.name / label
    logs.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="vr-mod-check-") as tmp:
        user = Path(tmp) / "home-equestria-public"
        mods = user / "mods"
        mods.mkdir(parents=True)
        for mod_id, pack in packs.items():
            shutil.copyfile(pack, mods / (mod_id + ".pck"))
        (user / "settings.cfg").write_text(
            "[setup]\ncompleted=true\nquality_asked=true\n[updates]\ncheck=false\n[debug]\nunlocked=true\n")
        env = {k: v for k, v in os.environ.items() if not k.startswith(("EQ_", "EQUESTRIA_"))}
        env.update(XDG_DATA_HOME=tmp, EQ_CONTEXT_ROOT="user://worlds", HOME_EQ_REQUIRE_VR="0")
        flags = ["--" + mod_id for mod_id in packs]
        runs = [("load", "load", [])]
        if not args.load_only:
            runs += [(p.stem, p.stem, []) for p in sorted((ROOT / "tests").glob("test_*.gd"))]
        if args.worlds:
            runs += [("fresh", "test_interactions", ["--world"]), ("resume", "test_interactions", ["--world", "--resume"]),
                     ("off-resume", "test_interactions", ["--world", "--resume", "--disabled"])]
        for name, script, extra in runs:
            if "--disabled" in extra:
                (mods / "mods.cfg").write_text(f'[mods]\ndisabled=PackedStringArray("{MOD_ID}.pck")\n')
            command = [release / "HomeEquestria.x86_64", "--headless", "--xr-mode", "off",
                       "--audio-driver", "Dummy", "--path", release, "--script", ROOT / "tests" / (script + ".gd"),
                       "--", "--no-ai", *flags, *extra]
            log = logs / (name + ".log")
            with log.open("w") as handle:
                run = subprocess.run(command, cwd=release, env=env, stdout=handle, stderr=subprocess.STDOUT, timeout=300)
            output = log.read_text(errors="replace")
            summaries = [line for line in output.splitlines() if "_DONE checks=" in line]
            print(name, ", ".join(summaries) or "no summary", log, flush=True)
            if run.returncode or "SCRIPT ERROR" in output or not summaries or not all(
                line.endswith("failures=0") for line in summaries
            ):
                return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
