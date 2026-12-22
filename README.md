# Sisters Royale FPS Fix 2.0

Play Sisters Royale: Five Sisters Under Fire (Steam) at any frame rate with the game running at its intended speed. It works on Windows 10/11 and on Linux through Proton, including Steam Deck and Bazzite.

## What it fixes

- **Frame rate cap removed**: choose any limit, or none.
- **Player movement**: identical speed to 60 fps at any frame rate (144, 240, 360, 500+).
- **Bullets**: fixes the timestop bug that made most bullets crawl above 60 fps. The game code is checked at startup, so if a future game update fixes it, the plugin stays out of the way.
- **Frame limiter**: high-precision limiter for smooth frame pacing, with optional VSync.
- **In-game menu**: change everything without leaving the game.

## Install

### Windows
1. Download `SistersRoyaleFPSFix-Setup.exe` and run it.
2. Pick your frame rate (the default matches your monitor) and click **Install**.

The installer finds the game in your Steam libraries and includes BepInEx 5, so there's nothing else to download. Since it isn't signed, Windows SmartScreen may warn you: click *More info → Run anyway*.

### Windows, script version (if you'd rather read what runs)
Download `SistersRoyaleFPSFix-Setup.ps1`, right-click it > **Run with PowerShell**. It downloads BepInEx from its official GitHub and the plugin from this repo's release, checks both against SHA256 checksums written in the script, then installs. Put the files next to the script to install offline.

### Linux / Steam Deck / Bazzite (Proton)
1. Download `SistersRoyaleFPSFix-Setup.sh`.
2. Run it in a terminal: `bash SistersRoyaleFPSFix-Setup.sh` (on Steam Deck, do this from Desktop Mode).
3. Pick your frame rate in the dialog.

The Proton DLL override is set up automatically, so you don't need to add launch options. If the game has never been launched, the installer will ask you to start it once and then run the installer again.

To update or change settings later, run the installer again. To remove the fix, run the installer and choose **Uninstall**; it offers to remove BepInEx too if no other mods are installed.

## In game

| Key | Action |
|-----|--------|
| **F9** | Settings menu: frame limit, VSync, FPS counter, fix toggles |
| **F10** | Cycle the frame limit: Auto → 60 → 120 → 144 → 165 → 240 → 360 → Unlimited |
| **F8** | Show or hide the FPS counter |

**Auto** means your monitor's refresh rate. With G-Sync or FreeSync, keep VSync off and use Auto.

You can rebind the keys in `BepInEx/config/yuuta.sistersroyale.truefpsfix.cfg`.

## Notes

- **Upgrading:** installing over 1.x removes the old plugin automatically, whatever its file name.
- **Input:** player movement is sampled every rendered frame, so at 240 fps direction changes are finer-grained than at 60. Distance per second is identical. This is the usual trade-off in high-FPS fixes.
- **Below 60 fps:** the game slows down, the same as the original.
- **Logs:** if something goes wrong, send `BepInEx/LogOutput.log` from the game folder. The first line from this plugin lists which fixes are active.

## Manual install (advanced)

1. Extract BepInEx 5 **x86** (5.4.23.5 or newer, [releases](https://github.com/BepInEx/BepInEx/releases)) into the game folder.
2. Copy `SistersRoyaleFpsFix.dll` to `BepInEx/plugins/`.
3. On Linux, add this launch option: `WINEDLLOVERRIDES="winhttp=n,b" %command%`.

## Credits

This is a community fix. Version 1.x was tested through a full playthrough on Windows 11 and Linux (Proton 11). It's a niche game in a niche genre, so if you play it, feedback is very welcome.

BepInEx is bundled under the LGPL-2.1 license (https://github.com/BepInEx/BepInEx).
