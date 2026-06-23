; setup.iss - Inno Setup script for ClipSync
; Build with: ISCC.exe installer\setup.iss  (or use scripts\build_installer.ps1)

#define MyAppName "ClipSync"
#define MyAppVersion "1.3.0"
#define MyAppPublisher "ClipSync"
#define MyAppExeName "clip_sync.exe"
; Path to the Flutter release build output (relative to this .iss file).
#define BuildDir "..\build\windows\x64\runner\Release"

[Setup]
; AppId must stay constant across versions so new builds upgrade in place
; (same Add/Remove Programs entry, same install folder) instead of installing
; side by side.
AppId={{B8E7F2A0-1C3D-4E5F-9A1B-2C3D4E5F6A7B}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
VersionInfoVersion={#MyAppVersion}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
; Per-user install: no UAC prompt, and {autopf}/{autodesktop}/{userstartup}
; all resolve to the current user's locations, which suits a tray utility.
PrivilegesRequired=lowest
; Reuse the previous install location/options on upgrade.
UsePreviousAppDir=yes
UsePreviousTasks=yes
; We terminate the running app ourselves (see [Code]); disable the built-in
; "files in use" page since the tray app intercepts the close message.
CloseApplications=no
; Installer/uninstaller wizard icon and Add/Remove Programs icon.
SetupIconFile=..\icons\256x256.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
OutputDir=Output
OutputBaseFilename=ClipSync-Setup-{#MyAppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional icons:"
Name: "startupicon"; Description: "Start {#MyAppName} on Windows login"; GroupDescription: "Startup:"

[InstallDelete]
; Remove the previous Flutter runtime payload on upgrade so stale engine
; files / assets never linger. User data lives in %AppData%, not here, so this
; is safe.
Type: filesandordirs; Name: "{app}\data"

[Files]
; Copy the entire Flutter release output (exe + DLLs + data folder).
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
; A standalone icon file used explicitly by the shortcuts below, so Windows
; always renders the correct icon instead of a cached one.
Source: "..\icons\256x256.ico"; DestDir: "{app}"; DestName: "app_icon.ico"; Flags: ignoreversion

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\app_icon.ico"
Name: "{group}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\app_icon.ico"; Tasks: desktopicon
Name: "{userstartup}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\app_icon.ico"; Tasks: startupicon

[Run]
; Refresh the Windows shell icon cache so the new shortcut/taskbar icons show
; immediately instead of a previously cached version.
Filename: "{sys}\ie4uinit.exe"; Parameters: "-show"; Flags: runhidden skipifdoesntexist
Filename: "{app}\{#MyAppExeName}"; Description: "Launch {#MyAppName}"; Flags: nowait postinstall skipifsilent

[Code]
// The app runs in the system tray and intercepts the window close message, so
// Restart Manager cannot close it gracefully. We terminate it directly before
// installing or uninstalling to release locks on the exe and DLLs.
procedure KillRunningApp;
var
  ResultCode: Integer;
begin
  Exec(ExpandConstant('{sys}\taskkill.exe'),
    '/F /T /IM {#MyAppExeName}', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  // Give Windows a moment to release the file handles.
  Sleep(800);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  KillRunningApp;
  Result := '';
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
    KillRunningApp;
end;
