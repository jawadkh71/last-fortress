# Last Fortress

Last Fortress is a portrait fortress-defense roguelite made with Godot. Defend the keep, upgrade weapon mounts, defeat siege bosses, and use rewards to improve later runs. Campaign regions unlock Endless mode; Headquarters also offers training, collection, and a seeded Daily Challenge.

## Run locally

1. Install standard Godot 4.7.2 (Compatibility renderer supported).
2. Import this checkout's project.godot in Godot.
3. Let resources import, then press F5. No services, accounts, keys, or mobile SDK are needed for desktop play.

Click or tap to play. Esc or P pauses or resumes combat. The player's local profile is stored separately from the earlier working build under Last Fortress Open Source.

## Test

With the matching Godot console executable on PATH (substitute its path if needed):

    godot --headless --editor --import --quit
    godot --headless --quit-after 240 -- --silent
    godot --headless --script res://game/qa/verify.gd
    godot --headless --script res://game/qa/stage_two_verify.gd
    godot --headless --script res://game/qa/stage_five_verify.gd

The headless suites use local QA save slots. This source snapshot was checked on Windows using Godot 4.7.2: clean import, silent headless startup, and 78 base, 415 Stage 2, and 410 Stage 5 checks passed. This does not verify physical-mobile performance or interactive audio. Generated imports and optional diagnostic output are not versioned. Android export and release signing are not included.

## License

Original source code: MIT, see LICENSE. Game assets are not covered by the code license. Third-party font licenses are preserved next to the fonts; see ASSET-LICENSES.md. Godot itself is not bundled.