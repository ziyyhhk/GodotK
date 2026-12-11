# GodotK — low-end optimizations (4 GB RAM, Intel i5, no GPU)

GodotK is a fork of [godotengine/godot](https://github.com/godotengine/godot)
(upstream `master`, 4.9-dev at fork time) tuned so the editor and Compatibility
(OpenGL) games stay usable on machines with **6 GiB RAM or less** and
integrated/software graphics.

## The core idea: nothing changes on a good PC

Every source change is gated on `OS::is_low_memory_system()`
(`core/os/os.h` / `core/os/os.cpp`), which reads the existing
`OS.get_memory_info()["physical"]` value:

- **≤ 6 GiB RAM → lighter defaults below.**
- **> 6 GiB RAM (or unknown) → exact upstream defaults.**

These are *defaults only*. Any value a project or a user sets explicitly in
Project Settings / Editor Settings always wins, so nothing is "locked in".

## What changes on low-memory machines

### Engine / threads (`core/os/os.h`, `core/object/worker_thread_pool.cpp`, `main/main.cpp`)
- WorkerThreadPool capped at **2 threads (≤4 GiB) / 4 threads (≤6 GiB)**
  (was: one per logical CPU), enforced centrally in `WorkerThreadPool::init()`
  so even an explicit `threading/worker_pool/max_threads` project setting
  can't bypass it. Script-created named pools are capped at 2 as well.
- Separate-thread rendering is forced off (unless passed on the command
  line): it permanently parks one pool worker as the render pump.
- RenderingDevice: transfer workers capped at 1 (each owns a growing CPU
  staging buffer), staging defaults 256 KB/128 MB → 64 KB/32 MB per pool.
- BasisU texture-encode workers capped at 2 (editor import).
- Editor resource import runs sequentially instead of in parallel
  (`editor/import/use_multiple_threads` default off): identical results,
  lower peak RAM.
- Runtime defaults: max physics steps/frame 8→4, physics bodies sleep after
  0.25 s (was 0.5 s), audio output latency 30 ms (was 15 ms; fewer underruns
  on weak CPUs), silent audio buses disabled after 0.5 s (was 2 s),
  navigation pathfinding threads 4→2 and avoidance multithreading off,
  2D SDF oversize 120%→100%, GL Compatibility item buffer 16384→4096,
  global shader variables buffer 64K→16K.

### Renderer selection (`main/main.cpp`, `editor/settings/editor_settings.cpp`)
- New/unset projects default to **`gl_compatibility`** (OpenGL) instead of
  Forward+ (Vulkan). On a no-GPU PC, Forward+ wastes time/memory on failed
  Vulkan device creation and is unusable on software GL anyway.
- Project Manager's new-project renderer default matches.

### Rendering defaults (`servers/rendering/rendering_server.cpp`, `scene/main/scene_tree.cpp`)
| Setting | Upstream | Low-memory |
|---|---|---|
| directional shadow size | 4096 | 1024 |
| directional/positional soft shadow filter | Soft Low | Soft Very Low |
| positional shadow atlas size | 4096 | 1024 |
| positional atlas quadrants 0–3 subdiv | 2 / 2 / 3 / 4 | 1 / 1 / 2 / 2 |
| 2D shadow atlas size | 2048 | 512 |
| anisotropic filtering | 4× | Disabled |
| 3D scaling scale | 1.0 | 0.75 (~56% of the pixels; the single biggest fill-rate saving) |
| sky reflection roughness layers / GGX samples | 8 / 32 | 4 / 8 |
| reflection atlas size / count | 256 / 64 | 128 / 16 |
| SSAO / SSIL quality | Medium | Very Low |
| glow upscale mode | Bicubic | Linear |
| volumetric fog volume size/depth/filter | 64 / 64 / on | 32 / 32 / off |
| threaded cull minimum instances | 1000 | 4000 |
| `limits/opengl/max_renderable_elements` | 65536 | 16384 |
| `limits/opengl/max_decals` | 64 | 16 |
| `limits/opengl/max_renderable_lights` | 32 | 8 |
| `limits/opengl/max_lights_per_object` | 8 | 4 |
| import S3TC/BPTC (BC/DXT) | off | **on** (~1/4 texture VRAM) |

Machines with **≤4 GiB** get a further tier (`very_low_memory`):
directional shadow 512 + Hard filter, positional Hard filter, 3D scale 0.66.

MSAA, TAA, FXAA/SMAA and the shader cache were already off/optimal and are
left alone. Note TAA/FXAA/FSR/volumetric fog are no-ops in the Compatibility
renderer; the settings that actually matter there are the ones above.

### Editor defaults (`editor/settings/editor_settings.cpp`, `scene/gui/text_edit.cpp`)
- Idle redraw capped at ~60 FPS (was ~145), unfocused editor at ~4 FPS
  (was 10) — the editor stops burning a CPU core while you type/code.
- Scene-tab hover thumbnails **off** (each hover re-renders a preview).
- File dialog opens in **List** mode; thumbnail sizes 64 → 32.
- Update checks **disabled** (no startup HTTPRequest).
- Profiler frame history 3600 → 900 frames, profiler target 60 → 30 FPS,
  remote inspect refresh 0.2 s → 1.0 s, output panel keeps 2000 lines
  (was 10000), Quick Open shows 50 results (was 100).
- Text editor undo snapshots per open script: 1024 → 256.
- No save-all-scenes on Play (was on): running no longer re-saves every open
  scene or regenerates its preview thumbnail with a Lanczos resize; the
  thumbnail capture on manual saves is skipped too (previous thumbnail kept).
  Quit no longer auto-saves every scene either — save manually (Ctrl+S).
- Inspector auto-refresh every 2 s (was 5×/s), script parse/completion
  delays roughly doubled, file-path completion off (no full filesystem walk
  per completion), script minimap off, LSP smart-resolve off.
- GDScript language server (external-editor LSP) off by default — new
  `network/language_server/enabled` setting; built-in completion unaffected.
  Its poll budget drops 100 ms→20 ms per frame when enabled.
- Resource previews get a 12 ms/frame budget instead of 100 ms (they run on
  the main thread under OpenGL), so browsing huge folders no longer freezes
  the editor; Asset Store image downloads capped at 2 concurrent (was 6),
  and template/asset downloads respect the threads setting.
- Animation BlendTree graph minimap off.
- Open scenes are not restored on editor startup, focus-in filesystem scans
  are coalesced within 2 s, and the in-RAM resource preview cache is capped
  at 512 entries (FIFO eviction; previews regenerate from disk cache).

### Lean build scripts + CI (opt-in, at the repo root)
- **Source defaults (`SConstruct`):** `rendering_device` and `accesskit` now
  default to **off**, and a curated module denylist (the Tier-A list below,
  plus `basis_universal`/`ktx`) defaults to **off** — so even a
  plain `scons platform=windows` builds the lean Compatibility-only engine.
  (`astcenc` stays on: prebuilt libANGLE links against its symbols.)
  Restore any piece with one flag, e.g. `rendering_device=yes vulkan=yes
  module_mono_enabled=yes`. The folders stay in-tree (deleting them would
  break references across the editor for no benefit over not compiling them).
- `build_godotk_lowend_windows.bat` — editor build with
  `rendering_device=no` (OpenGL3 only, no Vulkan/D3D12/Forward+),
  `debug_symbols=no`, `production=yes`, and these modules off: mono (C#),
  WebRTC, raycast/Embree, navigation 2D/3D, OpenXR/MobileVR/WebXR, camera,
  UPnP, CSG, GridMap, GodotPhysics3D + Jolt, VHACD, FBX importer, xatlas.
  Re-enable anything with e.g. `build_godotk_lowend_windows.bat module_mono_enabled=yes`.
- `build_godotk_lowend_template_windows.bat` — matching export template
  (`template_release`); websocket/jsonrpc also off there (kept on in the
  editor for the GDScript language server). If your game uses
  `WebSocketPeer`, turn them back on in the template script.
- **Deliberately kept on:** ANGLE (old Intel GPUs often need it to get a
  working OpenGL driver — first thing to try toggling if the editor is black),
  and deprecated APIs (so 4.4-era projects still open). `lto=none` for fast,
  predictable builds; `optimize=speed_trace` (editor) / `speed` (template).

## Getting a binary without compiling on a weak PC (recommended)

1. Open the repo's **Actions** tab → **“GodotK Windows (lean, manual)”** →
   **Run workflow** (branch `godotk/low-end-optimization`). It never runs on
   push, so it costs nothing until you ask.
2. When it finishes (~30–60 min on GitHub's runners), download the
   `godotk-windows-editor` artifact (and `godotk-windows-template` if you
   export games — install via Editor ▸ Export ▸ Manage Export Templates).
3. Unzip and run `bin/godot.windows.editor.x86_64.exe`.

To build locally instead: install Python 3, `pip install scons`, and
Visual Studio 2022 (Desktop development with C++) or MinGW-w64, then run
`build_godotk_lowend_windows.bat`. Expect a long build and several GB of
working space; the CI route avoids both.

## Recommended `project.godot` settings for a low-end game

```ini
[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
anti_aliasing/quality/msaa_3d=0
anti_aliasing/quality/msaa_2d=0
anti_aliasing/quality/use_taa=false
anti_aliasing/quality/screen_space_aa=0
scaling_3d/mode=0
scaling_3d/scale=0.66
textures/default_filters/anisotropic_filtering_level=0
textures/vram_compression/import_s3tc_bptc=true
lights_and_shadows/directional_shadow/size=1024
lights_and_shadows/directional_shadow/soft_shadow_filter_quality=0
lights_and_shadows/positional_shadow/atlas_size=1024
lights_and_shadows/positional_shadow/soft_shadow_filter_quality=0
lights_and_shadows/positional_shadow/atlas_quadrant_0_subdiv=1
lights_and_shadows/positional_shadow/atlas_quadrant_1_subdiv=1
lights_and_shadows/positional_shadow/atlas_quadrant_2_subdiv=2
lights_and_shadows/positional_shadow/atlas_quadrant_3_subdiv=2
limits/opengl/max_renderable_lights=16
limits/opengl/max_lights_per_object=4
limits/opengl/max_decals=16
rendering_device/fallback_to_opengl3=true
```

In scene `Environment` resources keep `glow_enabled=false` and
`volumetric_fog_enabled=false` (glow *does* cost real passes in
Compatibility; volumetric fog is a no-op there). For a truly GPU-less target,
drop `scaling_3d/scale` to `0.5` and shadow sizes to `512`. Keep
shadow-casting positional lights to a handful — in Compatibility every light
is evaluated per-object.

## Notes / trade-offs

- This fork tracks upstream **4.9-dev**, not a stable release. Back up any
  4.4 project before opening it in GodotK, and expect the usual dev-build
  rough edges. The low-memory defaults only apply where a project doesn't
  already set a value, so existing 4.4 projects keep their settings.
- Forward+/Mobile/Vulkan are fully available in normal (non-lean) builds of
  this fork; the lean scripts/CI simply don't compile them. If a project
  needs Forward+, build without `rendering_device=no` or use official Godot.
- ANGLE vs native OpenGL, C#/mono, 3D physics, navigation, FBX import,
  WebRTC/WebSocket in exported games: all off only in the lean build
  scripts — see the comments in the `.bat` files for how to flip each back.
