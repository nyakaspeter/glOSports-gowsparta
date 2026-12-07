#!/bin/sh
# Generate the relocated PSP memory image the first time this port is started.
set -eu
cd "$(dirname "$0")"

[ ! -s image.bin ] || exit 0
disc=game/UCUS98737.iso
if [ ! -r "$disc" ]; then
    echo "Missing $disc. Copy your US PSP disc ISO to $disc." >&2
    exit 1
fi

work=$(mktemp -d .prepare-game.XXXXXX)
trap 'rm -r "$work"' EXIT
trap 'exit 1' HUP INT TERM
./tools/gow_disc --disc "$disc" --decrypt-eboot "$work/EBOOT.BIN"
if ! printf '%s  %s\n' 'd22f47753ad3db0dab8e263c2e11b6448f6b9f7a7e2a54e49b359d1d6e26792a' "$work/EBOOT.BIN" | sha256sum -c -; then
    echo "Wrong disc version. Use the supported US disc, UCUS98737." >&2
    exit 1
fi
./tools/relocate-image "$work/EBOOT.BIN" "$work/image.bin"
printf '%s  %s\n' '72f0c9177bda4fe557b48264f9e5808d91a63e3b7c5c6c8f776659c29c80b98b' "$work/image.bin" | sha256sum -c -
mv -f "$work/image.bin" image.bin
