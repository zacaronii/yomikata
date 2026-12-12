#!/bin/bash
# Yomikata's nightly regression check (docs/regress.md), as an Unraid User Scripts job: every merged entry's bar
# screens read again with the catalog at main, in the tools image with no network. A clean night says nothing;
# a fall (exit status 1) sends one Unraid notification with the counts and the snaps' names, never game text. Any
# other end is a night the check didn't run, and sends one that says so and why: silence means a clean night.
#
# Settings (override them in the environment if your paths differ):
CATALOG="${YOMIKATA_CATALOG:-/mnt/cache_ad/appdata/yomikata-harness/catalog}"   # a clone of the catalog at main
SCRATCH="${YOMIKATA_SCRATCH:-/mnt/cache_ad/appdata/yomikata-harness}"           # the harness's scratch
GAMES="${YOMIKATA_GAMES:-/mnt/user/data/media/romm_library/roms}"
IMAGE="${YOMIKATA_TOOLS_IMAGE:-ghcr.io/zacaronii/yomikata-tools:latest}"
REPO="${YOMIKATA_REPO:-https://github.com/zacaronii/yomikata.git}"
NOTIFY="${YOMIKATA_NOTIFY:-/usr/local/emhttp/webGui/scripts/notify}"

set -u
ERRORS="$(mktemp)"
trap 'rm -f "$ERRORS"' EXIT

notify() { "$NOTIFY" -e "Yomikata" -s "$1" -i "$2" -d "$3"; }

# did_not_run <exit status> <step>: says so, with the last line the step wrote to its errors, and ends the job.
did_not_run() {
    cat "$ERRORS" >&2
    notify "Yomikata: the check didn't run" "alert" \
        "$2 failed (status $1): $(grep -v '^[[:space:]]*$' "$ERRORS" | tail -n 1 | head -c 600)"
    exit "$1"
}

# The catalog at main, brought up to date (the only step that uses the network): with the host's git where it
# has one, else with git in a throwaway container. The clone belongs to 99:100 (below) and the job runs as root,
# which git refuses unless told the folder is safe: told for each call, so no configuration is written anywhere.
if command -v git >/dev/null 2>&1; then
    here="$CATALOG"
    run_git() { git -c safe.directory="$here" "$@"; }
else
    here="/w/$(basename "$CATALOG")"
    run_git() {
        docker run --rm -v "$(dirname "$CATALOG"):/w" alpine/git:latest -c safe.directory="$here" "$@"
    }
fi
if [ -d "$CATALOG/.git" ]; then
    run_git -C "$here" pull -q --ff-only 2>"$ERRORS" || did_not_run 2 "bringing the catalog up to date"
else
    run_git clone -q "$REPO" "$here" 2>"$ERRORS" || did_not_run 2 "cloning the catalog"
fi
chown -R 99:100 "$CATALOG" 2>/dev/null

SUMMARY="$SCRATCH/regress/summary.txt"
rm -f "$SUMMARY"
# The tools image as published (the package is public): else a stale local copy is run night after night. A
# failed pull leaves the local image to run.
docker pull -q "$IMAGE" >/dev/null || true
docker run --rm --network none --user 99:100 \
    -v "$CATALOG:/catalog:ro" -v "$GAMES:/games:ro" -v "$SCRATCH:/scratch" \
    "$IMAGE" regress --catalog /catalog --games /games --scratch /scratch --summary /scratch/regress/summary.txt \
    2>"$ERRORS"
status=$?
# 1 is a fall only with its summary written: a crash ends with 1 too, and checked nothing.
if [ "$status" -eq 1 ] && [ -s "$SUMMARY" ]; then
    notify "Yomikata: bar screens fell" "warning" "$(head -c 900 "$SUMMARY")"
elif [ "$status" -ne 0 ]; then
    did_not_run "$status" "reading the bar screens"
fi
cat "$ERRORS" >&2
exit "$status"
