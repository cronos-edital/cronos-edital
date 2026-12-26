; Instalador do Cronos Edital (Inno Setup 6).
; Compilado por tool/windows/build_installer.ps1, que informa AppVersion.
#ifndef AppVersion
  #error Informe /DAppVersion=x.y.z
#endif

[Setup]
; O AppId identifica a instalacao nas atualizacoes. Nunca mude.
AppId={{8F3C1E52-6B0D-4C7A-9E2B-5A41D7C09F18}
AppName=Cronos Edital
AppVersion={#AppVersion}
AppPublisher=Cronos Edital
AppPublisherURL=https://cronos-edital.github.io/
DefaultDirName={autopf}\Cronos Edital
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\..\build\windows\installer
OutputBaseFilename=cronos-edital-v{#AppVersion}-windows-x64-setup
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\cronos_edital.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "ptbr"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\Cronos Edital"; Filename: "{app}\cronos_edital.exe"
Name: "{autodesktop}\Cronos Edital"; Filename: "{app}\cronos_edital.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\cronos_edital.exe"; Description: "{cm:LaunchProgram,Cronos Edital}"; Flags: nowait postinstall skipifsilent
