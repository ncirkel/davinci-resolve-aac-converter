#!/usr/bin/env bash
# Per-file worker: if the given MP4 has FLAC audio, rewrite it with AAC
# (video stream-copied) in place and archive the original.

set -u
set -o pipefail

src="${1:-}"
if [[ -z "$src" ]]; then
    echo "usage: $0 <mp4-path>" >&2
    exit 2
fi

# Resolve to absolute path early so later moves are unambiguous.
src="$(readlink -f -- "$src")" || { echo "cannot resolve path: $1" >&2; exit 2; }

dir="$(dirname -- "$src")"
base="$(basename -- "$src")"
archive_dir="$dir/_flac_originals"

# Skip our own temp files and anything already inside the archive.
if [[ "$base" == .* ]]; then
    exit 0
fi
case "$dir" in
    */_flac_originals|*/_flac_originals/*) exit 0 ;;
esac

# Race-safe existence check.
if [[ ! -s "$src" ]]; then
    echo "skip: $base no longer exists or is empty"
    exit 0
fi

codec="$(ffprobe -v error -select_streams a:0 \
    -show_entries stream=codec_name \
    -of default=nw=1:nk=1 -- "$src" 2>/dev/null || true)"

if [[ "$codec" != "flac" ]]; then
    echo "skip: $base (audio codec: ${codec:-none})"
    exit 0
fi

tmp="$dir/.${base}.converting.mp4"
# Defensive: clear any leftover temp from a previous crash.
[[ -e "$tmp" ]] && rm -f -- "$tmp"

echo "convert: $base (flac -> aac 320k, video stream copy)"
if ! ffmpeg -nostdin -hide_banner -loglevel error -y \
        -i "$src" -map 0:v -map 0:a? -c:v copy -c:a aac -b:a 320k \
        -movflags +faststart -- "$tmp"; then
    echo "ffmpeg failed for $base; leaving original untouched" >&2
    rm -f -- "$tmp"
    exit 1
fi

mkdir -p -- "$archive_dir"

# Move source out of the way first so a failed second mv cannot clobber
# the only remaining copy of the original audio.
if ! mv -n -- "$src" "$archive_dir/$base"; then
    echo "could not archive original (name clash?); leaving everything in place" >&2
    rm -f -- "$tmp"
    exit 1
fi

if ! mv -- "$tmp" "$src"; then
    echo "could not place converted file; restoring original" >&2
    mv -- "$archive_dir/$base" "$src" || true
    rm -f -- "$tmp"
    exit 1
fi

echo "done: $base (original archived to _flac_originals/)"
