; Uplink Admin for Windows: the installer, as Uplink's (windows/installer.iss at the repository's root). Built by
; .github/workflows/admin.yml after `flutter build windows` in apps/admin, with the version passed in:
;   iscc /DAppVersion=0.1.0 /DSource=build\windows\x64\runner\Release windows\installer.iss
; and, where it signs, /DSign "/Sghost=pwsh -NoProfile -File <root>\windows\sign.ps1 $f" as well. It installs for the
; person alone (no administrator), into their own Programs folder, with a Start menu entry and an uninstaller; a newer
; one run over it updates it in place. The AppId stays the same for every version.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef Source
  #define Source "build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{FC0E07AE-FDB1-45C1-8CE9-173C568D1007}
AppName=Uplink Admin
AppVersion={#AppVersion}
AppVerName=Uplink Admin {#AppVersion}
AppPublisher=MattsSoftware
AppPublisherURL=https://satellite.im/docs/uplink-admin/
AppSupportURL=https://satellite.im/docs/uplink-admin/
DefaultDirName={localappdata}\Programs\Uplink Admin
DefaultGroupName=Uplink Admin
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\build\windows-installer
OutputBaseFilename=uplink-admin-setup
SetupIconFile=runner\resources\app_icon.ico
UninstallDisplayIcon={app}\uplink_admin.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes
#ifdef Sign
SignTool=ghost
SignedUninstaller=yes
#endif

[Tasks]
Name: "desktopicon"; Description: "Put Uplink Admin on the desktop"; GroupDescription: "Shortcuts:"; Flags: unchecked

[Files]
Source: "..\{#Source}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Uplink Admin"; Filename: "{app}\uplink_admin.exe"
Name: "{userdesktop}\Uplink Admin"; Filename: "{app}\uplink_admin.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\uplink_admin.exe"; Description: "Open Uplink Admin"; Flags: nowait postinstall skipifsilent
