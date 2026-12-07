#!/bin/sh
# Build God of War: Ghost of Sparta (gow-psp-recomp) for goodluckOS in Docker.
#   ./build.sh tools        build the ARM first-launch tools into out/arm/tools/
#   ./build.sh gen          decrypt the EBOOT from the disc and recompile it to C
#                           (DISC=<path to the UCUS98737 .iso/.chd>; once per EBOOT)
#   ./build.sh host         native Linux build (headless) into upstream/build/host_full
#   ./build.sh              the console build: armhf, GLES 2 renderer, into upstream/build/arm_pgo
#                           with SDL3 (static, no video backend: the gamepad, ALSA sound and the
#                           clock of --window; libasound.so.2 and libudev.so.1 are loaded at run time)
#                           PGO=use (default when pgo/ has a profile), off, or generate (an
#                           instrumented build: run it on the console, its profile goes to
#                           /dev/shm/gowpgo; copy that into pgo/). The profile's file names hold
#                           the build directory, so it stays upstream/build/arm_pgo.
#   ./build.sh arm-headless armhf without a renderer window (bench.sh) into upstream/build/arm_full
# upstream/ is DrummingBird1/gow-psp-recomp at $COMMIT with patches/ applied.
# The generated C (upstream/build/gen/) is made from the player's disc and is
# never published (.gitignore).
set -eu
cd "$(dirname "$0")"
COMMIT=c4f9c05
if [ ! -d upstream ]; then
    git clone https://github.com/DrummingBird1/gow-psp-recomp upstream
    git -C upstream checkout -q "$COMMIT"
    for p in patches/[0-9]*; do [ -e "$p" ] || continue; git -C upstream apply "../$p"; done
fi
docker buildx build --load -t gow-recomp-builder . >/dev/null
what=${1:-arm}
GEN=UCUS98737_full
case "$what" in
tools)
    docker run --rm -v "$PWD":/w -w /w/upstream gow-recomp-builder sh -ec '
        cmake -S . -B build/arm_tools -G Ninja -DGOW_TOOLS_ONLY=ON \
            -DCMAKE_TOOLCHAIN_FILE=/w/toolchain-armhf.cmake -DCMAKE_BUILD_TYPE=Release \
            -DCMAKE_EXE_LINKER_FLAGS=-static
        cmake --build build/arm_tools --target gow_disc
        mkdir -p /w/out/arm/tools
        arm-linux-gnueabihf-strip -o /w/out/arm/tools/gow_disc build/arm_tools/gow_disc
        arm-linux-gnueabihf-gcc -std=c11 -O2 -Wall -Wextra -Werror -static -s \
            -mcpu=cortex-a7 -mfloat-abi=hard /w/tools/relocate-image.c -o /w/out/arm/tools/relocate-image
    '
    ;;
gen)
    : "${DISC:?DISC=<path to the UCUS98737 disc image>}"
    # LOCALS=0: every guest register in the context, as upstream (recomp/emitc.py)
    # XBLOCK=0: changed registers written back where a block ends; FPR=0: FPU registers in the context
    if [ "${LOCALS:-1}" = 1 ]; then LOCALS=--locals; else LOCALS=; fi
    [ "${XBLOCK:-1}" = 1 ] || LOCALS="$LOCALS --locals-flush-at-blocks"
    [ "${FPR:-1}" = 1 ] || LOCALS="$LOCALS --locals-no-fpr"
    docker run --rm -v "$PWD":/w -v "$DISC":/disc/gos.iso:ro -w /w/upstream gow-recomp-builder sh -c "
        cmake -S . -B build/host_tools -G Ninja -DCMAKE_BUILD_TYPE=Release -DGOW_TOOLS_ONLY=ON >/dev/null &&
        ninja -C build/host_tools gow_disc >/dev/null && mkdir -p re/dumps &&
        [ \"\$(./build/host_tools/gow_disc --disc /disc/gos.iso --id)\" = UCUS98737 ] &&
        ./build/host_tools/gow_disc --disc /disc/gos.iso --decrypt-eboot re/dumps/UCUS98737_EBOOT.BIN &&
        python3 -I recomp/recomp.py --elf re/dumps/UCUS98737_EBOOT.BIN \
            --ghidra re/out/recomp/UCUS98737_EBOOT.BIN.recomp.json --nids re/out/psp_nids_ppsspp.tsv \
            --out build/gen/$GEN --difftest 0 --boot 0 --all $LOCALS"
    ;;
host)
    docker run --rm -v "$PWD":/w -w /w/upstream gow-recomp-builder sh -c "
        [ -f build/host_full/build.ninja ] || cmake -S . -B build/host_full -G Ninja -DCMAKE_BUILD_TYPE=Release \
            -DGAME=$GEN -DGOW_WINDOW=OFF >/dev/null
        ninja -C build/host_full -j${JOBS:-12} gow_rt"
    ;;
