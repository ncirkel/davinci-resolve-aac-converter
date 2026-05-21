#!/usr/bin/env bash
# Watch the Render directory for new MP4s and hand them to the worker.
# The worker is responsible for deciding whether a file actually needs
# converting (codec check via ffprobe).

set -u
set -o pipefail

RENDER_DIR="/run/media/nander/Data 1/Render"
WORKER="$HOME/.local/bin/render-aac-convert.sh"

if [[ ! -d "$RENDER_DIR" ]]; then
    echo "render dir not present: $RENDER_DIR" >&2
    # Exit non-zero so systemd restarts us once the drive mounts.
    exit 1
fi

echo "watching: $RENDER_DIR"

inotifywait -m -q \
    -e close_write -e moved_to \
    --format '%w%f' \
    -- "$RENDER_DIR" \
| while IFS= read -r path; do
    # Case-insensitive *.mp4 filter.
    shopt -s nocasematch
    if [[ "$path" != *.mp4 ]]; then
        shopt -u nocasematch
        continue
    fi
    shopt -u nocasematch

    "$WORKER" "$path" || echo "worker exited $? for $path" >&2
done
