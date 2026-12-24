#!/bin/bash
# Turn raw photos and screen or camera clips into the files the marketing site serves.
#
#   relay/tools/optimize-media.sh <raw-dir> [version] [--force]
#
# <raw-dir> holds the originals, flat: jpg, jpeg, png, heic, webp for photos and mp4, mov, m4v for
# clips. Keep it outside the repository. The output goes to relay/site/media/v<version>/ (default
# version 1):
#
#   photos/<name>-640.avif|webp   -1280  -1920   never upscaled, orientation applied, metadata gone
#   clips/<name>.mp4                              silent, H.264, faststart, 30 fps, long side <= 1280
#   clips/<name>.poster.webp                      first frame, for the poster attribute
#   manifest.json                                 sizes and dimensions, so the page can reserve space
#
# A version folder is immutable once deployed: the relay serves everything under media/v<N>/ with a
# one year immutable Cache-Control (relay/src/web/media.rs). So a changed picture is a new version
# number, never a rewrite. Re-running over unchanged input does nothing. Changed input into an
# existing version is refused unless --force, which is for iterating before the first deploy.
#
# PEERING_MEDIA_OUT overrides the output folder, for trying the script without touching the site.
#
# Needs ffmpeg, ffprobe, cwebp, avifenc and magick (brew install ffmpeg webp libavif imagemagick),
# and sips, which ships with macOS and is the only thing here that reads a HEIC.

set -euo pipefail

PHOTO_WIDTHS=(640 1280 1920)
WEBP_QUALITY=80
AVIF_QUALITY=60
CLIP_LONG_SIDE=1280
CLIP_FPS=30
CLIP_CRF=26
CLIP_MAX_SECONDS=20
# Reported, not enforced: a hero clip over this is worth a second look before it ships.
PHOTO_BUDGET_BYTES=250000
CLIP_BUDGET_BYTES=2000000

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

RAW=""
VERSION=""
FORCE=""
for argument in "$@"; do
    case "$argument" in
        --force) FORCE=yes ;;
        -*) echo "unknown option: $argument" >&2; exit 1 ;;
        *)
            if [ -z "$RAW" ]; then RAW="$argument"
            elif [ -z "$VERSION" ]; then VERSION="$argument"
            else echo "too many arguments" >&2; exit 1
            fi
            ;;
    esac
done
VERSION="${VERSION:-1}"

if [ -z "$RAW" ] || [ ! -d "$RAW" ]; then
    echo "usage: $(basename "$0") <raw-dir> [version] [--force]" >&2
    exit 1
fi
case "$VERSION" in ''|*[!0-9]*) echo "version must be a number, got '$VERSION'" >&2; exit 1 ;; esac

for tool in ffmpeg ffprobe cwebp avifenc magick sips; do
    command -v "$tool" >/dev/null || { echo "missing tool: $tool" >&2; exit 1; }
done

OUT="${PEERING_MEDIA_OUT:-$REPO_DIR/site/media/v$VERSION}"
mkdir -p "$OUT/photos" "$OUT/clips"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

file_size() { stat -f %z "$1"; }

# True when the output is missing or older than its input. Changed input into an output that
# already exists is the case a versioned folder must not accept silently.
needs_build() {
    local input="$1" output="$2"
    [ -e "$output" ] || return 0
    [ "$input" -nt "$output" ] || return 1
    if [ -z "$FORCE" ]; then
        echo "$(basename "$input") changed after v$VERSION was built. Use a new version number, or --force before the first deploy." >&2
        exit 1
    fi
    return 0
}

lowercase() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

PHOTO_ROWS=()
CLIP_ROWS=()
WARNINGS=()

# The widths to build for an original of this width: each standard width it is wider than, then
# the original itself capped at the largest. Named by real width, so a 1500 px original is
# 640, 1280 and 1500, and never a 1500 px file called 1920.
photo_widths() {
    local original="$1" largest="${PHOTO_WIDTHS[${#PHOTO_WIDTHS[@]} - 1]}"
    local cap="$original"
    [ "$original" -gt "$largest" ] && cap="$largest"
    for width in "${PHOTO_WIDTHS[@]}"; do
        [ "$width" -lt "$cap" ] && echo "$width"
    done
    echo "$cap"
}

optimize_photo() {
    local input="$1" name="$2" ext="$3"
    local source="$input"

    # sips is the only reader of HEIC here. Its JPEG keeps the orientation tag, which magick
    # applies below, so a portrait shot is not left on its side.
    if [ "$ext" = "heic" ]; then
        source="$WORK/$name.heic.jpg"
        sips -s format jpeg "$input" --out "$source" >/dev/null
    fi

    local original
    original="$(magick identify -format '%w' "${source}[0]")"
    local widths
    widths="$(photo_widths "$original")"
    local largest
    largest="$(echo "$widths" | tail -n 1)"

    # The marker is the last file written, so an interrupted run is rebuilt rather than trusted.
    if needs_build "$input" "$OUT/photos/$name-$largest.avif"; then
        for width in $widths; do
            # -strip drops EXIF, which on a phone photo carries the GPS position it was taken at.
            magick "${source}[0]" -auto-orient -strip -resize "${width}x>" "$WORK/$name-$width.png"
            cwebp -quiet -q "$WEBP_QUALITY" -m 6 -sharp_yuv "$WORK/$name-$width.png" -o "$OUT/photos/$name-$width.webp"
            avifenc --speed 6 --sharpyuv -q "$AVIF_QUALITY" "$WORK/$name-$width.png" "$OUT/photos/$name-$width.avif" >/dev/null
        done
    fi

    local file="$OUT/photos/$name-$largest.webp"
    local bytes
    bytes="$(file_size "$file")"
    PHOTO_ROWS+=("$name|$(magick identify -format '%w %h' "$file")|$bytes|$(echo $widths | tr ' ' ',')")
    if [ "$bytes" -gt "$PHOTO_BUDGET_BYTES" ]; then
        WARNINGS+=("photo $name is $((bytes / 1024)) KB at its largest size (budget $((PHOTO_BUDGET_BYTES / 1024)) KB)")
    fi
}

