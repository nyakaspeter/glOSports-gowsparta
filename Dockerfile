# syntax=docker/dockerfile:1
# Build environment for gow-psp-recomp (God of War: Ghost of Sparta, PSP static
# recompilation) on goodluckOS: native Linux build for the host test, armhf
# cross-compiler for the console, Python for the recompiler.
FROM debian:trixie

RUN dpkg --add-architecture armhf && \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        ca-certificates cmake ninja-build pkg-config file g++ patchelf git \
        python3 crossbuild-essential-armhf \
        libegl-dev:armhf libgles-dev:armhf libdrm-dev:armhf libgbm-dev:armhf \
        libasound2-dev:armhf libudev-dev:armhf \
        libegl-dev libgles-dev libegl-mesa0 libgl1-mesa-dri && \
    rm -rf /var/lib/apt/lists/*
