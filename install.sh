#!/usr/bin/env bash
set -euo pipefail

DOMAIN="com.apple.controlstrip"
KEY="MiniCustomized"
ITEM="com.apple.system.screencapture"
DEFAULT_TARGET="$HOME/Pictures/Screenshots"
SELF_DIR="$(cd "$(dirname "$0")" && pwd)"
CLIP_LABEL="local.mac-screenshot-touchbar.clipboard"
CLIP_DIR="$HOME/.local/share/mac-screenshot-touchbar"
CLIP_SCRIPT="$CLIP_DIR/screenshot-clipboard.sh"
CLIP_WATCHER="$CLIP_DIR/screenshot-clipboard-watch"
CLIP_STATE="$HOME/.local/state/mac-screenshot-touchbar/last-copy"
CLIP_PLIST="$HOME/Library/LaunchAgents/$CLIP_LABEL.plist"
DEFAULT_ITEMS=(
  com.apple.system.brightness
  com.apple.system.volume
  com.apple.system.mute
  com.apple.system.siri
)

TARGET=""
MODE="install"
CLIPBOARD=0

usage() {
  cat <<'EOF'
mac-screenshot-touchbar

Send screenshots to a folder of your choice and add a camera button to the
Touch Bar control strip.

Usage:
  ./install.sh [folder]     install, optionally with a custom folder
  ./install.sh --clipboard  also copy every new screenshot to the clipboard
  ./install.sh --check      show what is configured right now
  ./install.sh --reload     restart the Touch Bar without touching any setting
  ./install.sh --help       this text

Examples:
  ./install.sh
  ./install.sh ~/Documents/Screenshots
  ./install.sh --clipboard
  ./install.sh --reload

Existing control strip buttons are kept. The camera button is appended at the
right end, next to Touch ID. Run as your own user, never with sudo.
EOF
}

fail() { printf 'error: %s\n' "$1" >&2; exit 1; }

xml_escape() {
  printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

clipboard_loaded() {
  launchctl print "gui/$(id -u)/$CLIP_LABEL" >/dev/null 2>&1
}

install_clipboard() {
  local folder_xml script_xml state_xml watcher_xml
  mkdir -p "$CLIP_DIR" "$(dirname "$CLIP_STATE")" "$(dirname "$CLIP_PLIST")"
  cp "$SELF_DIR/screenshot-clipboard.sh" "$CLIP_SCRIPT"
  cp "$SELF_DIR/screenshot-clipboard-watch.swift" "$CLIP_DIR/screenshot-clipboard-watch.swift"
  chmod 0755 "$CLIP_SCRIPT"

  # The compiled watcher reacts in about a tenth of a second. Homebrew already
  # needs the command line tools, so the compiler is normally there.
  rm -f "$CLIP_WATCHER"
  if command -v swiftc >/dev/null 2>&1; then
    swiftc -O -suppress-warnings -o "$CLIP_WATCHER" "$CLIP_DIR/screenshot-clipboard-watch.swift" >/dev/null 2>&1 || \
      rm -f "$CLIP_WATCHER"
  fi

  folder_xml="$(xml_escape "$TARGET")"
  script_xml="$(xml_escape "$CLIP_SCRIPT")"
  state_xml="$(xml_escape "$CLIP_STATE")"

  # Seed before the agent starts, so a screenshot taken right after install is
  # still newer than the recorded time.
  if [ ! -f "$CLIP_STATE" ]; then
    printf '%s\t\n' "$(date +%s)" > "$CLIP_STATE"
  fi

  launchctl bootout "gui/$(id -u)/$CLIP_LABEL" >/dev/null 2>&1 || true

  if [ -x "$CLIP_WATCHER" ]; then
    watcher_xml="$(xml_escape "$CLIP_WATCHER")"
    cat > "$CLIP_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$CLIP_LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>$watcher_xml</string>
    <string>$folder_xml</string>
    <string>$state_xml</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>ThrottleInterval</key>
  <integer>3</integer>
  <key>ProcessType</key>
  <string>Background</string>
</dict>
</plist>
PLIST
  else
    # No compiler: launchd folder events plus a shell helper instead.
    cat > "$CLIP_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$CLIP_LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$script_xml</string>
    <string>$folder_xml</string>
    <string>$state_xml</string>
  </array>
  <key>WatchPaths</key>
  <array>
    <string>$folder_xml</string>
  </array>
  <key>RunAtLoad</key>
  <false/>
  <key>ThrottleInterval</key>
  <integer>1</integer>
  <key>StartInterval</key>
  <integer>120</integer>
  <key>ProcessType</key>
  <string>Background</string>
</dict>
</plist>
PLIST
  fi

  if ! launchctl bootstrap "gui/$(id -u)" "$CLIP_PLIST" >/dev/null 2>&1; then
    launchctl load -w "$CLIP_PLIST" >/dev/null 2>&1 || true
  fi
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --check) MODE="check"; shift ;;
    --reload) MODE="reload"; shift ;;
    --clipboard) CLIPBOARD=1; shift ;;
    -*) fail "unknown option $1 (try --help)" ;;
    *)
      if [ -n "$TARGET" ]; then fail "only one folder can be given"; fi
      TARGET="$1"
      shift
      ;;
  esac
