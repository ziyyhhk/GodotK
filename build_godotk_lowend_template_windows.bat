@echo off
rem GodotK lean Windows EXPORT TEMPLATE build (template_release).
rem Same module set as build_godotk_lowend_windows.bat, except websocket/
rem jsonrpc are also off in the template (they stay on in the editor for the
rem GDScript language server / ws:// remote debugging).
rem
rem WARNING: if your game uses WebSocketPeer at runtime, re-enable it here
rem (module_websocket_enabled=yes module_jsonrpc_enabled=yes), otherwise the
rem exported game will be missing those classes. See GODOTK_LOWEND.md.
rem
rem Output: bin\godot.windows.template_release.x86_64.exe
rem Install it via Editor > Export > Manage Export Templates, or copy it next
rem to the editor's templates folder (versioned subfolder under
rem %APPDATA%\Godot\export_templates\<version>\).
setlocal

where scons >nul 2>nul
if errorlevel 1 (
    echo ERROR: scons not found. Run:  pip install scons
    exit /b 1
)

scons platform=windows arch=x86_64 target=template_release optimize=speed production=yes debug_symbols=no lto=none rendering_device=no vulkan=no d3d12=no metal=no forward_plus_renderer=no forward_mobile_renderer=no accesskit=no module_mono_enabled=no module_text_server_fb_enabled=no module_webrtc_enabled=no module_websocket_enabled=no module_jsonrpc_enabled=no module_raycast_enabled=no module_navigation_2d_enabled=no module_navigation_3d_enabled=no module_openxr_enabled=no module_mobile_vr_enabled=no module_webxr_enabled=no module_camera_enabled=no module_upnp_enabled=no module_csg_enabled=no module_gridmap_enabled=no module_godot_physics_3d_enabled=no module_jolt_physics_enabled=no module_vhacd_enabled=no module_fbx_enabled=no module_xatlas_unwrap_enabled=no %*

endlocal
