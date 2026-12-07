#!/bin/sh
# GLES 2 bench on the console: bench.sh's run (WARP, default ash_020_town@1461; level-tour input, god mode)
# with the GLES 2 renderer on ARM's Mali driver (glos-gpu run mali), drawn on the screen.
# Started as the player through appctl:
#   appctl launch-application "/home/player/ports/gowsparta/glos/testing/bench-gles.sh <tag> [frames]"
# Log and per-frame CSV in /dev/shm/gowbench/<tag>.{log,csv}.
cd "$(dirname "$0")/../.."
tag=${1:?tag}; n=${2:-5000}
out=/dev/shm/gowbench; mkdir -p "$out"; rm -rf "$out/ms0-$tag"; mkdir -p "$out/ms0-$tag"
exec ./glos/glos-gpu run mali "${BIN:-./gow_rt.gles}" --image image.bin --boot --disc game/UCUS98737.iso --ms0 "$out/ms0-$tag" \
    --renderer gpu --warp "${WARP:-ash_020_town@1461}" --god --input glos/testing/town-input.txt \
    --max-frames "$n" --cpu-ms 99000000 --wall-ms 99000000 --mute --perf-csv "$out/$tag.csv" > "$out/$tag.log" 2>&1
