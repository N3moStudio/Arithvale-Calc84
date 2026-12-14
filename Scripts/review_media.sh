#!/bin/bash
# Only synthetic data is staged in the disposable simulator.
set -euo pipefail
if [[ "$1" == prepare ]]; then
  mkdir -p .build/media
  command -v ffmpeg >/dev/null || brew install ffmpeg
  for rate in 30 60; do
  ffmpeg -hide_banner -loglevel error -f lavfi -i "color=c=blue:s=3840x2160:r=$rate" -t 1 -c:v libx264 -threads 2 -preset ultrafast -crf 34 -pix_fmt yuv420p -g "$rate" "$RUNNER_TEMP/clip-$rate.mp4"
  ffmpeg -hide_banner -loglevel error -stream_loop -1 -i "$RUNNER_TEMP/clip-$rate.mp4" -t 1800 -c copy -movflags +faststart ".build/media/qa-$rate.mp4"
  ffprobe -v error -show_entries stream=width,height,r_frame_rate,duration -of json ".build/media/qa-$rate.mp4"
  done
  exit
fi
device="$1"
free_kib=$(df -Pk "$RUNNER_TEMP" | awk 'END {print $4}')
if [ "$free_kib" -gt 29360128 ]; then
  ffmpeg -hide_banner -loglevel error -f lavfi -i 'color=c=green:s=3840x2160:r=30' -t 2 -c:v libx264 -threads 2 -preset ultrafast -pix_fmt yuv420p -b:v 22M -minrate 22M -maxrate 22M -bufsize 3M -x264-params 'nal-hrd=cbr:force-cfr=1' -g 30 "$RUNNER_TEMP/heavy-seed.mp4"
  heavy="$RUNNER_TEMP/calc84-qa-heavy-4k30.mp4"
  ffmpeg -hide_banner -loglevel error -stream_loop -1 -i "$RUNNER_TEMP/heavy-seed.mp4" -t 1800 -c copy -metadata creation_time=2025-11-17T04:05:06Z "$heavy"
  info=$(xcrun simctl get_app_container "$device" studio.n3mo.calc84 data)/Documents/qa-heavy.txt
  shasum -a 256 "$heavy" | cut -d ' ' -f 1 > "$info"
  stat -f %z "$heavy" >> "$info"
  ffprobe -v error -show_entries stream=width,height,r_frame_rate,duration -of json "$heavy"
  xcrun simctl addmedia "$device" "$heavy"
  rm "$heavy"
else
  echo "Insufficient disk for the 4 GiB import ($free_kib KiB free)" >&2
  exit 1
fi
