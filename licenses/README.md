# Component notices

- gow-psp-recomp, GPL-3.0. Build scripts and patches are alongside this directory.
  The scripts retrieve the pinned upstream code and build dependencies.
- The runtime uses SDL3, libchdr (including LZMA, miniz and zstd), Cisco OpenH264,
  and the PPSSPP ATRAC and libkirk components. The pinned versions and source
  locations are in the upstream CMake configuration and port patches.
- The Mali kernel driver and goodluckOS driver helpers come from
  https://github.com/nyakaspeter/goodluckOS-mali-driver.
  See libMali.txt for the ARM user-space driver notice.
- Port scripts are MIT-licensed (LICENSE.txt). The relocation tool and
  upstream-derived patches are GPL-3.0 (gow-psp-recomp.GPL-3.0.txt).
