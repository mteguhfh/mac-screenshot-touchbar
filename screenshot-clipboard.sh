#!/usr/bin/env bash
# Copy the newest screenshot in a folder to the clipboard.
#
# Installed by mac-screenshot-touchbar. A LaunchAgent runs it whenever the
# folder changes, so a fresh screenshot is ready to paste right away while the
# file still lands on disk.
#
# Usage: screenshot-clipboard.sh [folder] [state-file]
set -u

folder="${1:-$HOME/Pictures/Screenshots}"
state="${2:-$HOME/.local/state/mac-screenshot-touchbar/last-copy}"

# Print "mtime <TAB> path" for every image in the folder.
list_images() {
  local file mtime
  while IFS= read -r -d '' file; do
    case "${file##*/}" in
      *.png|*.PNG|*.jpg|*.JPG|*.jpeg|*.JPEG) ;;
      *) continue ;;
    esac
    mtime="$(stat -f %m "$file" 2>/dev/null)" || continue
    printf '%s\t%s\n' "$mtime" "$file"
  done < <(find "$folder" -maxdepth 1 -type f -print0 2>/dev/null)
}

mkdir -p "$(dirname "$state")" 2>/dev/null || true

[ -d "$folder" ] || exit 0

# First run only records what is already there, so screenshots taken before the
# launch agent was installed never land in the clipboard.
if [ ! -f "$state" ]; then
  newest="$(list_images | sort | tail -1)"
  if [ -n "$newest" ]; then
    IFS='	' read -r seed_mtime seed_path <<< "$newest"
    printf '%s\t%s\n' "$seed_mtime" "${seed_path##*/}" > "$state"
  else
    printf '0\t\n' > "$state"
  fi
  exit 0
fi

last_mtime=0
last_name=""
IFS='	' read -r last_mtime last_name < "$state" 2>/dev/null || true
case "$last_mtime" in
  ''|*[!0-9]*) last_mtime=0 ;;
esac

# The capture writes the file in pieces, so wait until its size stops moving
# before reading it. This keeps the delay short, usually a few hundred ms.
wait_stable() {
  local target="$1" before after
  for _ in 1 2 3 4 5 6; do
    before="$(stat -f %z "$target" 2>/dev/null)" || return 1
    sleep 0.15
    after="$(stat -f %z "$target" 2>/dev/null)" || return 1
    [ "$before" = "$after" ] && return 0
  done
  return 0
}

candidate=""
candidate_mtime=0
while IFS='	' read -r mtime path; do
  [ -n "${path:-}" ] || continue
  base="${path##*/}"

  # Already handled in an earlier run.
  if [ "$mtime" -lt "$last_mtime" ]; then continue; fi
  if [ "$mtime" -eq "$last_mtime" ]; then
    if [ -z "$last_name" ]; then continue; fi
    if [ ! "$base" \> "$last_name" ]; then continue; fi
  fi

  candidate="$path"
  candidate_mtime="$mtime"
done < <(list_images | sort)

[ -n "$candidate" ] || exit 0

# Files fully written long ago are stable immediately; a fresh capture needs the
# check above.
wait_stable "$candidate" || true

if osascript -e "set the clipboard to (read (POSIX file \"$candidate\") as «class PNGf»)" >/dev/null 2>&1; then
  printf '%s\t%s\n' "$candidate_mtime" "${candidate##*/}" > "$state"
  exit 0
fi

printf 'failed to copy %s\n' "$candidate" >> "$(dirname "$state")/error.log" 2>/dev/null || true
exit 1
