#!/bin/sh
# Real-time run on the console (pacing, sound unless MUTE=1), the level-tour input replayed
# (WARP=att_010_stern: the first level):
#   appctl launch-application "/home/player/ports/gowsparta/glos/testing/play-gles.sh <tag> [frames]"
# Log and per-frame CSV in /dev/shm/gowbench/<tag>.{log,csv}; virtual_ms / host_ms is the game's speed.
cd "$(dirname "$0")/../.."
tag=${1:?tag}; n=${2:-5000}
out=/dev/shm/gowbench; mkdir -p "$out"; rm -rf "$out/ms0-$tag"; mkdir -p "$out/ms0-$tag"
export RT_AUDIO_LATENCY_MS=${RT_AUDIO_LATENCY_MS:-100}
exec ./glos/glos-gpu run mali "${BIN:-./gow_rt.pgo}" --image image.bin --boot --disc game/UCUS98737.iso --ms0 "$out/ms0-$tag" \
    --renderer gpu --window --warp "${WARP:-ash_020_town@1461}" --god --input glos/testing/town-input.txt \
    --max-frames "$n" --cpu-ms 99000000 --wall-ms 99000000 ${MUTE:+--mute} --perf-csv "$out/$tag.csv" > "$out/$tag.log" 2>&1
