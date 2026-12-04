#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ]; then
    echo "Usage: $0 <video_file> [subtitle.srt]"
    exit 1
fi

# Resolve input files regardless of argument order
VIDEO=""
SRT=""
for arg in "$@"; do
    case "${arg,,}" in
        *.srt) SRT="$arg" ;;
        *)     VIDEO="$arg" ;;
    esac
done

if [ -z "$VIDEO" ] || [ ! -f "$VIDEO" ]; then
    echo "Error: Video file not found."
    exit 1
fi

# Auto-detect matching .srt in the same folder if only the video was passed
if [ -z "$SRT" ]; then
    CANDIDATE="${VIDEO%.*}.srt"
    if [ -f "$CANDIDATE" ]; then
        SRT="$CANDIDATE"
    fi
fi

# Check required tools
for cmd in ffmpeg spumux dvdauthor; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Error: Missing required dependency '$cmd'."
        exit 1
    fi
done

BASE_NAME="$(basename "${VIDEO%.*}")"
WORK_DIR="$(mktemp -d -t dvd_build_XXXXXX)"
OUT_DIR="./${BASE_NAME}_DVD"
trap 'rm -rf "$WORK_DIR"' EXIT

# --- Configuration ---
TARGET="ntsc-dvd"   # Change to "pal-dvd" for PAL (720x576, 25fps)
V_BITRATE="5500k"   # Average bitrate (~1h45m per DVD-5)
MAX_RATE="8000k"
A_BITRATE="256k"
export VIDEO_FORMAT="NTSC" # Change to "PAL" if using pal-dvd

echo "=== 1/3: Encoding 2-Pass MPEG-2 Video + AC3 Audio ==="
ffmpeg -y -i "$VIDEO" \
    -target "$TARGET" -aspect 16:9 \
    -b:v "$V_BITRATE" -maxrate "$MAX_RATE" -bufsize 1835k \
    -pass 1 -passlogfile "$WORK_DIR/ffmpeg2pass" \
    -an -f dvd /dev/null

ffmpeg -y -i "$VIDEO" \
    -target "$TARGET" -aspect 16:9 \
    -b:v "$V_BITRATE" -maxrate "$MAX_RATE" -bufsize 1835k \
    -pass 2 -passlogfile "$WORK_DIR/ffmpeg2pass" \
    -c:a ac3 -b:a "$A_BITRATE" -ac 2 \
    "$WORK_DIR/encoded.mpg"

FINAL_MPG="$WORK_DIR/encoded.mpg"

if [ -n "$SRT" ] && [ -f "$SRT" ]; then
    echo "=== 2/3: Muxing Softcoded Subtitles ($SRT) ==="
    cat > "$WORK_DIR/spumux.xml" <<EOF
<subpictures format="$VIDEO_FORMAT">
  <stream>
    <textsub filename="$(realpath "$SRT")" characterset="UTF-8"
             fontsize="28.0" font="DejaVuSans.ttf"
             horizontal-alignment="center" vertical-alignment="bottom"
             bottom-margin="35" outline-thickness="2" />
  </stream>
</subpictures>
EOF
    spumux "$WORK_DIR/spumux.xml" < "$WORK_DIR/encoded.mpg" > "$WORK_DIR/subbed.mpg"
    FINAL_MPG="$WORK_DIR/subbed.mpg"
else
    echo "=== 2/3: No .srt found, skipping subtitles ==="
fi

echo "=== 3/3: Authoring VIDEO_TS Structure ==="
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

cat > "$WORK_DIR/dvdauthor.xml" <<EOF
<dvdauthor dest="$OUT_DIR">
  <vmgm />
  <titleset>
    <titles>
      <video aspect="16:9" widescreen="nopanscan" />
      <subpicture lang="en" />
      <pgc>
        <vob file="$FINAL_MPG" chapters="0,10:00,20:00,30:00,40:00,50:00,1:00:00,1:10:00,1:20:00,1:30:00,1:40:00,1:50:00,2:00:00" />
      </pgc>
    </titles>
  </titleset>
</dvdauthor>
EOF

dvdauthor -x "$WORK_DIR/dvdauthor.xml"

echo "Done! Output written to: $OUT_DIR/VIDEO_TS"