; Instalador de Windows de Server Flow 2D (Inno Setup 6).
; Empaqueta el export "Windows Desktop" (ServerFlow2D.exe + ServerFlow2D.pck) en un setup.exe que instala el juego
; por usuario (sin administrador), crea el acceso directo del menú Inicio (y, si se elige, del escritorio) y registra
; el desinstalador en "Aplicaciones instaladas". Las partidas NO se borran al desinstalar: Godot las guarda en
; %APPDATA%\Godot\app_userdata\Server Flow 2D, fuera de la carpeta del juego.
;
; Compilar (ver README, sección Exportar):
;   ISCC.exe /DAppVersion=1.0.1 /DSourceDir=<carpeta del export> /DOutputDir=<carpeta de salida> installer\server_flow_2d.iss
; AppVersion debe coincidir con version/name de export_presets.cfg. No cambies AppId: identifica la app entre versiones
; (así una versión nueva actualiza la instalada en lugar de duplicarla).

#ifndef AppVersion
  #define AppVersion "1.0.1"
#endif
#ifndef SourceDir
  #define SourceDir "..\build\windows"
#endif
#ifndef OutputDir
  #define OutputDir "..\build\installer"
#endif
#define AppName "Server Flow 2D"
#define AppExe "ServerFlow2D.exe"

[Setup]
AppId={{B9353315-934A-42E9-ACD5-E2382D896776}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=NEXUS CODE
AppPublisherURL=https://github.com/SaidSar/server-flow-2d
AppSupportURL=https://github.com/SaidSar/server-flow-2d/releases
AppCopyright=NEXUS CODE · UAdeO
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDir}
OutputBaseFilename=ServerFlow2D-v{#AppVersion}-setup
SetupIconFile=server_flow_2d.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
WizardStyle=modern
Compression=lzma2/max
SolidCompression=yes
VersionInfoVersion={#AppVersion}.0
VersionInfoCompany=NEXUS CODE
VersionInfoDescription=Instalador de {#AppName}
VersionInfoProductName={#AppName}
VersionInfoProductVersion={#AppVersion}.0

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#SourceDir}\{#AppExe}"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#SourceDir}\ServerFlow2D.pck"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"; Comment: "Juego educativo de gestión de servidores"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon; Comment: "Juego educativo de gestión de servidores"

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
