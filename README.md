# mac-screenshot-touchbar

Stop screenshots from piling up on the Desktop, and take them with one tap on the
Touch Bar instead of `Cmd+Shift+4`.

![Demo](assets/touchbar-screenshot.gif)

Two changes, both reversible:

- Screenshots save to `~/Pictures/Screenshots` instead of `~/Desktop`.
- A camera button is added to the Touch Bar control strip.

macOS has no checkbox for either. The save location is a hidden `defaults` key,
and the Touch Bar control strip can only be edited by dragging icons in System
Settings. Worse, writing the control strip preference by hand usually wipes every
other button, because the whole list gets replaced. This script reads your current
buttons first, then appends the camera button, so nothing else moves.

## Requirements

- macOS 10.12.2 or later
- Touch Bar is optional. Without it, only the save location changes.

## Install

```sh
git clone https://github.com/mteguhfh/mac-screenshot-touchbar.git
cd mac-screenshot-touchbar
chmod +x install.sh uninstall.sh
./install.sh
```

Use a different folder:

```sh
./install.sh ~/Documents/Screenshots
```

The folder is created if missing. Run it again any time; it is idempotent and
never adds the camera button twice.

## What it does

| Step | Command | Effect |
| --- | --- | --- |
| 1 | `defaults write com.apple.screencapture location <folder>` | new screenshots land in that folder |
| 2 | `killall SystemUIServer` | makes the capture agent pick up the new path |
| 3 | `defaults export com.apple.controlstrip` + `PlistBuddy` | reads your existing control strip buttons |
| 4 | `defaults write com.apple.controlstrip MiniCustomized -array ...` | appends `com.apple.system.screencapture`, keeps the rest |
| 5 | `killall ControlStrip` | reloads the Touch Bar |

If the control strip was never customized, the script seeds the stock set
(brightness, volume, mute, Siri) before appending the camera button. Without that
step, `-array-add` on a missing key would leave you with one lonely button.

It skips step 3 to 5 when `ioreg` shows no `AppleMultitouchDevice`, so desktop Macs
and non-Touch Bar MacBooks are safe.

## Usage

Tap the camera icon, then drag the area to capture. Press `Esc` to cancel. Files
are named `Screenshot 2026-11-29 at 01.33.20.png` and go straight to your chosen
folder.

`Cmd+Shift+3`, `Cmd+Shift+4` and `Cmd+Shift+5` keep working. The script adds a
shortcut, it does not replace one.

## Uninstall

```sh
./uninstall.sh                  # remove the camera button
./uninstall.sh --reset-location # also send screenshots back to ~/Desktop
```

The camera button is removed from the list and every other button is left alone.
If the list ends up empty, the preference key is deleted and macOS falls back to
its defaults.

## Notes

- Do not run with `sudo`. The control strip preference is per user, and `sudo`
  writes into root's preference domain where the Touch Bar never reads it.
- Existing screenshots are not moved. Move them yourself if you want a clean
  Desktop:
  ```sh
  mv ~/Desktop/Screenshot*.png ~/Pictures/Screenshots/
  ```
- If your Mac had Siri on the control strip and you want it back, add it from
  System Settings > Keyboard > Touch Bar Settings > Customize Control Strip.
- The demo GIF is generated, not recorded: `python3 assets/make_gif.py` (needs
  Pillow). Edit the script if you want different colours or icons.

## Bahasa Indonesia

macOS tidak punya setelan untuk memindahkan folder screenshot atau menaruh tombol
screenshot di Touch Bar. Keduanya cuma bisa lewat `defaults` dan drag manual di
System Settings. Mengubah pref Touch Bar langsung biasanya menghapus tombol lain,
karena seluruh daftar ditimpa. Script ini membaca tombol yang ada dulu, baru
menambah tombol kamera di ujung kanan.

```sh
./install.sh
```

Selesai. Tap ikon kamera di Touch Bar, drag area, file masuk
`~/Pictures/Screenshots`. Balik ke kondisi awal: `./uninstall.sh`.

## License

MIT
