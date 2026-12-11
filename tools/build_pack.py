"""Package this script-only mod with the game's Godot pack builder."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
MOD_ID = "vr_interaction_fixes"
PACKER = "tools/modding/build_mod.gd"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game-source", type=Path, required=True)
    parser.add_argument("--godot", type=Path, required=True, help="Path to the 0.3.3.5 Linux release engine")
    parser.add_argument("--out", type=Path, default=ROOT / "dist" / (MOD_ID + ".pck"))
    args = parser.parse_args()
    game = args.game_source.resolve()
    engine = args.godot.resolve()
    mod = ROOT / "mods" / MOD_ID
    meta = json.loads((mod / "mod.json").read_text())
    output = args.out.resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as folder:
        stage = Path(folder)
        # An export executable opens its adjacent game pack even with --path.
        binary = stage / "godot"
        shutil.copy2(engine, binary)
        if subprocess.check_output([binary, "--version"], text=True).strip() != "4.5.stable.he1.876b29033":
            parser.error("Use the Godot engine from the 0.3.3.5 Linux release")
        (stage / "project.godot").write_text(
            'config_version=5\n[application]\nconfig/name="Mod packager"\n'
            f'config/version="{meta["game_version"]}"\n'
        )
        # This script-only packing project registers no global Godot classes.
        (stage / ".godot").mkdir()
        (stage / ".godot/global_script_class_cache.cfg").write_text("list=Array[Dictionary]([])\n")
        for name in ("tools", "world"):
            (stage / name).symlink_to(game / name, target_is_directory=True)
        (stage / "mods").mkdir()
        shutil.copytree(mod, stage / "mods" / MOD_ID)
        candidate = stage / output.name
        subprocess.run([binary, "--headless", "--xr-mode", "off", "--path", stage,
                        "--script", "res://" + PACKER, "--", MOD_ID, "--out", candidate],
                       cwd=stage, env={**os.environ, "XDG_DATA_HOME": str(stage / "data")}, check=True)
        candidate.replace(output)
    print(output)


if __name__ == "__main__":
    main()
