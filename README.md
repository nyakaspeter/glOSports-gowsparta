# glOSports-gowsparta

God of War: Ghost of Sparta on the GA36-MB (goodluckOS), from
[DrummingBird1/gow-psp-recomp](https://github.com/DrummingBird1/gow-psp-recomp)
(GPL-3.0), a static recompilation of the PSP game. It plays on the console
with the gamepad, sound and a GLES 2 renderer on ARM's Mali driver. With `start.sh`'s settings
(full-screen effects off, 30 fps cap) the first level's deck holds 30 fps in real time and its
fight runs at about 24–26 (see Measurements).

## Install

Download `gowsparta.zip` and follow the instructions in the
[latest release](https://github.com/nyakaspeter/glOSports-gowsparta/releases/latest).
The first launch prepares the required memory image from your own compatible PSP disc ISO.

The port's scripts are MIT-licensed. Upstream-derived patches and the ELF
relocation tool are covered by GPL-3.0. See [component notices](licenses/README.md).

## Disc

Upstream only takes the US release, **UCUS98737** (UMD_DATA `UCUS-98737`,
disc version 2.00, app version 01.01). The European UCES-01473 is a different
binary and is not supported. The decrypted EBOOT from UCUS98737 has SHA-256
`d22f47753ad3db0dab8e263c2e11b6448f6b9f7a7e2a54e49b359d1d6e26792a`.

## Build

```sh
DISC=/path/to/UCUS98737.iso ./build.sh gen   # decrypt the EBOOT, recompile it to C (registers in locals; LOCALS=0: as upstream)
./build.sh host                              # native Linux, headless
./build.sh                                   # the console: armhf, GLES 2, PGO when pgo/ has a profile
PGO=generate ./build.sh                      # instrumented build (profile to /dev/shm/gowpgo)
./build.sh arm-headless                      # armhf without a window (glos/testing/bench.sh)
```

The profile (`pgo/`, made from running the game, so not published) comes from
`glos/testing/bench-gles.sh` with the instrumented build: boot, menu, the warp
into ash_020_town and upstream's level tour, 2600 frames.

`upstream/` is upstream at `c4f9c05` with `patches/` applied. Upstream is
Windows-first, but its POSIX paths (mmap arena, ucontext fibers) build
unchanged on Linux aarch64 and armhf with GCC 14. All 20,328 functions
translate. Patches:

- `0001` `--renderer none`: lists run and vertices are transformed, nothing
  is rasterised. Used to measure the game thread without drawing.
- `0002` the GLES 2 renderer (`runtime/rt_gles2.c`, `-DGOW_GLES2=ON`): upstream's
  `rt_gpu.h` interface (its render-target model: targets per framebuffer
  address and pitch, snapshots for render to texture, stencil in the alpha
  channel) on EGL and OpenGL ES 2.0, on `/dev/fb0` under ARM's driver or a
  Mesa pbuffer for tests. Two threads: the game thread keeps the bookkeeping
  (targets, textures, snapshots), joins consecutive draws with equal state
  (9.9k GE draws a frame in a level: ~280 GL draws) and records commands; at
  each flip they go to a render thread that owns the EGL context and makes the
  GL calls (state set only on change) while the game goes on with the next
  frame (at most one frame behind; read-backs wait for it;
  `GOW_GLES_THREAD=0`: one thread). The raw vertex path: 3D draws go to the
  GPU as the PSP's vertex bytes, decoded, skinned (up to 8 bones), transformed
  and lit in the vertex shader (after glOSports-gtavcs-psp's GLES 2 raw shader,
  MIT, with God of War's light model and secondary colour); through mode,
  morphing, flat shading, sprites and draws reusing the last UV or normal stay
  on upstream's CPU path. The uniform block is rebuilt only after a GE state
  change or a bone or texture matrix upload; a draw whose GE setup did not
  change reuses the previous draw's (texture key, target, GL state). Raw
  draws' vertices and indices go straight into the command chunk. A batch's
  vertices seen in two frames go into a buffer object kept on the GPU (16 MB at
  most; `GOW_GLES_VCACHE=0`: off). A render target written while queued GPU
  work still reads it moves to another buffer of its ring (`GOW_GLES_RENAME=0`:
  off). The GE's display lists run on their own thread from
  `sceGeListEnQueue` until the game syncs (`RT_GE_THREAD=0`: at enqueue;
  `RT_GE_DEFER=1`: at the sync, a test). Upstream's per-primitive statistics
  tables only with `RT_GE_STATS=1`. Diagnostics: `GOW_GLES_RAW=0`,
  `GOW_GLES_DIRECT_RTT=0`, `GOW_GLES_DRAW_SNAP=0`, `GOW_GLES_NODRAW=1`,
  `GOW_GLES_FINISH=1`, `GOW_GLES_FLUSH_EVERY=<n>`, `GOW_GLES_DIAG_CHEAPVS=1`,
  `GOW_GLES_DIAG_CHEAPFS=1|2`, `GOW_GLES_NOPROJ=1`, `GOW_GLES_AUTOMIP=1`,
  `GOW_GLES_TRACE_FRAME=<n>` (that frame's snapshots, writes and render
  commands with their times), `GOW_GLES_KIND_FROM=<n>` (render thread time per
  command kind from frame n, default 1700).

## Linux test (software renderer)

On native Linux (Docker, aarch64), the software renderer boots to the main
menu with no unimplemented HLE calls, and `--warp ash_020_town` plus
upstream's level-tour input plays the level (god mode, 5000 frames, no
aborts, ATRAC music and SAS decode).

## Measurements (console, headless)

`glos/testing/bench.sh none <tag>`: boots, warps into ash_020_town at the menu
(frame 1461), plays the level-tour input, 5000 frames at the default 60 Hz
vblank (one game step per displayed frame). Headless runs are deterministic
and as fast as the host allows. Guest threads are fibers on one host thread,
and GE lists run synchronously on it, so host time per frame is the game
thread's time. `glos/testing/frame-stats.py` takes the frames from 1700 on
(in the level). Build: GCC 14, -O2 (upstream's flags), Cortex-A7 NEON-VFPv4,
no PGO.

| per frame, in the level (3301 frames) | avg | p50 | p90 | p99 |
|---|---|---|---|---|
| game thread, renderer `none` | 117.3 ms | 116.0 | 132.0 | 146.2 |
| of it GE lists (vertex decode, transform, skinning, lighting, clipping) | 100.6 ms | 99.6 | 113.4 | 125.7 |
| of it the game's own code | 16.7 ms | 15.4 | 21.9 | 24.7 |

About 67,700 vertices per frame (max 75,500) and 9,900 primitives, about
1.5 µs per vertex on the CPU. The game code alone fits a 33.3 ms frame (1 of
3301 frames over). The GE's CPU vertex path, which upstream's GPU renderer
also uses (it draws CPU-transformed vertices), takes three times the whole
budget before a single pixel is drawn. So **a GLES 2 backend that only
replaces the rasteriser does not reach 30 fps**: the measured game thread is
about 8.5 fps.

For comparison, on the Mac's cores (Docker aarch64) the same frames take
52 ms with the software rasteriser, of which 51 ms is GE. The game's own code
takes 1 ms.

### The GLES 2 renderer on the console

`glos/testing/bench-gles.sh <tag>`: the same run through `glos-gpu run mali`,
drawn on the screen, started as the player through `appctl`. In-level frames
(1700 on), averages:

| build | frame | GE | game code |
|---|---|---|---|
| CPU vertices, snapshots copied (`glCopyTexSubImage2D`) | 248.9 ms | 230.9 | 17.4 |
| raw vertex path | 215.8 | 197.6 | 17.6 |
| + snapshots drawn into their own framebuffer, whole targets sampled in place | 182.5 | 163.9 | 18.2 |
| + uniform block rebuilt only on change | 149.0 | 130.8 | 18.2 |
| same, `GOW_GLES_NODRAW=1` (no GE draw calls) | 84.1 | 66.6 | 17.5 |
| same, `GOW_GLES_DIAG_NOSNAP=1` (no snapshots, wrong picture: timing only) | 107.0 | 87.0 | 20.0 |
| render thread | 99.0 | 59.6 | 18.0 |
| + a snapshot stays valid until a write overlaps its region | 85.8 | 59.0 | 18.0 |

From the render thread on, the game thread and the render thread run side by
side; the table gives the frame, the GE's time and the render thread's time a
frame. Pairs are alternating runs of one build with a switch, or of two builds.

| change | frame | GE | render thread |
|---|---|---|---|
| a snapshot stays valid until a write overlaps its region | 85.8 ms | 59.0 | 80.1 |
| + targets renamed instead of written under queued reads | 88.5 | 63.2 | 47.5 |
| + the previous draw's setup reused; GE statistics tables off | 76.1 | 49.9 | 60.0 |
| + raw draws written straight into the command chunk | 75.0 | 48.5 | 58.7 |
| + PGO, vs without | 72.6 / 73.0 vs 75.5 / 75.6 | 45.1 / 45.6 vs 48.4 / 48.0 | 65 vs 63 |
| + GL state calls (uniforms, attribute arrays, culling) only on change | 72.6 / 73.7 | 45.4 / 46.2 | 64.4 / 66.7 |
| + vertex buffers kept on the GPU, vs `GOW_GLES_VCACHE=0` | 68.2 / 70.3 vs 72.1 / 73.0 | 42.3 / 45.1 vs 44.9 / 45.6 | 57.7 / 56.2 vs 64.6 / 65.3 |
| + the GE thread, vs `RT_GE_THREAD=0` | 67.4 / 67.9 vs 70.4 / 71.0 | 46.0 / 48.1 vs 45.0 / 46.0 | 67.3 / 67.7 vs 56.0 / 55.7 |
| + target buffers only as large as the part used, vs the build before (67.7 / 68.3) | 53.7 / 55.1 | 43.8 / 44.9 | 52.8 / 54.4 |
| + region targets, vs the build before (53.0) | 50.0 / 50.0 | 42.5 / 42.3 | 48.3 / 48.3 |
| + the flip does not wait for the list (pipe), vs `RT_GE_PIPE=0` | 49.1 / 49.4 vs 50.3 / 52.2 | 43.7 / 44.0 vs 42.7 / 44.7 | 48.8 / 49.1 vs 48.7 / 50.3 |
| + skinning on the CPU (and faster hashes, index loops), vs `GOW_GLES_SOFTSKIN=0` | 50.2 / 51.1 vs 50.7 / 50.5 | 49.4 / 50.3 vs 45.7 / 45.1 | 40.1 / 39.7 vs 50.2 / 50.3 |
| + no per-command timing unless asked, CPU-path draws reuse the last draw's state, vs timing on | 48.8 / 47.7 vs 50.4 / 49.8 | 48.1 / 46.9 vs 49.6 / 49.1 | 37.3 / 37.4 vs 39.6 / 38.7 |
| + a run of PRIM commands as one draw, vs `RT_GE_PRIM_RUNS=0 GOW_GLES_VWORKER=0` | 45.3 vs 51.7 | 44.4 vs 50.9 | 40.8 vs 38.3 |
| + the vertex worker thread, vs `GOW_GLES_VWORKER=0` | 43.5 / 44.0 vs 45.3 | 37.6 / 37.5 vs 44.4 | 43.4 / 43.8 vs 40.8 |

The render thread (~43.5 ms with five busy threads on four cores; ~37 without
the vertex worker) is the limit again, the GE thread 37.6 ms. In the render
thread (frame 1700 on, with `GOW_GLES_KIND_FROM=1700`, which costs it
~2 ms itself): 231 raw GL draws 26 ms, of which `glDrawElements` itself 19 ms,
state and textures 3.7, uniforms 1.3, attribute arrays 1.3; the ~29 CPU-path
draws (the effect passes) 11 ms; one snapshot, two fills, the flip under 1 each.
Runs of different batches drift by ~2 ms (the same build 49.1 and 51.7): pairs
are always alternated within one batch.

The picture matches the software renderer on Mesa (llvmpipe, Docker): mean
difference 2.1-2.5 per channel, 0.1-0.2% of the pixels off by more than 24
(`glos/testing/frame-diff.py`). Changes are checked there pixel for pixel
against the build before (six frames from the menu to the level, with and
without the render thread). All are exact except: sizing the targets changes
~0.4% of a level frame's pixels by 1-3 levels and one or two single pixels
(sparks) by up to 52 (the texture coordinate scale and the clip matrix are no
longer powers of two: rounding); region targets ~60 pixels by 1; skinning on
the CPU 1-8 pixels by 1.

Found on the way:
- The Mali-400 is not the limit: with `glFinish` at each flip
  (`GOW_GLES_FINISH=1`) it had 3 ms of work left. The game thread is.
- With draws, a third of the game thread's samples (`psample`) were in a futex
  wait inside the driver; without draw calls the wait is gone. With ~58
  framebuffer binds a frame the CPU waits for the GPU at each switch back to a
  target with content.
- `glCopyTexSubImage2D` snapshots made the CPU wait for the source target;
  drawing the copy into the snapshot's own framebuffer saved 33 ms.
- Sampling part of another target in place (instead of a snapshot) is wrong:
  a texture clamps or repeats at its own edges (stripes on the floor). Doing it
  only for CPU-path draws whose coordinates stay in [0, 1] saved few snapshots
  (73.7k to 67.0k in 2800 frames, 57.4 to 54.6 framebuffer binds a frame) and
  linear filtering there reads half a texel past the edge: dropped.
- The uniform block cache first missed bone and texture matrix uploads (they
  don't mark upstream's setup dirty; its CPU path reads them per vertex):
  1.3-1.9% of the pixels changed. Keyed on an upload counter since.
- The bloom pyramid: the game reads a 256x256 corner of a 512x316 scratch
  target (`04162000`) and draws the next level beside it in the same target,
  five levels down, each level in several passes that read the same source. A
  snapshot was dropped at any write to its target; each target now remembers
  its last 32 written rectangles and a snapshot stays valid until one overlaps
  its region: 73.7k snapshots to 24.4k in 2800 frames, 57.4 framebuffer binds
  a frame to 21.3. The written rectangle of a CPU-path draw has to follow GL's
  pixel-centre rule: upstream's vertices sit 1/16 pixel right and down, so an
  edge at 384.0625 ends at column 383; counting it as written overlapped the
  next pyramid level and kept most copies.
- Render thread time per command (`GOW_GLES_KIND_FROM`, `GOW_GLES_TRACE_FRAME`):
  one draw into the scratch target right after a snapshot of it took 22.7 ms.
  The Mali-400 tiles: the scene's vertex work starts only when its render pass
  is flushed, at the first switch to another target; drawing into a target
  that queued work still reads (the snapshot) made the driver wait for
  everything queued before it, the scene included. Renaming (the target moves
  to another buffer of a ring of up to 8, started as a GPU copy of the old one;
  ~10 a frame) took the render thread from 80.1 to 47.5 ms a frame.
- Dead ends on that wait: flushing the scene's render pass every 60 or 20 draws
  (`GOW_GLES_FLUSH_EVERY`) so the GPU starts earlier: 90.4 and 125.3 ms (vs
  85.8; the time moved into the draws). A position-only vertex shader
  (`GOW_GLES_DIAG_CHEAPVS`, wrong picture) 79.5 ms; untextured fragments 81.5,
  texture only 85.4: the GPU's vertex and texture work are ~14 ms each.
  `texture2D` instead of `texture2DProj` for non-projective draws 86.1 (no
  change); generated mipmaps for single-level textures (`GOW_GLES_AUTOMIP`,
  changes the look) 83.1: not taken.
- A draw whose GE setup did not change (95% of them) reuses the previous
  draw's `GpuDraw`, texture key, target and GL state while no texture memory,
  palette, vertex type or target changed; upstream's per-primitive statistics
  tables (3% of the game thread) are kept only with `RT_GE_STATS=1`: GE
  59.0 to 49.9 ms.
- Streaming all of a frame's raw vertices into buffer objects
  (`glBufferData` each frame, a ring of 4) is slower: 81.1 / 81.5 vs 75.6 /
  75.8 ms, the render thread 80.6 vs 62.0. Writing GPU memory runs at under
  100 MB/s here; the driver does the same for client arrays at every draw
  (~0.1 us a vertex on top of ~20 us a draw). Keeping batches that repeat
  (model data: skinning and lighting are in the shader) in buffer objects
  filled once is faster: ~160 of ~500 batches a frame come from them,
  `glDrawElements` 32 to 23 ms a frame.
- PGO (trained on the bench run) takes the GE path from 48 to 45 ms. Retrained
  on the sized-targets build: 54.5 / 55.1 vs 53.7 / 55.1 (a tie; the profile
  in use matches the code).
- With the GE thread the render thread spent ~45% of its samples in an `ioctl`
  (waiting for the GPU) and 39% in the driver. GPU work, timing only (wrong
  pictures): a position-only vertex shader 58.1 ms, untextured fragments 56.4,
  both 55.8, vs 67.7. Render targets capped at 480x272 (`GOW_GLES_DIAG_CLAMP`
  then, wrong where more is used) 60.6 vs 68.3: the Mali-400 loads and stores
  every tile of a framebuffer at each switch to it, and a target was as wide as
  the PSP's pitch and as tall as the VRAM after it (the 480x272 screen 512x512;
  effect buffers drawn 128x64 or 32x32 were 1024x317 and 1024x253). A target's
  buffers now cover only the upper left part that is drawn, read (CPU-path
  draws: the texels their coordinates reach, else the whole texture), uploaded
  or shown, in steps of 16, grown before anything goes past them (the new part
  from memory) and shrunk every 64 frames to what the last 64 used when that is
  at most 3/4 (the boot logo is shown from row 240 of the screen's target once).
  In the level: 496x288, 496x288, 448x144, 64x64, 128x64, 32x32.
  `GOW_GLES_TRACE_GROW=1` lists the grows and what asked for them.
- The GE thread: upstream runs a list to completion in `sceGeListEnQueue`;
  the game then runs ~19.5 ms of its code before `sceGeListSync`. With
  `RT_GE_DEFER=1` (each list run at the sync, as late as possible) the frames
  stay identical from the menu through the level, so a list does not read
  memory the game changes in between, and the list can run on a thread of its
  own meanwhile. With 4 busy threads the render thread gets slower (56 to 67
  ms).
- GPU work after that, timing only: a position-only vertex shader 48.4 ms,
  untextured fragments 45.6 (vs ~54.4); texture-only fragments cost as much as
  the full shader, so it is the texture fetches. Generated mipmaps for
  single-level textures (`GOW_GLES_AUTOMIP=1`) 50.6 vs 54.8, but distant
  textures then look filtered where the PSP shows them aliased: an option, not
  on. 16-bit textures where exact: 6 of the first 200 textures fit 565, 5551 or
  4444 without loss: dropped. Vertex shaders specialised per draw (material
  colour sources, texture coordinate source, depth clamp and each light's type
  and mode as compile-time constants, lights unrolled; 168 programs instead of
  149): 56.7 / 56.9 vs 53.7 / 55.1, and up to 1.3 s compile stalls in the
  level: reverted.
- The driver's cost per draw, two more tests: a second 72-vector uniform array
  kept alive in the vertex shader (twice the uniform data): `glDrawElements`
  25.3 vs 24.6 ms a frame, so a smaller block per variant would save under
  1 ms: not done. Texture coordinates in a `vec2` varying of their own for
  non-projective draws (the Mali-400 can fetch such textures before the
  shader runs): 54.2 vs 53.0 (`texture2D` on the `vec3`'s `.xy`: 52.9): no gain.
- The GE thread (`psample`, frame 1700 on): the list interpreter 8%, building
  the raw draws' indices 7%, hashing batches for the GPU vertex buffers 6%,
  texture content hashes 6%, copies ~12% (raw vertices, block transfers),
  waiting for the next list 9%.
- Region targets: a rectangle of a target that is read as a texture and cannot
  be sampled where it is (the draw goes into the same target: the bloom pyramid;
  or its coordinates may leave the rectangle) gets colour-only buffers of its
  own. Draws that stay inside it go there, reads sample it whole, GL clamps at
  its edges as the PSP does at the texture's; anything that touches the area
  without staying inside copies it back into its parent first. A part of
  another target is also sampled where it is when the draw's coordinates are
  linear in the position (quads) and no sample's footprint leaves the part.
  Snapshots: ~9 a frame to 1 (a 128x64 part of a 128x128 region read with
  bilinear samples across its lower edge), framebuffer binds 21 to 12, 4
  regions, none copied back in the run. 53.0 to 50.0 ms.
- The flip without waiting (`RT_GE_PIPE`): with `RT_GE_DEFER=2` (a list run only
  when the next one is enqueued) the frames and the game's statistics stay the
  same, with `RT_GE_DEFER=3` (two lists behind) not: the game alternates two
  list buffers. So the flip no longer waits for the list; the GE thread
  presents the frame after its list, and `sceGeListEnQueue` waits for the list
  before and its flip. One frame more input latency at most.
- Tile traffic, not kept: framebuffers without depth and stencil for the runs
  of draws that use neither, and a real `glClear` before the game's clear
  quads (it clears colour without alpha and depth, never the stencil at the
  frame's start, so only depth could be cleared): 52.1 / 52.4 vs 51.7 / 51.5
  with both off. Kept: `glClear` of the colour before the copy quad when a
  target moves to another buffer of its ring.
- `glos/testing/glbench` (a stand-alone test of the driver, built from
  `glbench.c`): a draw from client arrays costs 12-20 us plus 0.12-0.25 us a
  vertex (more with more bytes a vertex: 12 bytes 0.12, 24 bytes 0.15, 48 bytes
  0.24); from a static buffer object with indices in client memory still
  0.05-0.09 us a vertex (the driver walks the indices); with the indices in a
  static buffer too 7-8 us a draw and 0.01-0.04 us a vertex. Streaming a
  frame's vertices into buffer objects (`glBufferData` or `glBufferSubData`,
  one buffer or a ring) uploads at ~350 MB/s and the draws then cost as from a
  static buffer with client indices: no better than client arrays in sum. A
  72-vector uniform block uploaded before a draw +8 us; texture binds, program
  switches, attribute formats and alignment: nothing measurable. One
  `clock_gettime` is 0.6 us (a system call): the renderer's per-command timing
  was 4 ms a frame of the render thread and is now off unless
  `GOW_GLES_KIND_FROM` is set.
- More from `glbench` (tests 10-18): index buffers refilled every frame are
  no way out (`glBufferSubData` of indices runs at ~20 MB/s; indices written
  through `glMapBufferOES` make each draw walk them at ~130 us a draw of 512
  vertices). Vertices written into a buffer mapped with `glMapBufferOES` (a
  ring of 4 or more: map ~10 us, writes at 350-400 MB/s, also when mapped a
  frame ahead; a ring of 2 blocks 10-70 ms a map) and drawn with `glDrawArrays`
  cost 7 us a draw and 0.01-0.03 us a vertex, as cheap as static buffers with
  static indices. A framebuffer pass (measured without presenting, which paces
  every frame to ~16-18 ms and puts that wait on the first bind): 0.2-0.3 ms of
  CPU, and for a 496x288 target with depth and stencil 0.75-1.9 ms in all (the
  GPU loads and stores the buffers). A context without error checking
  (`EGL_KHR_create_context_no_error`): the render thread 37.9 / 37.1 vs 36.6 /
  38.7 ms: nothing.
- `GOW_GLES_NOFX=1` (set in `start.sh`; `0` there gives the full picture): no post-processing. A draw into an
  off-screen target that samples the screen or a picture made from it is left
  out, as is everything else drawn into such a target and every draw onto the
  screen that samples one (the bookkeeping of what they write stays: targets
  are found by their drawn areas). Off-screen pictures the scene uses as
  textures stay. 177 draws a frame left out, 3 framebuffer binds a frame
  instead of 12: the render thread 27.9 vs 36.9 ms, the GE thread 43.4 vs 48.0,
  the frame 44.1 vs 48.7 (the GE thread still transforms the skipped sprites).
- Skinning on the CPU (`GOW_GLES_SOFTSKIN`): a skinned model is many small
  draws with other bone matrices, and all skinned vertex formats share one
  shader once skinned: 497 raw GL draws a frame to 231, the render thread 50.2
  to 40.0 ms, the GE thread 45.4 to 49.8 (11,300 vertices a frame skinned
  there; those batches change every frame and are not kept in GPU buffers).
- Runs of consecutive PRIM commands: 17.6 primitives each in the level (9,900
  primitives a frame in ~520 runs, none indexed). A run after a raw draw is
  one raw draw (one reservation, one copy or skinning pass; the list's
  bookkeeping stays per command): the GE thread 50.9 to 44.4 ms.
- The vertex worker: the raw path's byte work (the vertex copy, skinning
  straight into the chunk's arena, the indices, the batch's hash and its GPU
  buffer lookup) runs on a thread of its own, 6.7 ms a frame; the GE thread
  44.4 to 37.6 ms. Fills read guest memory until the list's run ends; a block
  transfer into memory that queued fills read makes them read its source
  instead (in the level all vertices and PRIM words sit in VRAM the transfers
  overwrite). It drains at the end of each list, before a chunk is submitted
  and before its memory moves.
- Block transfers that copy what the destination already holds: 1.1% of a
  level frame's ~255 (1.44 MB): nothing to skip.
- Thread placement (the game thread, the GE thread, the render thread and the vertex worker each
  pinned to a core of their own with `taskset`): 43.5 / 44.2 vs 44.6 / 45.5 ms: under 1 ms, not built
  in.
- The GE thread's profile at that point (37.6 ms a frame, a build with symbols): the block transfers'
  `memcpy` 8.6%, the list interpreter 6.4% and its word reads 4.1%, texture hashes 5.8% (every texture
  in use is hashed once a frame: the game may have written it), the CPU path's per-draw and per-vertex
  work ~22% (`rt_gpu_draw` 5.5, `decode_vertex` 3.4, `gpu_vertex` 2.7, `draw_state` 2.1,
  `transform_vertex` 2.0 and smaller ones), waking the vertex worker 5%, waiting 5%.
- GPU work on that build, timing only (wrong pictures): untextured fragments
  (`GOW_GLES_DIAG_CHEAPFS=1`) 33.9 ms a frame, a position-only vertex shader
  (`GOW_GLES_DIAG_CHEAPVS=1`) 37.5, both 34.0 (the GE thread 33.2 then), vs 44.8: 11 ms of the frame
  are texture fetches and 7 ms the vertex shader. `texture2D` for non-projective draws
  (`GOW_GLES_NOPROJ=1`) 44.7 vs 45.1: nothing.
- The CPU path's draws in the level: 525 a frame, all in runs of PRIM commands with nothing between
  (316 through-mode strips of ~8 vertices in 11 runs: the effect passes, drawn as grids of strips;
  196 lit quads without normals in 20 runs; 9 clear strips in one). A run goes to the renderer as one
  draw (`rt_gpu_draw_run`) where each of its draws alone would be treated the same: a texture from a
  render target is judged draw by draw (a grid with rounded coordinates is linear strip by strip
  only), and a run that would not be sampled in place by all of them is drawn in halves, down to
  one by one; fills repeated in 16-bit targets, a clear's stencil value and draws that read what
  the run wrote keep their draws apart. Same pictures; `RT_GE_CPU_RUNS=0`: 44.2 / 45.3 vs 43.8 /
  44.7 ms, the GE thread 39.7 / 39.9 vs 38.2 / 39.5.
- Raw vertices streamed into mapped GPU buffers (six of 4 MB, `glMapBufferOES`, written by the vertex
  worker, drawn with `glDrawArrays`: strips joined by repeated vertices, no indices, the CPU path's
  batches too): the render thread 35.8 / 35.2 vs 44.0 / 44.3 ms, the frame 41.6 / 41.6 vs 44.3 / 44.6
  (`GOW_GLES_STREAM=0`); the GE thread (40 ms) is the limit again. CPU-path batches from client
  memory (`GOW_GLES_STREAM_CPU=0`): render thread 38.6.
- Generated mipmaps for single-level textures (`GOW_GLES_AUTOMIP=1`, the nearest level, not the
  default: the look changes) with the level picked moved by `GOW_GLES_MIPBIAS`: on the build before
  streaming 38.5 (no bias), 39.1 (-0.5), 40.1 (-1) vs 43.8 ms; with streaming 37.6 (-0.5) and 38.5
  (-1) vs 41.6, the render thread 30.7 and 32.7. With -1 the menu frames are the same pictures and
  half of a level frame's pixels differ.
  `start.sh` sets `GOW_GLES_AUTOMIP=1` with no bias (the renderer's own default stays off);
  `GOW_GLES_AUTOMIP=0` there gives the exact picture back.
- The first level (`WARP=att_010_stern` for `glos/testing/bench-gles.sh`; the player's own session
  there: 23.2 fps) with mipmaps: 46.1 ms a frame, the render thread 44.4, 17 framebuffer binds a
  frame. No effects (`GOW_GLES_NOFX=1`) 37.0, fragments colour only 37.4, vertex shader position
  only 42.6. Per command kind: 4 snapshots a frame took 15.3 ms. Two of them copy 64x64 parts of
  a small target in the middle of the scene's pass (the first draw that uses them comes 64 draws
  in): the GPU finishes the scene so far, and loads its colour, depth and stencil again afterwards.
  A snapshot that had to be made in the middle of a target's pass is now made before that target's
  first draw in the following frames (`GOW_GLES_PRESNAP=0` off; one that goes unused is not made
  again for 64 frames): the render thread 25.1 / 25.3 vs 44.5 / 44.6 ms, the frame 36.8 / 37.4 vs
  46.2 / 46.4 (the GE thread, 34 ms, is the limit there now), framebuffer binds 16.0 to 14.3; the
  frames on the host are the same (4 of 4; the town's 5 too). The town scene has no such snapshot:
  36.4 vs 36.4.
- Depth and stencil dropped with `glDiscardFramebufferEXT` at every switch away from a target
  (`GOW_GLES_DIAG_DISCARD=1`, timing only, wrong picture): the render thread 25.3 vs 25.1 ms in
  the first level. Nothing to gain from telling the driver which buffers it may drop.
- Movies (sceMpeg, 480x272 H.264 at 29.97 pictures a second, 2.7 Mbit/s). Measured on the opening
  movie in real time (`glos/testing/movie-gles.sh`, 300-frame stretches): 33.8 to 78.8 ms a frame
  with single frames of 0.65 to 2.7 s, 1,617 virtual-time skips (34.9 s), the process growing from
  56 to 128 MB in steps (one run used up the console's memory). Cause: decoding and converting a
  picture took the game thread about 16 ms where the PSP's call takes 5.4 ms; the game's player fell
  behind its sound and caught up by decoding runs of pictures it never showed, each a 0.5 MB
  upload queued for the render thread. Now the next picture is decoded and converted by a worker
  thread while the game goes on (`RT_MPEG_AHEAD=0`: on the calling thread): 33.4 ms in every
  stretch but one (35.1, one 0.36 s frame), 28 skips (0.6 s), 60 MB throughout; the frames on the
  host are the same as with `RT_MPEG_AHEAD=0 RT_MPEG_SCALAR=1` (5 of 5). Smaller parts: OpenH264's NEON routines in the ARM build
  (`cmake/openh264-v2.6.0-arm.sha256`) and the colour conversion in NEON (`RT_MPEG_SCALAR=1`:
  the plain loop; same pictures): 343 pictures with sound in 4.91 s against 5.66 s
  (`--movie-test`; the decoder's time is mostly entropy decoding at this bitrate).
  `GOW_GLES_MEMLOG=<n>`: textures, process and system memory every n frames.
- `GOW_GLES_FPS=1` (set in `start.sh`): presents a second, counted over whole seconds, drawn top left
  as the other goodluckOS ports draw it (5x9 font at 2 pixels a dot, scissored clears, in the black bar
  above the picture).
- The vertex worker polls its ring for a while before it sleeps (`GOW_GLES_VW_SPIN_US`, default 200)
  and hashes the textures the last frame used at the first list after a flip (`GOW_GLES_PREHASH=0`
  off; `gpu_texture` takes a result that is ready and whose pages were not written since): frame
  41.0 / 42.1 / 42.0 vs 42.2 / 42.7 ms with both off, the GE thread 37.7 / 38.6 / 39.3 vs 40.7 / 40.9,
  the render thread 38.8 vs 36.5 (it pays about what the GE thread gains). Waits of 50 and 1000 us:
  42.1 and 41.7: no difference.
- Block transfers' copies on the vertex worker (a transfer that is one run of bytes with no render
  target at either end becomes a job in the fills' queue; the GE thread reads such memory through
  the transfer's source or drains first; the list's words are read through a host pointer per
  stretch): 41.5 / 41.6 vs 42.5 / 42.8 ms with `RT_GE_XFER_WORKER=0`, the GE thread 37.5 / 37.4 vs
  40.1 / 40.0.
- PGO retrained on that build: 40.4 / 40.9 vs 41.5 / 41.6 ms, the GE thread 35.8 / 36.0, the render
  thread 37.3 / 37.8. With generated mipmaps 38.0 (bias -1) and 36.7 (-0.5); with those and
  `GOW_GLES_NOFX=1` 33.7 (GE thread 29.1, render thread 29.9).
- `GOW_GLES_VSYNC=0` (swap interval 0): 40.8 vs 41.0 ms, and the frame times are spread evenly, not
  in steps of the display's refresh: the swap does not hold frames back. The frame is ~4 ms longer
  than either thread's time: a frame is handed to the render thread whole, the two stages are equal
  on average, and each waits for the other in the frames where it is the faster one (the recording
  side waits for the render thread 8.8 ms a frame over a whole run).
- A profile of that build: `reach` (the texels a CPU-path draw's coordinates reach) was 8% of the GE
  thread: a split run computed it again for every half. Kept per draw of the run now: 39.6 / 39.6 vs
  40.4 / 40.9 ms, the GE thread 33.3 / 33.6 vs 35.8 / 36.0 (the render thread, 38, is the limit;
  36.2 ms with mipmaps, bias -1).
- CPU time by thread, per frame of 42 ms (`/proc/<pid>/task/*/stat` over 20 s of the level): game
  thread 33 ms, GE thread 34, render thread 33, vertex worker 26, the driver's thread 10. The game
  thread alone needs ~18 ms a frame (headless): the threads slow each other down, so work moved to
  another thread gains less than its share of a profile.
- The bench runs on virtual time: every displayed frame is one 60 Hz refresh to the game, so at 40 ms
  a frame the game plays at 41% of its speed. Upstream keeps the wall clock in step and skips
  virtual time ahead only in its SDL window and only above 60 Hz (`rt_host_idle`); the console
  build has no pacing yet.
- Real time on the console (`--window` in a GLES 2 build: no SDL window; SDL3, linked statically
  without a video backend, gives the gamepad, sound through ALSA and the clock): when the host is a
  refresh or more behind, the threads waiting for a vblank or a frame slot are held that many
  refreshes longer, so the game keeps its speed and shows fewer frames (`RT_HOST_SKIP=0`: slow
  motion). Upstream's virtual-time skip at 60 Hz was capped by the queued sound and gave 0.77 of the
  speed with underruns. The level tour in real time (`glos/testing/play-gles.sh`): 24.2 fps muted,
  23.5 with sound, 26.9 with mipmaps (bias -1), the game at 0.99 of its speed; 6 device underruns in
  75 s with sound, all in the first 40 s of game time. The game steps in whole refreshes (33 or
  50 ms at ~41 ms a frame).
- The asynchronous framebuffer pan of the PSP GTA ports (`fbpan.so` as `LD_PRELOAD`): 40.1 / 40.5 vs
  40.4 ms: a tie, not used.
- A frame handed to the render thread in parts (`GOW_GLES_PARTS=1`, not the default: ~3 chunks a
  frame, 32 stream buffers of 0.75 MB): the render thread's wait for commands goes to 1.1 ms a
  frame, but its own time from 37.1 / 37.2 to 38.6 / 38.6 ms: frame 39.8 / 40.3 vs 39.8 / 40.5, a tie.
  Parts of 384 KB: 40.9; of 1536 KB: 40.5.
- The render thread is bound by the GPU, not by the commands' CPU cost: per command (timing on) the
  231 raw draws take 23 ms, ~80 us each at the median (glbench: 7 us a draw from a buffer), spread
  over all of them: the driver waits for the GPU inside the draws (25% of the thread's samples are
  in its `ioctl`). 8% of the thread is `_mali_mmu_virtual_address_range_allocate` (a walk through a
  list of the driver's memory ranges at every allocation); 400 or 1,500 more textures kept alive
  (a diagnostic, removed) change nothing: 40.7 / 40.3 vs 40.9 ms. A level frame binds the screen's
  target three times (the scene, then twice more after effect passes that read it) and renames it
  twice.
- Joining more draws: of ~485 batch splits a frame in the level, 180 change the
  vertex format and the uniform block, 121 the GL state and the block, 66 the
  state only, 27 all, 91 the block only, and those mostly in the bone matrices
  (consecutive skinned draws with other bones). Joining them needs a bone
  palette per vertex: not done.

### The first level, thread by thread

The first level's bench (`WARP=att_010_stern`, frames 1700 on, generated mipmaps as `start.sh` sets
them) is three loads: the deck (frames 1700-1900: 6,600 PRIM commands and ~62,000 vertices a
frame), a fight with several enemies (2000-2250: up to 9,600 PRIMs and 80,000 vertices) and the
deck again from another place (2250-2400). Averages of two alternating runs each; "fight" is the
middle part.

- What the lists are made of there: 54,000 commands a frame, 27,000 of them bone matrix words
  (2,200 matrices), 8,200 `FF`, 2,700 calls into short pieces the game copies into the list with
  block transfers (63 transfers, 0.8 MB a frame), 17,000 vertices skinned on the CPU. The CPU path
  takes 330 through-mode draws (3,100 vertices: the effect passes) and 130 lit quads without
  normals (particles).
- The vertex type changes between draws of one state ~240 times a list (the first command to make
  the setup stale in 239 of 310 cases), and every change built the whole setup again. Of the type
  the setup only takes through mode, whether there are texture coordinates and whether there is a
  colour: a change within these keeps it (`RT_GE_VT_CLASS=0` off; 72 new setups a list instead of
  310), and the uniform block keeps its state part (matrices, material, lights) across vertex
  types. With the texel reach of a CPU-path draw dividing once per vertex and the bone matrix
  words taken in a loop of their own: 36.2 / 36.5 vs 36.5 / 37.2 ms, the GE thread 33.9 / 34.0 vs
  34.7 / 35.4.
- The game thread used 38 ms of CPU a frame there (41.6 ms frames): as much the limit as the GE
  thread. Its profile: the VFPU interpreter 17% and more (every VFPU instruction of the generated
  code was a call that decoded the instruction word again), the HLE scheduler 7% (several walks
  over a table of 4,096 kernel objects per thread switch and per semaphore signal), the binary
  search for indirect calls 3%, sound mixing 4.5%. Now the interpreter is a header
  (`runtime/rt_vfpu_inl.h`) inlined at each of the generated code's 1,332 VFPU instructions,
  where the instruction word is a constant and the decoding folds away (`-DGOW_VFPU_INLINE=OFF`:
  calls; `--vfpu-selftest` passes either way); the scheduler's walks end at the highest object in
  use; indirect calls remember the last function per slot. 35.1 / 35.7 vs 37.0 / 36.7 ms; CPU a
  frame by thread 27.7 (game), 7.7 (the driver's), 24.0 (render), 29.1 (GE), 29.5 (vertex worker,
  polling included) at 37.2 ms frames, where it was 38.0, 7.3, 21.5, 33.4, 31.8 at 41.6.
- The threads slow each other. With every draw skipped from list 1700 on (`RT_GE_DIAG_NODRAW=1`,
  timing only) a frame is 18.1 ms: the game thread alone. The list interpreter without a draw
  still takes 6.9 ms of the GE thread. That is instructions, not memory: asking for the list's
  lines ahead of the read (prefetch) 6.89 vs 6.97 ms and 35.4 vs 35.1 with draws, for the target
  of the next call 7.2 vs 6.8 and 35.7 vs 35.7 (both removed); every list interpreted twice
  (`RT_GE_DIAG_TWICE=1`) 13.0 ms. Sampled per instruction (`PSAMPLE_BLOCK=4` for
  `goodluckOS-tools`' `psample`) the time is spread over the whole loop.
- CPU skinning (`soft_skin`) was more than half of the vertex worker, and the GE thread waited for
  the worker at the end of every list (~7 ms of its frame in the fight). From the GCC vector type
  the compiler had made scalar code, every lane of the blended matrix moved through a core
  register for every vertex. With NEON spelled out (`RT_SKIN_PLAIN=1`: the plain loop): 33.1 /
  34.1 vs 35.5 / 35.6 ms. Before that, the blended matrix kept while a vertex has the previous
  vertex's weights (45% of the vertices; 3.15 weights a vertex, 2.15 of them not zero): 34.1 /
  35.4 vs 35.2 / 35.8. Positions and normals converted in NEON registers, a table for 8-bit
  weights: 32.9 / 33.5 vs 33.2 / 33.2, a tie, kept.
- Not position-independent (`build.sh`; `PIE=1`: the compiler's default): a global is read at its
  address, not through the offset table. 32.4 / 33.3 vs 33.4 / 33.7 ms.
- The worker far behind (more than 48 jobs, `GOW_GLES_VW_SHARE`): the GE thread makes the fill
  itself; the newest job depends on nothing queued. 32.8 / 33.1 vs 33.9 / 33.7 ms, the fight 36.5
  vs 38.3, the wait for the worker 0.1 vs 2.3 ms a frame; with 16 jobs 33.6. In a drain the GE
  thread also takes fills from the newest down while the worker goes on from the oldest
  (`GOW_GLES_VW_STEAL=0` off), but not past a block transfer's copy: a fill queued before a
  transfer may read what the copy overwrites, and the copies run in the order queued. Without
  that bound it was 33.7 / 34.0 vs 34.3 / 34.6 (not safe); with it few fills are left to take.
- A through-mode strip, list or fan straight to GPU vertices (`through_prim`,
  `RT_GE_THRU_FAST=0` off): the generic stages (decode, transform, triangle assembly, the GPU
  vertex made again for every triangle a vertex is in) took a fifth of the GE thread for 3,100
  vertices a frame. 32.3 / 32.6 vs 33.1 / 33.0 ms, the GE thread 28.9 / 29.8 vs 30.8 / 30.6.
- A draw the raw path cannot take (lit without normals: the particles, each a draw of its own) is
  turned down before its state is put together for it: 32.5 / 32.5 vs 32.7 / 32.8 ms.
- The render thread allowed two frames behind instead of one (`GOW_GLES_BEHIND=2`): 32.7 / 32.5 vs
  32.5 / 32.5, nothing; not the default. At this point the three stages are level (game thread
  ~28 ms of CPU a frame, GE thread ~29.5 ms, render thread ~28.5 ms) and a frame is ~3 ms longer
  than the slowest of them.
- PGO trained again on that build (both bench scenes): 32.1 / 32.3 vs 32.8 / 32.7 ms, the GE
  thread 28.4 / 28.7 vs 29.9 / 29.9; by part of the run: the deck 27.1 / 27.7, the fight 35.3 /
  35.6, the deck again 31.4 / 31.4 ms.
- What slows the CPU threads is the GPU at work. CPU time a frame on the deck with the GL draw
  calls left out (`GOW_GLES_NODRAW=1`: everything else as it is, the lists recorded and handed to
  the render thread): game thread 19.8 ms where it is 28.8, GE thread 22.7 where it is 32.8,
  vertex worker 19.0 where it is 24.6. The same instructions take ~40% longer while the GPU
  draws: it shares the memory with the CPU. So GPU work costs twice, its own time and the CPU
  threads'. On that build, timing only (wrong pictures), the whole run: no effect passes
  (`GOW_GLES_NOFX=1`) 27.6 ms (the deck 24.0, the fight 30.9; the GE thread 19.2 on the deck where
  it is 24.3), fragments without texture fetches (`GOW_GLES_DIAG_CHEAPFS=1`) 30.5, texture only
  (`=2`) 31.0, depth and stencil dropped at every switch away from a target
  (`GOW_GLES_DIAG_DISCARD=1`) 32.9, no generated mipmaps (`GOW_GLES_AUTOMIP=0`, the exact
  picture) 33.4, against 32.1. The level's textures are CLUT4 and CLUT8 with 32-bit palettes
  (decoded to RGBA8888: nothing smaller holds them exactly).
- In real time with sound (`glos/testing/play-gles.sh`, `WARP=att_010_stern`; by game time, two
  runs each): the deck 37.9 / 36.0 fps where the build before this section had 32.3 / 32.2, the
  stretch with the fight 25.6 / 23.9 where it had 21.4 / 21.6, the deck after it 29.1 / 26.2
  where it had 23.9 / 23.6; the game at its speed in all of them. In the fight itself a frame is
  37-42 ms (the GE thread 34 ms: the sound's work comes on top of the bench's). About a second
  before it the level plays a full-screen effect (ordinary draw counts; more effect draws,
  snapshots and target copies a frame) during which the render thread takes 36-46 ms a frame in
  the bench and 45-55 ms in real time.
- A second vertex worker for the fills the GE thread makes itself when the first is behind
  (`GOW_GLES_VW2=1`, a ring of its own; a block transfer's copy waits for a fill of it that reads
  where the copy writes: never in these runs): 31.9 / 33.1 vs 32.0 / 32.4 ms, the GE thread 26.9 /
  28.1 vs 27.8 / 28.4, the render thread 29.9 / 30.1 vs 29.2 / 29.1. A tie, not the default: the
  frame follows the render thread now, in every part of the run (the fight: render thread 32.4,
  GE thread 30.4-31.9, frame 34.8-36.1).
- Ties, kept (each takes work away that the counters show): commands that are only stored
  bypass the interpreter's switch, a return goes back to its caller's stretch of the list without
  a lookup (`RT_GE_RET_SEG=0`; list stretches looked up 2,893 -> 1,680 a list), the worker ring's
  two counters on cache lines of their own, a strip's join vertex read by the worker instead of
  copied by the GE thread (`RT_GE_JOIN_LAZY=0`), a GPU vertex made once per source vertex on the
  CPU path's other draws: together 32.5 / 33.5 vs 32.9 / 33.3 ms.
- No difference: how long the worker polls an empty ring (`GOW_GLES_VW_SPIN_US` 0, 40, 200: 34.4
  / 33.9, 33.9, 33.5 / 34.0): in the fight it has work 82% of the time. CPU time there, of the
  wall time: game thread 75%, GE thread 75%, render thread 68%, the driver's thread 23%.
- All frames compared on the host (Mesa) stayed the same through all of this: the first level's 6
  and the town's 6.

- Where the GPU's time goes, pass by pass (`GOW_GLES_FINISH=2`: a `glFinish` at every switch away
  from a target, so `GOW_GLES_TRACE_FRAME=<n>` shows a pass's GPU time at the next pass's first
  command; a deck frame): the scene's pass 25.5 ms for 72,000 vertices in 85 GL draws; each pass
  of the bloom chain after it (9 switches among the screen and targets of 256, 128 and 64 pixels)
  1-3.4 ms, the five small passes before the scene (two fills, 64x64 targets) 1-1.5 ms each, a
  good part of that the finish itself. The scene's pass with a position-only vertex shader 16.8
  ms, with fragments that only take the colour 20.7, with both 11.6: the floor for this geometry.
- The raw vertex shader by variant, vertices a frame (the report's "raw vertex shader variants"):
  most are lit with no light on (the world: vertex colour times the ambient), a sixth with 3
  lights. For those the shader still worked out the world normal and position and, for every
  vertex, which material colours come from the vertex colour (mod and floor of a uniform). Now a
  variant leaves out what it does not use, the material's sources and the depth clamp are the
  variant's (key bits), the second colour is only passed on (and added in the fragment shader)
  where the lighting makes one, the fog factor only with fog: the scene's pass 21.7 ms; 31.1 /
  31.9 vs 32.0 / 32.4 ms a frame (the deck 26.4 / 26.5 vs 27.2 / 27.6, the fight 34.2 / 35.5 vs
  35.1 / 35.8); same frames on the host. A 4444 vertex colour taken as its two bytes (two mods
  less): the scene's pass 21.9, nothing.

- The lights of the raw vertex shader: 3.6 ms of the scene's 21.8 ms on the GPU
  (`GOW_GLES_DIAG_NOLIGHTS=1`: compiled out, timing only), 2.0 of them the specular part (`=2`).
  The shader tested each light's kind (directional, point, spot; diffuse, specular, powered) per
  vertex from the block, so every vertex went through every kind's arithmetic. Now a light's
  part of the shader is written for its kind (`raw_light`; the kinds are a second key of the
  variant, 4 bits a light): the scene's pass 20.5 ms, same frames on the host; 30.5 / 31.7 vs
  31.2 / 31.4 ms a frame, a tie, kept. The lights that are left cost 2.4 ms; a half vector per
  draw instead of per vertex (not the same bits from the CPU) would take a part of that: not done.
- No effect passes on that build (`GOW_GLES_NOFX=1`): 26.0 ms a frame, the deck 22.5, the fight
  28.2, the deck after it 25.9.

### The game thread: the PSP's memory at its own addresses, the mix on a worker, the 30 fps cap

`start.sh` runs with `GOW_GLES_NOFX=1` and `GOW_FPS_CAP=30`. Measured on the first level without
the effect passes; the game thread's CPU time is the process's first thread between frames 1700
and 2300 of the bench (every guest thread runs on it), two alternating pairs each.

- **The PSP's memory at its own addresses** (`runtime/rt_identity.c`, `IDENTITY=0 ./build.sh`
  builds without; from `glOSports-gtavcs-psp` 0019, in C). RAM (64 MB at `0x08000000`) and VRAM
  are mapped at their guest addresses as the user, uncached and kernel mirrors of two files in
  `/dev/shm`, the scratchpad at `0x00010000`, and the executable is linked at `0x10000000`,
  clear of them. A load in the generated code is then one host load with the guest's own base
  register and offset; the arena needed its base read from a global (again after every guest
  store, which may alias it), a mask and an add. Game thread 22.27 / 22.26 / 22.07 →
  19.27 / 19.31 ms a frame. The runtime's own accesses keep the mask, and its accesses to the
  first page go to a block of zero pages (libc or the GL driver may do the reading). The fault
  handler keeps what the arena gave for free: another mirror is mapped when touched, any other
  address gets zero pages, and what cannot be mapped (the first page, the kernel's part) is
  emulated at the faulting Thumb-2 load or store (a load reads zero, a store is dropped).
  `RT_IDENTITY_SELFTEST=1` runs every form through it at start (passes on the console);
  `[identity]` lines name the first 16 such accesses (the game reads address 4 once at boot).
  Six frames of the level have the same checksums on the console with and without.
- **The SAS mix on a worker thread** (`RT_SAS_WORKER=0`: on the calling thread). `__sceSasCore`
  charges its caller the mix's time as a delay; the worker mixes during that delay and the
  caller takes the result when it wakes; every other `__sceSas` call waits for a mix in flight.
  The delay is computed from the voices playing before the mix (upstream: after it). Game thread
  18.71 / 18.22 against 18.92 / 19.01 ms.
- **sceAtracDecodeData's decode on a worker thread** (`RT_ATRAC_WORKER=0`: on the calling thread),
  the same way: the call charges its caller 2.3 ms as a delay, the worker decodes the packet
  during it (a whole frame decoded straight into the game's buffer; not the frames skipped after
  a seek or a partial one), every other `sceAtrac` call waits for a decode in flight. Game thread
  17.85 / 17.79 against 18.54 / 18.62 ms. With both workers the recorded sound (`--wav`, 34 s of
  the level) has the same checksum as with both off.
- **`-O3` for the generated sources** (`GEN_OPT=-O3 ./build.sh`; `glOSports-gtalcs-psp` 0027):
  nothing here, 20.66 against 20.51 ms a frame without drawing, 25.73 against 25.58 with. Not set.
- The bench's frame does not change with these (25.8 / 26.4 against 26.0 ms): it follows the GE
  and render threads. The game thread's time is what real play with sound and the cap run on.
- **`GOW_FPS_CAP=<n>`** (the flip's wait, `rt_hle.c`): the frame slot is a whole number of
  refreshes (30: two, 33.37 ms) and ends 10 us before a refresh. Real-time runs
  (`play-gles.sh`, sound on), frames a second over 4 s stretches of game time:

  | | stretches of the deck |
  |---|---|
  | no cap | 30–42, frames of 19–38 ms (the game's step alternates between one and two refreshes) |
  | first form (a slot of 1/30 s, lateness as upstream) | 20–30, frames of 33 and 50 ms mixed |
  | as it is now | 30.0, frames of 32.5–34.5 ms; 80 s without a stretch under 29.9 after the level's loading |

  What was wrong with the first form, found with `RT_FRAME_LOG=<file>` (a line per flip: virtual,
  wall, CPU and slept ms, the CPU split between the slot's wait and the frame's work):
  - `rt_host_idle` took "the host is behind" from the earliest wake of any thread. Virtual time
    stands still while the game works, so a sound thread's wake is in the past by the frame's
    whole work: a frame that worked for more than a refresh (17 ms) but was in time for its
    two-refresh slot got a refresh added. With the cap, lateness is now measured at the end of
    the slot the flipping thread waits for (`k_vblank_wake`); late by less than a refresh is left
    alone, by more is held in whole refreshes as before, and after a hitch of over 100 ms the
    lost time is dropped. Without the cap nothing changes.
  - a slot of 1/30 s drifts against the refreshes (33.33 against 33.37 ms).
  Not it: the sound (a muted run the same), the CPU clock (`scaling_cur_freq` 1008 and 1104 MHz
  in the same shares with and without the cap), waits for the GE thread (none with the cap: the
  report's "the game thread waited for the GE thread" line). Holding a late frame by exactly the
  time it is late instead of whole refreshes (`RT_HOLD_FINE=1`, removed): 21.5 fps.
  Not measured: the fight under the cap in real time (the replayed input did not reach it in
  the capped runs).
- The right stick evades (upstream: L + R + the direction): the direction now goes to the game at
  full deflection, whatever part of its range the stick reaches.
- **Guest registers in host locals** (`recomp/emitc.py`, `recomp.py --locals`; `LOCALS=0 ./build.sh
  gen` generates as upstream; the idea of `glOSports-gtalcs-psp` 0033–0035). Upstream keeps every
  register in the context (`c->r[n]`), and a guest store may alias the context as far as the
  compiler can tell (`restrict` on the context pointer changes nothing: 8,093 against 8,058 loads
  in one unit), so registers were read again after each store and written at each assignment.
  Now a function's registers are locals: loaded from the context at the first read where the
  local is not known to hold the register, written back where a block ends (before a branch,
  jump, label, return) and before a call; after a call none is known. Which locals hold their
  register at a label is a forward dataflow over the function (those that do on every way in), so
  loops keep theirs. A trap, a conditional call and a VFPU instruction that moves a general
  register keep the context and sync around themselves; a VFPU load or store flushes its base
  register. One unit of 150 functions: loads 8,093 → 5,869, stores 8,779 → 7,191, instructions
  29,681 → 26,417. Game thread 17.29 / 17.41 against 18.18 / 18.03 ms (with the profile
  trained again on the new code, both scenes). The six frames and the recorded sound of the
  level have the same checksums as before.
- **Changed registers kept across branches, FPU registers in locals too** (`XBLOCK=0` / `FPR=0
  ./build.sh gen` generate without one or the other; `recomp.py --locals-flush-at-blocks`,
  `--locals-no-fpr`). The first version wrote every changed register back where a block ends.
  Now a changed ("dirty") local is written back before a call, a return or a jump out of the
  function, and on a way into a label only if some other way in does not have it dirty (a second
  dataflow, up from "none": dirty at a label is what is dirty on some way in and valid there), so
  a loop without calls does not touch the context. The FPU registers (`c->fpr[n]`) are `RtFpr
  fN` locals by the same rules; the GTA recomps had the first part from the start (their
  generator places loads and stores per edge), not the second. In the generated code `c->fpr[n]`
  appears 72,852 times against 218,419. Game thread, first level, effects off as installed
  (`GOW_GLES_NOFX=1`): 16.94 / 17.07 ms with both, 17.24 / 17.21 with the first part only, 17.31
  before (each with its own profile); with the effects on 19.19 / 18.78 against 19.70 / 19.90,
  in the town 19.55 / 19.82 against 20.20 / 20.18. The six frames and the recorded sound of the
  level have the same checksums; a 2,800-frame run of the town on the host build draws the same
  six frames as before.
  Tried in `glOSports-gtalcs-psp` as well (its README).
- **Textures under a write watch instead of a hash each frame** (`GOW_GLES_TEXWATCH=0` and
  `RT_WATCH=0`: off; `runtime/rt_identity.c`, `gpu_texture`). The texture memo went stale at every
  flip, because the game may have written any texture, so each texture in use was hashed in full
  once a frame (36 a frame in the first level: 27 ahead on the worker, 9 at the draw). The GTA
  recomps know what was written from a mark at every guest store (`glOSports-gtalcs-psp` 0043);
  here that would put a shift and a byte store into every store of the generated code. Instead
  the pages of a hashed texture are mapped read-only in every mirror of RAM, the first store to
  one faults, the handler makes its 64 KB block writable again and the store runs. While no
  store has come the memo holds across flips. A page written again right after it was watched
  four times in a row (a texture that shares it with something the game writes each frame) is
  left alone for 600 frames, and its textures are hashed as before. A file read is the kernel's
  write: on a read-only page it fails instead of faulting. `io_read` makes its range writable
  first and keeps its pages out of the watch until the read is done (`rt_watch_write`,
  `rt_watch_write_end`: the renderer may ask for a watch on one of them meanwhile); the GL
  read-backs and the save data go through the runtime's own buffers. The level: 22.2 textures a
  frame kept without a hash, 0.6 hashed, 49 write faults in 2,400 frames (real time, 80 s: 36.2
  kept, 1.1 hashed, 59 faults). Frame 24.72 / 24.73 against 24.90 / 24.92 ms in the same binary
  (the slowest tenth 30.9 / 31.5 against 31.8 / 31.9), the town with the effects 36.77 against
  37.23; with the profile trained again 25.26 / 25.28 against 25.53 / 25.69 for the build
  before. With every texture taken as unchanged (an experiment, not kept) it was 24.66 / 24.41
  against 25.06 / 24.87: the most there was to gain. Same six frames, same sound.
  The GTA recomps took the watch in place of their per-store marks
  (`glOSports-gtalcs-psp` 0057): there it is the game thread that gains.
- The rest of the GTA recomps' list, checked and not carried over:
  - NEON forms and prefix-free forms of the VFPU instructions (`glOSports-gtalcs-psp` 0036,
    0042): the level runs 10,400 VFPU instructions a frame in the town and 15,000 in the first
    level (counted over 2,800 frames on the host), 40% of them moves between a register and
    memory or a general register. They are inlined with the instruction word folded already;
    what a vector form could take off them is below what the bench resolves.
  - Meshes under n pixels not drawn (0045): there it is added to the off-screen test of the
    bounding boxes the game sends. This game sends none (`BOUNDINGBOX` and `BJUMP` are not among
    the commands its lists use), and a raw draw's vertices are not transformed on the CPU.
  - The texture upload thread (0037, opt-in there and a wash): 253 uploads in 2,400 frames.
  - Shader variants warmed at start (0037): with the binaries on disk a program costs about 1 ms
    where it first appears (71 loaded in 75 ms); not a frame.
- **Program binaries on disk** (`GOW_GLES_SHADER_CACHE=<directory>`, default `shader-cache` in the
  game folder, `0`: off; `GL_OES_get_program_binary`, from `glOSports-gtalcs-psp` 0038). A
  program is named by a hash of its sources and attribute layout; a binary the driver does not
  take is compiled and written again. The first level's 47 programs: 736 ms compiled and linked
  the first time, 33–39 ms loaded after that (1.5 MB). This is start-up time and the hitch when
  a variant first appears, not the frame rate. The folder is made by the game and is not part of
  a release.
- In all: the game thread 22.2 → 17.0 ms a frame in the bench. With the cap and a heavier stretch
  (8,600 draws a frame) in real time: 29.8 fps over 4 s, frames of 27–39 ms.

Next: the bench's fight is at ~34.5 ms a frame and has to lose 1.2 ms more for 30 fps with every
effect on; the deck is at 26 ms. The frame follows the render thread, which waits for the GPU, and
the GPU's work also slows the CPU threads: what is left is GPU load. Of the scene's 20.5 ms on
the GPU 11.6 are there with the smallest shaders (60,000 triangles a frame, a fifth of them the
joins between strips); the fragments' texture fetches are ~5 ms, the lights 2.4. The effect
passes are 5 ms of the frame with all they bring. On the CPU side, for when the GPU has less to
do: the texel reach and the span of a CPU-path draw computed over its triangles' vertices (7% of
the GE thread), the second vertex worker, the sound's mixing off the game thread (4.5% of it).