optimize_clip() {
    local input="$1" name="$2"
    local output="$OUT/clips/$name.mp4"
    needs_build "$input" "$output" || { record_clip "$name"; return 0; }

    # An HDR clip converted to SDR without tone mapping comes out washed out, and this ffmpeg has
    # no zscale to do the conversion properly. Refusing is better than shipping a grey video.
    local transfer
    transfer="$(ffprobe -v error -select_streams v:0 -show_entries stream=color_transfer -of csv=p=0 "$input")"
    case "$transfer" in
        smpte2084|arib-std-b67)
            echo "$name is HDR ($transfer). Re-record with HDR video off (iPhone: Settings, Camera, Record Video, HDR Video), or grade it first." >&2
            exit 1
            ;;
    esac

    ffmpeg -v error -y -i "$input" -t "$CLIP_MAX_SECONDS" -an -map_metadata -1 \
        -vf "fps=$CLIP_FPS,scale=w=$CLIP_LONG_SIDE:h=$CLIP_LONG_SIDE:force_original_aspect_ratio=decrease:force_divisible_by=2,format=yuv420p" \
        -c:v libx264 -preset slow -crf "$CLIP_CRF" -profile:v high -tag:v avc1 \
        -movflags +faststart "$WORK/$name.mp4"

    # Taken half a second in: the very first frame of a handheld clip is often mid-motion or black.
    # Through a PNG because this ffmpeg has no webp encoder.
    ffmpeg -v error -y -ss 0.5 -i "$WORK/$name.mp4" -frames:v 1 "$WORK/$name.poster.png"
    cwebp -quiet -q 78 "$WORK/$name.poster.png" -o "$OUT/clips/$name.poster.webp"
    # Moved last: the clip is the marker that this one is finished.
    mv "$WORK/$name.mp4" "$output"
    record_clip "$name"
}

record_clip() {
    local name="$1"
    local output="$OUT/clips/$name.mp4"
    local size duration bytes
    size="$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=s=x:p=0 "$output")"
    duration="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$output")"
    bytes="$(file_size "$output")"
    CLIP_ROWS+=("$name|$size|$duration|$bytes")
    if [ "$bytes" -gt "$CLIP_BUDGET_BYTES" ]; then
        WARNINGS+=("clip $name is $((bytes / 1024)) KB (budget $((CLIP_BUDGET_BYTES / 1024)) KB). Trim it or lower CLIP_CRF.")
    fi
}

found=0
for input in "$RAW"/*; do
    [ -f "$input" ] || continue
    base="$(basename "$input")"
    ext="$(lowercase "${base##*.}")"
    name="$(lowercase "${base%.*}" | tr -c 'a-z0-9\n' '-' | sed 's/--*/-/g; s/^-//; s/-$//')"
    case "$ext" in
        jpg|jpeg|png|heic|webp) echo "photo  $base"; optimize_photo "$input" "$name" "$ext"; found=$((found + 1)) ;;
        mp4|mov|m4v)            echo "clip   $base"; optimize_clip "$input" "$name"; found=$((found + 1)) ;;
        *) echo "skip   $base" ;;
    esac
done

if [ "$found" -eq 0 ]; then
    echo "nothing to do: no photos or clips in $RAW" >&2
    exit 1
fi

# Checked, not assumed: the strip above is the whole privacy story for a photo taken outdoors.
leaks=0
for image in "$OUT"/photos/*.webp "$OUT"/clips/*.poster.webp; do
    [ -f "$image" ] || continue
    if [ -n "$(magick identify -format '%[EXIF:GPSLatitude]' "$image" 2>/dev/null)" ]; then
        echo "GPS data left in $image" >&2
        leaks=1
    fi
done
[ "$leaks" -eq 0 ] || exit 1

{
    printf '{\n  "version": %s,\n  "photos": [' "$VERSION"
    separator=""
    for row in ${PHOTO_ROWS[@]+"${PHOTO_ROWS[@]}"}; do
        IFS='|' read -r name dimensions bytes widths <<<"$row"
        printf '%s\n    {"name": "%s", "width": %s, "height": %s, "bytes": %s, "widths": [%s]}' \
            "$separator" "$name" "${dimensions% *}" "${dimensions#* }" "$bytes" "$widths"
        separator=","
    done
    printf '\n  ],\n  "clips": ['
    separator=""
    for row in ${CLIP_ROWS[@]+"${CLIP_ROWS[@]}"}; do
        IFS='|' read -r name size duration bytes <<<"$row"
        printf '%s\n    {"name": "%s", "width": %s, "height": %s, "seconds": %.1f, "bytes": %s}' \
            "$separator" "$name" "${size%x*}" "${size#*x}" "$duration" "$bytes"
        separator=","
    done
    printf '\n  ]\n}\n'
} > "$OUT/manifest.json"

echo
echo "wrote $OUT"
du -sh "$OUT" | cut -f1 | sed 's/^/total  /'
for warning in ${WARNINGS[@]+"${WARNINGS[@]}"}; do
    echo "warn   $warning"
done