arm)
    if [ -z "${PGO:-}" ]; then
        if ls pgo/*.gcda >/dev/null 2>&1; then PGO=use; else PGO=off; fi
    fi
    case "$PGO" in
        generate) P='-fprofile-generate=/dev/shm/gowpgo -fprofile-update=single'; L="$P" ;;
        use) P='-fprofile-use=/w/pgo -fprofile-correction -fprofile-partial-training -Wno-missing-profile -Wno-coverage-mismatch'; L='' ;;
        off) P=''; L='' ;;
        *) echo "PGO must be use, off or generate"; exit 2 ;;
    esac
    # Not position-independent (the distribution's compiler makes PIE by default): a global is then
    # read at its address, not through the offset table (PIE=1: as the compiler's default).
    if [ "${PIE:-0}" = 1 ]; then PIE=''; NOPIE=''; else PIE='-fno-pie'; NOPIE='-no-pie'; fi
    # GEN_OPT: extra options for the generated sources (upstream builds everything at -O2)
    GEN_OPT=${GEN_OPT-}
    # IDENTITY=0 builds without: the PSP's memory mapped at its own addresses (runtime/rt_identity.c); the
    # executable is then linked at 0x10000000, clear of them (needs the non-PIE build)
    if [ "${IDENTITY:-1}" = 1 ]; then IDF='-DGOW_IDENTITY=ON'; NOPIE="$NOPIE -Wl,-Ttext-segment=0x10000000"; else IDF='-DGOW_IDENTITY=OFF'; fi
    echo "PGO=$PGO"
    # No fused multiply-add contraction (upstream builds with -ffp-contract=off too):
    # float results stay as the PSP's. Reconfigured when PGO changes (a full rebuild).
    docker run --rm -v "$PWD":/w -w /w/upstream gow-recomp-builder sh -c "
        A33='-mcpu=cortex-a7 -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -ffp-contract=off $PIE'
        if [ ! -f build/arm_pgo/build.ninja ] || [ \"\$(cat build/arm_pgo/pgo-mode 2>/dev/null)\" != \"$PGO+sdl$PIE+$GEN_OPT+I${IDENTITY:-1}\" ]; then
            cmake -S . -B build/arm_pgo -G Ninja -DCMAKE_TOOLCHAIN_FILE=/w/toolchain-armhf.cmake -DCMAKE_BUILD_TYPE=Release \
                -DGAME=$GEN -DGOW_WINDOW=ON -DGOW_GLES2=ON -DCMAKE_C_FLAGS=\"\$A33 $P\" -DCMAKE_CXX_FLAGS=\"\$A33 $P\" \
                -DGOW_GEN_OPT=\"$GEN_OPT\" $IDF -DCMAKE_EXE_LINKER_FLAGS=\"$L $NOPIE\" >/dev/null && echo \"$PGO+sdl$PIE+$GEN_OPT+I${IDENTITY:-1}\" > build/arm_pgo/pgo-mode
        fi
        ninja -C build/arm_pgo -j${JOBS:-8} gow_rt"
    file upstream/build/arm_pgo/gow_rt_$GEN
    ;;
arm-headless)
    docker run --rm -v "$PWD":/w -w /w/upstream gow-recomp-builder sh -c "
        A33='-mcpu=cortex-a7 -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -ffp-contract=off'
        [ -f build/arm_full/build.ninja ] || cmake -S . -B build/arm_full -G Ninja \
            -DCMAKE_TOOLCHAIN_FILE=/w/toolchain-armhf.cmake -DCMAKE_BUILD_TYPE=Release \
            -DGAME=$GEN -DGOW_WINDOW=OFF \
            -DCMAKE_C_FLAGS=\"\$A33\" -DCMAKE_CXX_FLAGS=\"\$A33\" >/dev/null
        ninja -C build/arm_full -j${JOBS:-8} gow_rt"
    file upstream/build/arm_full/gow_rt_$GEN
    ;;
*) echo "usage: $0 [tools|gen|host|arm|arm-headless]"; exit 2 ;;
esac
