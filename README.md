# mac-screenshot-touchbar

Stop screenshots from piling up on the Desktop, and take them with one tap on the
Touch Bar instead of `Cmd+Shift+4`.

![Demo](assets/touchbar-screenshot.gif)

Three changes, all reversible:

- Screenshots save to `~/Pictures/Screenshots` instead of `~/Desktop`.
- A camera button appears at the right end of the Touch Bar control strip.
- Optional: every new screenshot is copied to the clipboard, so `Cmd+V` works
  right away without opening the folder.

macOS has no checkbox for either one. The save folder hides behind a `defaults`
key, and the control strip can only be edited by dragging icons in System
Settings. Writing that preference by hand normally wipes every other button,
because the whole list gets replaced. This script reads the current buttons first,
then appends the camera button, so nothing else moves.

## Requirements

- macOS 10.12.2 or later
- Touch Bar is optional. Without one, only the save folder changes.
- Command Line Tools are optional: with them the clipboard watcher reacts in a
  fraction of a second, without them the shell fallback takes over.

No admin password needed. No third party app.

## Install

With Homebrew:

```sh
brew install mteguhfh/tap/mac-screenshot-touchbar
mac-screenshot-touchbar install
```

From source:

```sh
git clone https://github.com/mteguhfh/mac-screenshot-touchbar.git
cd mac-screenshot-touchbar
./install.sh
```

Custom folder:

```sh
./install.sh ~/Documents/Screenshots
```

Add clipboard copy:

```sh
./install.sh --clipboard
```

The folder is created if missing. Running it again is safe: the camera button is
never added twice, and the rest of the control strip is left as it is.

## Using it

1. Tap the camera icon on the Touch Bar. It sits at the right end, next to Touch ID.
2. Drag the area you want. Press `Esc` to cancel.
3. The file lands in your folder, named like
   `Screenshot 2026-11-29 at 01.33.20.png`.

`Cmd+Shift+3`, `Cmd+Shift+4` and `Cmd+Shift+5` keep working exactly as before. This
script adds a shortcut, it does not replace one.

## Clipboard copy

macOS only fills the clipboard when you add `Ctrl` to the shortcut
(`Cmd+Ctrl+Shift+3`), and then nothing is saved to disk. `--clipboard` gives you
both: the file still lands in your folder, and the newest screenshot is already
waiting for `Cmd+V`.

```sh
./install.sh --clipboard
```

A small watcher sits on the folder and copies the newest image, typically a quarter
of a second after the capture finishes writing. Screen recordings (`.mov`) are
ignored.

The watcher is built once at install time with `swiftc`, which ships with the
Command Line Tools (Homebrew needs them anyway). Without a compiler the install
falls back to launchd folder events plus a shell helper: same result, a second or
two slower.

The agent lives in `~/Library/LaunchAgents/local.mac-screenshot-touchbar.clipboard.plist`;
the watcher, its Swift source and the shell fallback in
`~/.local/share/mac-screenshot-touchbar/`; its state file in
`~/.local/state/mac-screenshot-touchbar/`. Nothing runs as root, and the clipboard
is only touched when a new screenshot appears. `./uninstall.sh` removes all of it.

## Check and uninstall

```sh
./install.sh --check                  # what is configured right now
./install.sh --reload                 # restart the Touch Bar, keep every setting
./uninstall.sh                        # remove the camera button
./uninstall.sh --reset-location       # also send screenshots back to ~/Desktop
./install.sh --help                   # full usage
```

Installed with Homebrew, the same commands are subcommands:

```sh
mac-screenshot-touchbar check
mac-screenshot-touchbar reload
mac-screenshot-touchbar uninstall
mac-screenshot-touchbar uninstall --reset-location
```

## FAQ

**Did it remove Siri or my other buttons?**
No. The script only appends the camera button. If your control strip had Siri,
brightness, volume and mute, they stay where they were. The demo setup has no Siri
because it was removed by hand before the screenshot was taken.

**The camera icon is not on the Touch Bar.**
Run `./install.sh --reload` first. A correctly saved setting still does not show
until the `ControlStrip` process re-reads it, and `killall ControlStrip` is all
that takes. Then open System Settings > Keyboard > Touch Bar Settings and make
sure "Touch Bar shows" is set to *App Controls with Control Strip*. Worst case,
log out and back in: `ControlStrip` is a launch agent and picks the preference up
at login.

**Does it work on a Mac without a Touch Bar?**
Yes for the folder part. The script detects the missing Touch Bar and leaves the
control strip alone instead of writing junk preferences.

**Where did my existing screenshots go?**
Nowhere. The script never moves files. To tidy the Desktop yourself:

```sh
mv ~/Desktop/Screenshot*.png ~/Pictures/Screenshots/
```