done

if [ "$(id -u)" -eq 0 ]; then
  fail "run as your own user, not with sudo: Touch Bar settings are per-user"
fi

command -v defaults >/dev/null 2>&1 || fail "defaults command not found"

read_strip_items() {
  local plist="$1" index=0 item
  while item="$(/usr/libexec/PlistBuddy -c "Print :$KEY:$index" "$plist" 2>/dev/null)"; do
    if [ -n "$item" ]; then
      printf '%s\n' "$(printf '%s' "$item" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    fi
    index=$((index + 1))
  done
}

has_touch_bar() {
  local dump="$1"
  ioreg -c AppleMultitouchDevice > "$dump" 2>/dev/null || true
  grep -q AppleMultitouchDevice "$dump"
}

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

if [ "$MODE" = "reload" ]; then
  # A stale ControlStrip process is the usual reason a correctly configured
  # camera button still does not show up. Restarting it re-reads the preference.
  if ! has_touch_bar "$tmpdir/ioreg.txt"; then
    printf 'touch bar         : no Touch Bar on this Mac, nothing to reload\n'
    exit 0
  fi
  killall ControlStrip 2>/dev/null || true
  # TouchBarServer only exists when the bar is misbehaving; a failed kill is fine.
  killall TouchBarServer 2>/dev/null || true
  current_items=()
  if defaults export "$DOMAIN" "$tmpdir/prefs.plist" 2>/dev/null; then
    while IFS= read -r line; do current_items+=("$line"); done < <(read_strip_items "$tmpdir/prefs.plist")
  fi
  camera="missing"
  for item in ${current_items[@]+"${current_items[@]}"}; do
    if [ "$item" = "$ITEM" ]; then camera="installed"; fi
  done
  printf 'touch bar         : reloaded\n'
  printf 'camera button     : %s\n' "$camera"
  if [ "$camera" = "missing" ]; then
    printf '                    not in the control strip, run ./install.sh to add it\n'
  fi
  exit 0
fi

