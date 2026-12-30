# Auto Clicker

Clicks wherever your mouse is, 8 times a second. Every 40 seconds it also holds S for a quarter of a second, then W for a quarter of a second.

**Download:** [Windows](https://github.com/PoggyBobby/auto-clicker/releases/latest/download/Auto-Clicker.exe) · [Mac](https://github.com/PoggyBobby/auto-clicker/releases/latest/download/Auto-Clicker-Mac.dmg)

## Using it

- Open it and you have 5 seconds to put your mouse where you want it.
- Press **Ctrl+Shift** (Control+Shift on a Mac) to pause for 30 seconds. Press it again to restart the 30 seconds.
- To quit, pause it, then use its icon: near the clock on Windows, in the menu bar on a Mac.

## Windows (64-bit)

It's one file with nothing to install: download it and double-click it. If you'd rather have a Start menu shortcut and an uninstaller, use the [installer](https://github.com/PoggyBobby/auto-clicker/releases/latest/download/Auto-Clicker-Windows-Setup.exe).

It isn't signed, so Windows may say "Windows protected your PC". Click **More info**, then **Run anyway**. If a game runs as administrator, run Auto Clicker as administrator too, or Windows blocks its input.

## Installing on a Mac (macOS 13 or later)

1. Open the DMG and drag Auto Clicker to Applications.
2. Open it. If macOS blocks it, go to System Settings > Privacy & Security and click **Open Anyway**.
3. Allow it to click. It starts 30 seconds later.
   - **macOS 27.3 or later:** System Settings > Privacy & Security > System & App Protection Override. Choose Auto Clicker and turn on **Control Your Entire Mac and All Apps**.
   - **Older macOS:** System Settings > Privacy & Security > Accessibility. Turn on Auto Clicker.

Some games don't allow auto clickers, so check the rules first.

## Changing the timing

The settings are at the top of `mac/main.swift` and `windows/main.c`. `mac/build.sh` builds the Mac version. GitHub builds and tests both, and pushing a tag like `v1.0.1` publishes them.
