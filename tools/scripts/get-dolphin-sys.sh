#!/bin/sh
# Install Dolphin's Sys folder (console fonts, per-game settings, shaders) for a Dolphin libretro core, from
# libretro's Dolphin source at the very commit that core was built from, into the system folder the harness gives
# the core (system/dolphin-emu/Sys). Only that open-source tree is used: no console BIOS or IPL. Without it the
# core has no per-game settings and, with the IPL skipped, no console fonts, and a game that asks for them stops at
# boot. Works on a core already installed, so the core's build (and the states made with it) stays as it is:
#   tools/scripts/get-dolphin-sys.sh ./cores/dolphin_libretro.so ./system
set -eu
core="${1:?the core file, e.g. ./cores/dolphin_libretro.so}"
system="${2:-./system}"
# The core carries commits as strings of 40 hex digits: Dolphin's own and the libretro tree's it was built from.
# The one libretro's repository has is the source of its Sys.
revs="$(python3 - "$core" <<'PY'
import re, sys
data = open(sys.argv[1], "rb").read()
print(" ".join(sorted(set(h.decode() for h in re.findall(rb"\x00([0-9a-f]{40})\x00", data)))))
PY
)"
src="$(mktemp -d)"
git clone --quiet --filter=blob:none --no-checkout https://github.com/libretro/dolphin "$src"
git -C "$src" sparse-checkout set --no-cone /Data/Sys/
rev=""
for r in $revs; do
    if [ "$(git -C "$src" cat-file -t "$r" 2>/dev/null)" = commit ]; then rev="$r"; break; fi
done
test -n "$rev" || { echo "none of the core's commits ($revs) is in libretro/dolphin" >&2; exit 1; }
git -C "$src" checkout --quiet "$rev"
test -d "$src/Data/Sys/GC" && test -d "$src/Data/Sys/GameSettings"
mkdir -p "$system/dolphin-emu"
rm -rf "${system:?}/dolphin-emu/Sys"
cp -R "$src/Data/Sys" "$system/dolphin-emu/Sys"
rm -rf "${src:?}"
echo "Dolphin Sys from libretro/dolphin $rev in $system/dolphin-emu/Sys"
