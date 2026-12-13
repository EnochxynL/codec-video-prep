# Equivalence with the published wheel

This repository is a fork of [YunyaoYan/codec-video-prep](https://github.com/YunyaoYan/codec-video-prep)
with Windows build tooling added under `tools/msys2/`. No decoder, python or patch
file is modified; the scripts run the same recipe as `build_pixel_ffmpeg.sh`.

Goal of the check below: show that a build from this tree reproduces the artifacts
produced by the published `codec-video-prep` wheel.

## Result

| Configuration | Wheel (Linux, WSL) | This tree (Windows) | Match |
|---|---|---|---|
| `thread_type=frame` | 36 canvases | 36 canvases | 36/36 identical, positions identical |
| default (slice) | 40 canvases | 36 canvases | no |

## Evidence

- bitcost tables for all 1500 frames of the test clip: identical values
  (`sum=44944432`, zero differing frames)
- canvases: sha256 equal for all 36 files
- `src_patch_position.npy`: `np.array_equal` true

## Why the default differs

Both builds honour the requested thread type. `tools/msys2/probe_threads.c` reports
`active_thread_type=0x2` for slice and `0x1` for frame on the local build, and both
ffmpeg builds share the same configure line and decoder capabilities.

The difference is on the wheel side: its score maps depend on the thread type.
Running the wheel twice with only `--thread_type` changed gives

| | slice | frame |
|---|---|---|
| groups | 10 | 9 |
| canvases | 40 | 36 |
| readiness_sum_threshold | 366511.19 | 367665.47 |

A build from this tree returns identical bitcost tables and identical pixels under
both thread types, so its grouping does not change.

Practical consequence: fix the thread type explicitly. This tree is verified for
`thread_type=frame`.

## Root cause of the slice divergence: the extension, not FFmpeg

A cross test separated the two variables. The FFmpeg libraries were fixed to the
published package's own libraries, and only the native extension differed: the
package's prebuilt `cv_reader_fast` binary versus a build of this tree's
`native/cv_reader_fast.cpp` against those same libraries. Instrumentation wrapped
`cv_reader_fetch_bitcost` and hashed `mb_bit_cost` and `pixels` per frame.

| Comparison | bitcost equal | pixels equal |
|---|---|---|
| this source + shared FFmpeg: slice vs frame | 256/256 | 256/256 |
| this source + shared FFmpeg slice vs prebuilt slice | 229/256 (27 differ) | 229/256 (27 differ) |
| this source + shared FFmpeg frame vs prebuilt frame | 256/256 | 256/256 |

With identical FFmpeg libraries, replacing the prebuilt extension with a build from
this source removes the 27-frame difference. The divergence is therefore in
`cv_reader_fast.cpp`, not in FFmpeg. Both extensions agree in frame mode; only the
prebuilt binary's slice path decodes those frames differently.

Earlier explanations that attributed this to FFmpeg, or to a slice-to-frame
fallback, were wrong. `tools/msys2/probe_threads.c` confirms this build switches
the real thread type (`active_thread_type` 0x2 slice, 0x1 frame), so there is no
fallback here.

This source tree is the preferred reference: it matches the published package
byte for byte in the verifiable frame mode and does not show its slice-mode decode
divergence.

The cross test tooling lives in the companion adapter repository:
`magevl-codec-preprocess/debug/instr/` (`sitecustomize.py`, `build_wsl_ext.sh`,
`cross_test.sh`, `compare_instr.py`). Full notes are in that repository's
`docs/slice-vs-frame-instrumentation.md` and `docs/slice-divergence-root-cause.md`.

## Which upstream revision the wheel corresponds to

The published wheel is honestly versioned 0.2.5 and matches the source at
`54bfd74` ("Fix BGR output buffer alignment"): its extension exports three
`read_video_*` methods, and compiling that revision against the FFmpeg libraries
in this tree reproduces the published binary on all 256 sampled frames
(bitcost and pixels identical, including the 27 frames that differ from 0.3.1).

The 0.2.5 *tag* (`f6985da`) predates that fix and is not what the wheel contains.
Bitcost values are the same in 0.2.5 and 0.3.1 because the decoder patch did not
change; the difference between versions is in `cv_reader_fast.cpp`.

This fork is pinned at `181251f` (the 0.3.1 merge), whose reader fixes the
slice-mode decode divergence while remaining byte-for-byte equivalent to the
published binary in frame mode. Full evidence is in
`magevl-codec-preprocess/docs/final-root-cause.md`.

## Reproduce

```bash
bash tools/msys2/build_ffmpeg.sh
bash tools/msys2/build_ext.sh
bash tools/msys2/fix_runtime_dlls.sh
uv pip install -e .

cv-preinfer --video clip60.mp4 --out_dir out \
  --num_sampled_frames 256 --grouping_mode readiness \
  --group_size 32 --images_per_group 4 --patch 16 \
  --max_pixels 150000 --readiness_sum_threshold 0 \
  --min_group_frames 8 --max_group_frames 64 \
  --avoid_keyframes --canvas_format jpg --thread_type frame
```

The reference side was produced by installing the wheel in WSL and running the same
command with `/mnt/d/...` paths.

## Build notes

- Build the patched ffmpeg first: `bash scripts/build_win_ffmpeg.sh`.
- Install with `pip install --no-build-isolation .` when the runtime numpy is 2.x.
  `pyproject.toml` pins `numpy<2.0` for isolated builds, so an isolated build
  produces an extension that cannot be imported next to numpy 2.x.
- `CXX` selects the compiler (default `g++`), `MINGW_BIN` the directory the mingw
  runtime dlls are copied from (default `C:\msys64\mingw64\bin`).
