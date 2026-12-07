#!/bin/sh
# Real-time run from boot into the opening movie (New Game at the title menu), for movie pacing:
#   appctl launch-application "/home/player/ports/gowsparta/glos/testing/movie-gles.sh <tag> [frames]"
# Log and per-frame CSV in /dev/shm/gowbench/<tag>.{log,csv}.
cd "$(dirname "$0")/../.."
tag=${1:?tag}; n=${2:-2600}
out=/dev/shm/gowbench; mkdir -p "$out"; rm -rf "$out/ms0-$tag"; mkdir -p "$out/ms0-$tag"
printf 't38.00:cross:0.1\n' > "$out/movie-input.txt"
export RT_AUDIO_LATENCY_MS=${RT_AUDIO_LATENCY_MS:-100}
export SDL_VIDEODRIVER=dummy
exec ./glos/glos-gpu run mali "${BIN:-./gow_rt.pgo}" --image image.bin --boot --disc game/UCUS98737.iso --ms0 "$out/ms0-$tag" \
    --renderer gpu --window --input "$out/movie-input.txt" \
    --max-frames "$n" --cpu-ms 99000000 --wall-ms 99000000 --perf-csv "$out/$tag.csv" > "$out/$tag.log" 2>&1
