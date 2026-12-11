@echo off
rem GodotK lean Windows EDITOR build for low-end PCs (4 GB RAM, no GPU).
rem
rem What this does differently from a stock Godot build:
rem   - Compatibility (OpenGL3) renderer ONLY: no RenderingDevice/Vulkan/D3D12/
rem     Metal, no Forward+/Mobile renderers. Much smaller binary, much faster
rem     compile/link, and it can never try (and fail) to create a Vulkan device.
rem   - debug_symbols=no + production=yes: no PDBs shipped, static CRT.
rem   - Tier-A modules off (mono, webrtc, raycast/Embree, navigation 2D/3D,
rem     OpenXR/MobileVR/WebXR, camera, upnp, CSG, GridMap, 3D physics engines,
rem     VHACD, FBX import, xatlas): see GODOTK_LOWEND.md for what each costs.
rem   - Kept ON deliberately: ANGLE (old Intel GPUs often need it; set angle=no
rem     below only if the editor runs fine without it), deprecated APIs (so
rem     4.4-era projects keep opening), lto=none (fast, predictable builds).
rem
rem Requirements: Python 3 + "pip install scons" + Visual Studio 2022
rem (Desktop development with C++) or MinGW-w64 GCC. Extra flags can be
rem appended, e.g.:  build_godotk_lowend_windows.bat module_mono_enabled=yes
rem
rem Output: bin\godot.windows.editor.x86_64.exe
setlocal

where scons >nul 2>nul
if errorlevel 1 (
    echo ERROR: scons not found. Run:  pip install scons
    exit /b 1
)

scons platform=windows arch=x86_64 target=editor optimize=speed_trace production=yes debug_symbols=no lto=none rendering_device=no vulkan=no d3d12=no metal=no forward_plus_renderer=no forward_mobile_renderer=no accesskit=no module_mono_enabled=no module_text_server_fb_enabled=no module_webrtc_enabled=no module_raycast_enabled=no module_navigation_2d_enabled=no module_navigation_3d_enabled=no module_openxr_enabled=no module_mobile_vr_enabled=no module_webxr_enabled=no module_camera_enabled=no module_upnp_enabled=no module_csg_enabled=no module_gridmap_enabled=no module_godot_physics_3d_enabled=no module_jolt_physics_enabled=no module_vhacd_enabled=no module_fbx_enabled=no module_xatlas_unwrap_enabled=no %*

endlocal
