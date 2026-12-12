# GodotK — low-end optimizations (4 GB RAM, Intel i3/i5, no GPU)

GodotK v2 is a fork of [godotengine/godot](https://github.com/godotengine/godot)
**4.5-stable** (`876b29033`) tuned so the editor and Compatibility (OpenGL)
games stay usable on machines with **8 GiB RAM or less** and
integrated/software graphics.

Why 4.5 and not 4.9-dev (v1)? v1 was built on upstream `master` (4.9-dev).
On the target PC (i3-5005U, HD Graphics 5500, 4 GB) the 4.5 binary is
measurably faster, 4.5-era projects open without a format-upgrade/reimport
pass, and the v1 lean build had disabled both 3D physics engines and 3D
navigation — which made 3D games fall back to a dummy `PhysicsServer3D`.
v2 keeps the 4.5 base, drops only features a low-end 3D/2D game does not
need, and keeps GodotPhysics3D + navigation enabled.

## The core idea: nothing changes on a good PC

Every source change is gated on `OS::is_low_memory_system()`
(`core/os/os.h` / `core/os/os.cpp`, ≤ 6 GiB RAM → true), with a further
**≤ 4 GiB** tier computed where needed:

- **≤ 8 GiB RAM → lighter defaults below.**
- **> 8 GiB RAM (or unknown) → exact upstream defaults.**

These are *defaults only* (one exception: the ≤4 GiB Compatibility force,
below). Any value a project or a user sets explicitly in Project Settings /
Editor Settings always wins.

## What changes on low-memory machines

### Engine / threads (`core/os/os.h`, `core/object/worker_thread_pool.cpp`, `main/main.cpp`)
- WorkerThreadPool capped at **2 threads (≤4 GiB) / 4 threads (≤6 GiB)**
  (was: one per logical CPU), enforced centrally in `WorkerThreadPool::init()`
  so even an explicit `threading/worker_pool/max_threads` project setting
  can't bypass it. Script-created named pools are capped at 2 as well.
- Separate-thread rendering is forced off (unless passed on the command
  line): it permanently parks one pool worker as the render pump.
- RenderingDevice (not compiled into the lean build, harmless if enabled):
  transfer workers capped at 1, staging defaults 256 KB/128 MB → 64 KB/32 MB.
- BasisU texture-encode workers capped at 2 (editor import).
- Editor resource import stays threaded (the worker pool itself is RAM-capped centrally).
- Runtime defaults: max physics steps/frame 8→4, physics bodies sleep after
  0.25 s (was 0.5 s), audio output latency 30 ms (was 15 ms; fewer underruns
  on weak CPUs), silent audio buses disabled after 0.5 s (was 2 s),
  navigation pathfinding threads 4→2 and avoidance multithreading off,
  2D SDF oversize 120%→100%, GL Compatibility item buffer 16384→4096,
  global shader variables buffer 64K→16K.

### Renderer selection (`main/main.cpp`, `editor/settings/editor_settings.cpp`)
- New/unset projects default to **`gl_compatibility`** (OpenGL) instead of
  Forward+ (Vulkan) at ≤8 GiB (low-memory tier). Project Manager's new-project default matches.
- On low-memory machines the Compatibility renderer is **hard-forced**
  (this lean build ships no Vulkan/D3D12 drivers) unless
  `--rendering-method` was passed on the CLI (headless/dummy untouched,
  `project.godot` is not rewritten). The lean build ships no Vulkan/D3D12
  drivers, so Forward+ is unimplementable there anyway.

### Rendering defaults (`servers/rendering_server.cpp`, `scene/main/scene_tree.cpp`, `scene/3d/light_3d.cpp`)
| Setting | Upstream | ≤8 GiB (low) | ≤4 GiB (very low) |
|---|---|---|---|
| directional shadow size | 4096 | 1024 | 512 |
| directional soft shadow filter | Soft Low | Soft Very Low | Hard |
| positional soft shadow filter | Soft Low | Soft Very Low | Hard |
| positional shadow atlas size | 4096 | 1024 | 512 |
| positional atlas quadrants 0–3 | 2 / 2 / 3 / 4 | 1 / 1 / 2 / 2 | 1 / 1 / 1 / 2 |
| new DirectionalLight3D splits / distance | PSSM4 / 100 m | PSSM2 / 60 m | PSSM2 / 40 m |
| 2D shadow atlas size | 2048 | 512 | 512 |
| anisotropic filtering | 4× | Disabled | Disabled |
| 3D scaling scale | 1.0 | 0.75 (~56% of pixels; biggest fill-rate saving) | 0.66 |
| `limits/opengl/max_renderable_elements` | 65536 | 16384 | 16384 |
| `limits/opengl/max_renderable_lights` | 32 | 8 | 8 |
| `limits/opengl/max_lights_per_object` | 8 | 4 | 4 |
| import S3TC/BPTC (BC/DXT) | off | **on** (~1/4 texture VRAM) | on |

≤4 GiB tier additionally: depth prepass **off**, Lambert shading forced,
nearest mipmap filter, specular occlusion off, lightmap probe update
speed 15→2. (SSAO/SSIL/volumetric-fog quality values are also lowered, but
they are no-ops in the Compatibility renderer.) MSAA/TAA/FXAA are already
off by default and are left alone.

### Editor defaults (`editor/settings/editor_settings.cpp`, `scene/gui/text_edit.cpp`)
- Idle/unfocused editor sleep stays at stock rates (6.9 ms / 100 ms):
  stronger throttling measured as perceived editor lag.
- Scene-tab hover thumbnails **off**; open scenes are **not** restored on
  startup; quit no longer auto-saves every scene — save manually (Ctrl+S).
- File dialog opens in **List** mode; thumbnail sizes 64 → 32.
- Update checks **disabled** (no startup HTTPRequest).
- Profiler frame history 3600 → 900, profiler target 60 → 30 FPS,
  remote inspect refresh 0.2 s → 1.0 s, output panel 10000 → 2000 lines,
  Quick Open 100 → 50 results.
- Text editor undo snapshots per open script: 1024 → 256.
- No save-all-scenes on Play (was on): running no longer re-saves every open
  scene or regenerates its preview thumbnail; thumbnail capture on manual
  saves is skipped too (previous thumbnail kept).
- Script minimap off, file-path completion off (no full filesystem walk
  per completion), LSP smart-resolve off. Inspector refresh, parse and
  completion delays stay at stock rates (slower values felt like lag).
- GDScript language server (external-editor LSP) off by default — new
  `network/language_server/enabled` setting (**Editor Settings ▸ Network ▸
  Language Server**); built-in completion unaffected. Poll budget 100→20 ms
  when enabled.
- Resource previews keep the stock 100 ms/frame budget, pending preview queue capped at 256, and
  the in-RAM preview cache is capped at 512 entries (FIFO eviction; previews
  regenerate from the on-disk cache). Asset Store downloads respect the
  threads setting (off by default on low-memory).
- Animation BlendTree graph minimap off; asset-library threads off.
- Editor 3D viewport applies project shadow/scale settings from open (positional atlas + ≤0.75 scale clamp on low-memory, cheaper preview sun, cached selection bounds, lazy filesystem previews, smaller grid, separate game window by default).
- Depth prepass defaults **off** on low-memory machines (draw-call-bound iGPU scenes measured 20-30% faster with it off; re-enable per project if needed).

### Lean build scripts + CI (opt-in, at the repo root)
- **Source defaults (`SConstruct`):** `vulkan` and `accesskit` default to
  **off**, and a curated module denylist (below) defaults to **off** — so
  even a plain `scons platform=windows` builds the lean Compatibility-only
  engine. Unlike 4.9 there is no `rendering_device` switch in 4.5;
  Compatibility-only means `vulkan=no d3d12=no metal=no` (OpenGL3 stays on,
  Forward+ code remains in-tree but unreachable without a driver).
  (`astcenc` stays on: prebuilt libANGLE links against its symbols.)
  Restore any piece with one flag, e.g. `vulkan=yes module_mono_enabled=yes`.
- `build_godotk_lowend_windows.bat` — editor build with `vulkan=no d3d12=no
  metal=no accesskit=no`, `debug_symbols=no`, `production=yes`, and these
  modules off: mono (C#), WebRTC, raycast/Embree,
  OpenXR/MobileVR/WebXR, camera, UPnP, **Jolt physics** (GodotPhysics3D
  stays ON), VHACD, xatlas, lightmapper_rd, tinyexr, basis_universal/ktx.
  **Navigation 2D/3D stay ON** (games need `NavigationAgent3D`/`NavigationAgent2D`), as do
  CSG/GridMap (runtime node classes) and the FBX importer (editor only;
  the template disables it).
  Re-enable anything with e.g. `build_godotk_lowend_windows.bat module_mono_enabled=yes`.
- `build_godotk_lowend_template_windows.bat` — matching export template
  (`template_release`); websocket/jsonrpc also off there (kept on in the
  editor for the GDScript language server). If your game uses
  `WebSocketPeer`, turn them back on in the template script.
- **Deliberately kept on:** ANGLE (old Intel GPUs often need it to get a
  working OpenGL driver — first thing to try toggling if the editor is black),
  GodotPhysics3D, navigation 2D/3D, and deprecated APIs (so 4.4-era projects
  still open). `lto=none` (Godot's own MSVC default: LTO doesn't help MSVC
  builds), `optimize=speed_trace` (editor) / `speed` (template), SCU build
  for the editor job only (faster compile; the template job cannot use SCU).

## Getting a binary without compiling on a weak PC (recommended)

1. Open the repo's **Actions** tab → **“GodotK Windows (lean, manual)”** →
   **Run workflow** (branch `master`). It never runs on push, so it costs
   nothing until you ask.
2. When it finishes (~30–60 min on GitHub's runners), download the
   `godotk45msvc-windows-editor` artifact (and `godotk45msvc-windows-template` if you
   export games — install `Godot_v4.5-stable_export_templates.tpz` via Editor ▸ Export ▸ Manage Export Templates ▸ Install from file, or drop `windows_release_x86_64.exe` into `%APPDATA%\Godot\export_templates\4.5.stable\`).
3. Unzip and run `godot.windows.editor.x86_64.exe`.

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
```

In scene `Environment` resources keep `glow_enabled=false` and
`volumetric_fog_enabled=false` (glow *does* cost real passes in
Compatibility; volumetric fog is a no-op there). For a truly GPU-less target,
drop `scaling_3d/scale` to `0.5` and shadow sizes to `512`. Keep
shadow-casting positional lights to a handful — in Compatibility every light
is evaluated per-object.

## Notes / trade-offs

- This fork tracks upstream **4.5-stable**. Projects created in 4.5 (or 4.4
  with deprecated APIs on) open directly. A project already upgraded to a
  newer feature version (e.g. `config/features=PackedStringArray("4.9")`)
  opens with a warning and keeps its version tag on save; properties/scripts
  that only exist in the newer version may be dropped or fail — prefer
  working in the 4.5 copy when possible. Back up projects before opening them in a
  different engine version.
- The CI release binary targets x86-64-v3 (AVX2/FMA/BMI2, Haswell 2013+);
  the startup guard shows a clear message on older CPUs instead of
  crashing. Local `.bat` builds keep the portable SSE4.2 baseline.
- Forward+/Mobile/Vulkan are available only in non-lean builds of this fork;
  the lean scripts/CI build Compatibility-only. If a project needs Forward+,
  build with `vulkan=yes` or use official Godot.
- ANGLE vs native OpenGL, C#/mono, Jolt physics, FBX import,
  WebRTC/WebSocket in exported games: all off only in the lean build
  scripts — see the comments in the `.bat` files for how to flip each back.
