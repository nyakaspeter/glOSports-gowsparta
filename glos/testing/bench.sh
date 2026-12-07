#!/bin/sh
# Headless bench on the console: boots the game, warps into ash_020_town at the
# main menu (frame 1461), plays upstream's generic level-tour input (god mode)
# and writes each displayed frame's host time to /dev/shm/gowbench/<tag>.csv.
# Headless runs are deterministic and as fast as the host allows, so host time
# per frame is the cost of that frame on the game thread (guest threads are
# fibers on this one host thread; GE lists run on it too).
#   [BIN=./gow_rt.prof] glos/testing/bench.sh <renderer: none|soft> <tag> [frames, default 5000]
set -eu
cd "$(dirname "$0")/../.."
r=${1:?renderer}; tag=${2:?tag}; n=${3:-5000}
out=/dev/shm/gowbench; mkdir -p "$out"; rm -rf "$out/ms0-$tag"; mkdir -p "$out/ms0-$tag"
"${BIN:-./gow_rt}" --image image.bin --boot --disc game/UCUS98737.iso --ms0 "$out/ms0-$tag" \
    --warp ash_020_town@1461 --god --input glos/testing/town-input.txt --renderer "$r" \
    --max-frames "$n" --cpu-ms 99000000 --wall-ms 99000000 --mute --perf-csv "$out/$tag.csv" \
    > "$out/$tag.log" 2>&1
grep '\[perf\]' "$out/$tag.log"