if [ "$MODE" = "check" ]; then
  current="$(defaults read com.apple.screencapture location 2>/dev/null || printf '%s' "$HOME/Desktop")"
  printf 'screenshot folder : %s\n' "$current"

  current_items=()
  if defaults export "$DOMAIN" "$tmpdir/prefs.plist" 2>/dev/null; then
    while IFS= read -r line; do current_items+=("$line"); done < <(read_strip_items "$tmpdir/prefs.plist")
  fi

  camera="missing"
  for item in ${current_items[@]+"${current_items[@]}"}; do
    if [ "$item" = "$ITEM" ]; then camera="installed"; fi
  done

  if has_touch_bar "$tmpdir/ioreg.txt"; then
    if [ "${#current_items[@]}" -eq 0 ]; then
      printf 'touch bar         : not customized yet, stock buttons in use\n'
    else
      printf 'touch bar         : %s\n' "${current_items[*]}"
    fi
    printf 'camera button     : %s\n' "$camera"
    if [ "$camera" = "missing" ]; then
      printf '                    run ./install.sh to add it\n'
    fi
  else
    printf 'touch bar         : no Touch Bar on this Mac\n'
  fi

  if clipboard_loaded; then
    if [ -x "$CLIP_WATCHER" ]; then
      printf 'clipboard copy    : on, fast watcher\n'
    else
      printf 'clipboard copy    : on, launchd folder watch\n'
    fi
  elif [ -f "$CLIP_PLIST" ]; then
    printf 'clipboard copy    : installed but not running, run ./install.sh --clipboard\n'
  else
    printf 'clipboard copy    : off, run ./install.sh --clipboard to enable\n'
  fi
  exit 0
fi

if [ -z "$TARGET" ]; then TARGET="$DEFAULT_TARGET"; fi

mkdir -p "$TARGET"
TARGET="$(cd "$TARGET" && pwd)"

items=()
if defaults export "$DOMAIN" "$tmpdir/prefs.plist" 2>/dev/null; then
  while IFS= read -r line; do items+=("$line"); done < <(read_strip_items "$tmpdir/prefs.plist")
fi

if [ "${#items[@]}" -eq 0 ]; then
  items=("${DEFAULT_ITEMS[@]}")
fi

kept=()
for item in ${items[@]+"${items[@]}"}; do
  if [ "$item" != "$ITEM" ]; then kept+=("$item"); fi
done
kept+=("$ITEM")

defaults write com.apple.screencapture location "$TARGET"
killall SystemUIServer 2>/dev/null || true

if has_touch_bar "$tmpdir/ioreg.txt"; then
  defaults write "$DOMAIN" "$KEY" -array "${kept[@]}"
  killall ControlStrip 2>/dev/null || true
  touchbar_status="camera button added at the right end"
else
  touchbar_status="no Touch Bar on this Mac, control strip left alone"
fi

# Once the clipboard helper is on, re-running install keeps it pointed at the
# folder given here instead of the old one.
if [ "$CLIPBOARD" -eq 1 ] || clipboard_loaded; then
  install_clipboard
  if clipboard_loaded; then
    if [ -x "$CLIP_WATCHER" ]; then
      clipboard_status="on, ready about a tenth of a second after the shortcut"
    else
      clipboard_status="on, ready a second or two after the shortcut"
    fi
  else
    clipboard_status="failed to start, run ./install.sh --check for details"
  fi
else
  clipboard_status="off, add --clipboard to enable"
fi

printf '\n'
printf 'screenshot folder : %s\n' "$TARGET"
printf 'touch bar         : %s\n' "$touchbar_status"
printf 'clipboard copy    : %s\n' "$clipboard_status"
printf 'other buttons     : %s\n' "${kept[*]}"
printf '\n'
printf 'next steps\n'
printf '  1. tap the camera icon on the Touch Bar\n'
printf '  2. drag the area you want, press Esc to cancel\n'
printf '  3. the file lands in %s\n' "$TARGET"
if [ "$CLIPBOARD" -eq 1 ]; then
  printf '  4. paste it anywhere with Cmd+V, no need to open the folder\n'
fi
printf '\n'
if command -v mac-screenshot-touchbar >/dev/null 2>&1; then
  check_hint="mac-screenshot-touchbar check"
  undo_hint="mac-screenshot-touchbar uninstall --reset-location"
else
  check_hint="./install.sh --check"
  undo_hint="./uninstall.sh --reset-location"
fi

printf 'Cmd+Shift+3/4/5 still work. Check state with %s\n' "$check_hint"
printf 'Undo everything with %s\n' "$undo_hint"
