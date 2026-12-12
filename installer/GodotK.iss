; GodotK Windows installer (Inno Setup 6).
; Built in CI (.github/workflows/godotk_windows_build.yml, editor job only)
; from the compiled bin\ exes + tpz_stage\ template files.
; Per-user install (no admin): editor under %LOCALAPPDATA%\GodotK,
; export template under %APPDATA%\Godot\export_templates\4.5.stable.

#define MyAppName "GodotK"
#define MyAppVersion "4.5-stable (v2.1)"
#define MyAppPublisher "GodotK contributors"

[Setup]
AppId={{8E3A5C1D-4B2F-4E6A-9C7D-1A2B3C4D5E6F}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL=https://github.com/ziyyhhk/GodotK
DefaultDirName={localappdata}\GodotK
DisableDirPage=yes
DefaultGroupName=GodotK
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=output
OutputBaseFilename=GodotK-Setup
Compression=lzma2
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern
UninstallDisplayName=GodotK

[Components]
Name: "editor"; Description: "GodotK editor (Godot 4.5-stable, Compatibility/OpenGL)"; Types: full compact; Flags: fixed
Name: "templates"; Description: "Export template for 4.5 projects (installs into %APPDATA%\Godot\export_templates\4.5.stable — replaces a stock template file of the same name)"; Types: full

[Files]
Source: "..\bin\godot.windows.editor.x86_64.exe"; DestDir: "{app}"; Components: editor; Flags: ignoreversion
Source: "..\bin\godot.windows.editor.x86_64.console.exe"; DestDir: "{app}"; Components: editor
Source: "..\bin\Godot_v4.5-stable_export_templates.tpz"; DestDir: "{app}\templates"; Components: templates
Source: "..\tpz_stage\windows_release_x86_64.exe"; DestDir: "{userappdata}\Godot\export_templates\4.5.stable"; Components: templates
Source: "..\tpz_stage\windows_release_x86_64_console.exe"; DestDir: "{userappdata}\Godot\export_templates\4.5.stable"; Components: templates
Source: "..\GODOTK_LOWEND.md"; DestDir: "{app}"; Components: editor

[Icons]
Name: "{autodesktop}\GodotK"; Filename: "{app}\godot.windows.editor.x86_64.exe"; Components: editor
Name: "{group}\GodotK"; Filename: "{app}\godot.windows.editor.x86_64.exe"; Components: editor
Name: "{group}\GodotK (templates folder)"; Filename: "{userappdata}\Godot\export_templates\4.5.stable"; Components: templates

[Run]
Filename: "{app}\godot.windows.editor.x86_64.exe"; Description: "Launch GodotK"; Flags: nowait postinstall skipifsilent unchecked; Components: editor