**Do I need `sudo`?**
No, and you should not use it. Touch Bar settings are per user, and `sudo` writes
into root's preference domain where the Touch Bar never reads it.

**Does it copy screenshots to the clipboard by default?**
No. Clipboard copying is opt-in through `--clipboard`, because it overwrites
whatever you had copied before. Without the flag nothing touches the clipboard.

**I pressed the shortcut but paste is still empty.**
Paste apps read the clipboard the moment you press `Cmd+V`, so give the capture a
moment to finish writing. If it stays empty, run `./install.sh --check` and look at
the `clipboard copy` line. A status of `installed but not running` means the launch
agent needs re-adding with `./install.sh --clipboard`.

**Does it put the file path on the clipboard too?**
With the compiled watcher, yes: the clipboard carries the image plus the file URL
and the absolute path. Image-aware apps still paste the image, while terminals and
editors that look for a file reference can attach the screenshot. The launchd
shell fallback (no Swift compiler) puts only the image on the clipboard.

**Will a macOS update reset this?**
Preferences usually survive. If the icon disappears after a major update, run
`./install.sh` again. Nothing breaks by re-running it.

**I use CleanShot, Shottr or another capture app.**
Those apps have their own button and folder logic. This script only changes the
system capture, so having both is fine, but only one of them owns the Touch Bar
camera button. Uninstall this one if the other already covers it.

**The camera button saved to the Desktop anyway.**
Open the capture toolbar (`Cmd+Shift+5`), check *Options > Save to* and point it at
the same folder. Some macOS versions keep a separate choice per capture mode. Then
run `./install.sh --check` to confirm the preference is still in place.

**Can two user accounts share this?**
Run the script once per account. Preferences live in each user's home folder.

## How it works

| Step | Command | Effect |
| --- | --- | --- |
| 1 | `defaults write com.apple.screencapture location <folder>` | new screenshots land there |
| 2 | `killall SystemUIServer` | capture agent reloads the path |
| 3 | `defaults export com.apple.controlstrip` + `PlistBuddy` | reads your current control strip buttons, one by one |
| 4 | `defaults write com.apple.controlstrip MiniCustomized -array ...` | appends `com.apple.system.screencapture`, keeps the rest |
| 5 | `killall ControlStrip` | reloads the Touch Bar |
| 6 | compiled watcher + `NSPasteboard` | optional, puts the newest screenshot on the clipboard within a fraction of a second |
| 7 | shell fallback (`osascript`) | only when `swiftc` is missing: folder events, a second or two slower |

If the control strip was never customized, step 3 finds nothing and the script
seeds the stock set (brightness, volume, mute, Siri) before appending. Without that
step, `-array-add` on a missing key leaves you with a single lonely button, which is
the usual way this trick goes wrong in forum posts.

Reading the list needs one extra care: `PlistBuddy` prints an array as `Array {` plus
`}` around the items, and `ioreg | grep -q` kills `ioreg` with SIGPIPE under
`set -o pipefail`. Both are handled here.

## Notes

- Existing screenshots are not moved or deleted.
- If you want Siri back after a fresh install, add it from System Settings >
  Keyboard > Touch Bar Settings > Customize Control Strip.
- The demo GIF is generated, not recorded: `python3 assets/make_gif.py` (needs
  Pillow). Edit the script if you want other colors or icons.

## Bahasa Indonesia

macOS tidak punya setelan untuk memindahkan folder screenshot atau menaruh tombol
screenshot di Touch Bar. Keduanya cuma bisa lewat `defaults` dan drag manual di
System Settings. Mengubah pref Touch Bar langsung biasanya menghapus tombol lain,
karena seluruh daftar ditimpa. Script ini membaca tombol yang ada dulu, baru
menambah tombol kamera di ujung kanan.

```sh
./install.sh              # pasang
./install.sh --check      # cek kondisi sekarang
./install.sh --reload     # restart Touch Bar, setelan tidak berubah
./uninstall.sh            # lepas tombol kamera
```

Setelah terpasang: tap ikon kamera di Touch Bar, drag area, file masuk
`~/Pictures/Screenshots`. `Cmd+Shift+3/4/5` tetap berfungsi. Tidak perlu sudo.

Tambahkan `--clipboard` kalau ingin setiap screenshot baru langsung bisa
ditempel dengan `Cmd+V`, tanpa membuka folder:

```sh
./install.sh --clipboard
```

File tetap tersimpan, clipboard ikut terisi. Biasanya siap ditempel sekitar
seperempat detik setelah file selesai ditulis. Clipboard hanya berisi gambar, jadi
tempel di terminal tidak menghasilkan apa pun. `./uninstall.sh` menghapus semuanya.

## License

MIT
