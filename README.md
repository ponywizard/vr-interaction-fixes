# VR Interaction Fixes

Room-scale VR fixes for Home: Equestria 0.3.3.5-maredev. Install this pack on its own to keep the game's wrist menus and map binding.

- Settings, Saved games and the title's Load game page use a wider surface. Controller hits line up with the displayed controls. The right stick scrolls the list you point at in Settings and Saved games.
- Continue in Settings and Close in Saved games dismiss the pointer on trigger release. Settings fields accept controller or physical keyboard input, and the save rename field keeps focus while you edit.
- In Ponyville Overhaul, the Town Hall chest panel opens clear of the lid. Its two lists fit on the panel and scroll under the right-hand pointer. Releasing the trigger on Close dismisses the ray and dot.
- Grip prompts, including the reminder to put down a pony, disappear while you walk with the stick. They return about a fifth of a second after you stop. You can still use the controls while moving. Outlines and separate actions such as Sit stay visible.
- With the physical briefcase open, the free hand can grip a nearby item or buy it at the displayed price. Drop it over the tray or a compatible slot to store it.
- Bring a free hand near a pony’s chest until **Grip + trigger · Pick up** appears. Where a foreleg overlaps the chest, the hint shows which contact is closer. Squeeze both controls at the chest for an upright carry and release to put the pony down. A controller within 35 cm of a chest grip can take it when the physics hand stops on the pony, provided the two hand positions are within 75 cm and the path is clear of other obstacles. The pose follows the hand and travels with the rig while walking or turning. With **VR Action Wheel** installed, its Ponies menu also offers pickup, bridal carry and put-down. In a cradle, the free hand can support the pose. The game's adult and relationship checks apply to its kiss interaction.

## Install or upgrade

1. Download **vr_interaction_fixes.pck** from the [latest fixes release](https://github.com/ponywizard/vr-interaction-fixes/releases/latest).
2. In the game, open **Settings → Mods → Open mods folder** and put the pack there.
3. Restart the game. Bring a free hand near a pony’s chest to see the pickup hint.

The fixes work on their own. For carry commands on the Ponies menu, install [VR Action Wheel](https://github.com/ponywizard/vr-action-wheel/releases/latest) alongside them. If you use the old combined 0.4.0 playtest pack, remove it or replace it with Action Wheel 0.5.1 or newer.

## Build and check

The 0.1.0 sources extract the interaction scripts from the combined wheel at game commit `ceeeb442`. The menu extensions adapt Overhaul's typing and close-button fixes, including `f161fba1`, for the stock game. Version 0.1.1 includes Overhaul’s tracked-hand chest pickup and prompts, traced to game commit `481109e6`. The mod uses the game's entry hooks and script extensions and ships its own resources.

Run from this repository with the matching game source checkout and Linux export selected in your shell.

```sh
python3 tools/build_pack.py --game-source "$GAME_SOURCE" --godot "$GAME_EXPORT/HomeEquestria.x86_64"
python3 tools/check_pack.py "$GAME_EXPORT" --worlds
python3 tools/check_pack.py "$GAME_EXPORT" --companion "$WHEEL_PACK" --worlds
```

The pack and check logs are written into the local dist directory. Each check run uses an isolated profile. Use `--load-only` in place of `--worlds` to check package loading. The world checks create a save, resume it, disable this mod, and resume it again.

For headset testing, use the stock wrist gestures and map binding with the fixes pack alone. Aim and release on Continue and on the save browser's Close button, then reopen both panels and check the ray follows the controller. Repeat the Close and reopen check at the Town Hall chest. Walk with a pony and check that the release hint disappears, then stop and check that it returns. Edit a field, buy an item beside the open case, and try a physical carry. With the wheel also enabled, check both carry poses while moving and looking around. The old 0.4.0 playtest recorded an intermittent palm-placement failure at variable frame rate; recheck both palms under normal headset timing.
