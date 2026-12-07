#!/bin/sh
# God of War: Ghost of Sparta (gow-psp-recomp) on goodluckOS, drawn with GLES 2 on
# ARM's Mali driver (glos-gpu). First launch makes image.bin from
# game/UCUS98737.iso. Saves in
# game/PSP/SAVEDATA/. Log in /dev/shm/gowsparta.log.
cd "$(dirname "$0")" || exit 1
if [ ! -s image.bin ]; then
    ./prepare-game.sh >/dev/shm/gowsparta.log 2>&1 || exit 1
fi
# PSP positions: Cross is the bottom button.
export SDL_GAMECONTROLLERCONFIG="1900c621474133362d4d422047616d00,GA36-MB Gamepad,a:b0,b:b1,x:b3,y:b2,back:b8,start:b9,guide:b8,leftshoulder:b4,rightshoulder:b5,lefttrigger:b6,righttrigger:b7,leftstick:b11,rightstick:b12,dpup:b13,dpdown:b14,dpleft:b15,dpright:b16,leftx:a0,lefty:a1,rightx:a2,righty:a3,platform:Linux"
export RT_STICK_SCALE=1.5      # GA36-MB sticks reach only ~2/3 of the declared range
export RT_STICK_DEADZONE=0.12  # radial; the sticks rest up to 9% off centre after scaling
export RT_AUDIO_LATENCY_MS=100
# Mipmaps for the textures the game ships with one level (about 5 ms a frame;
# GOW_GLES_MIPBIAS=-1 is sharper for 1.5 ms, AUTOMIP=0 is the exact picture).
export GOW_GLES_AUTOMIP=1
export GOW_GLES_NOFX=1         # bloom and the other full-screen effects off (about 5 ms a frame); 0 for the full picture
export GOW_FPS_CAP=30          # an even 30 (two screen refreshes a frame); remove the line to run uncapped
export GOW_GLES_FPS=1          # the frame counter, top left; 0 hides it
# The game draws to /dev/fb0 through EGL; SDL is for the controller and sound only.
export SDL_VIDEODRIVER=dummy
exec ./glos/glos-gpu run mali ./gow_rt --image image.bin --boot --disc game/UCUS98737.iso \
    --ms0 game --renderer gpu --window "$@" >/dev/shm/gowsparta.log 2>&1
