; Installationsprogramm für Prova (Inno Setup). Wird beim Build erzeugt:
;   iscc /DAppVersion=0.1.50 windows\installer\prova.iss
; Prova wird nur für den eigenen Benutzer installiert (keine Admin-Rechte nötig),
; in %LOCALAPPDATA%\Programs\Prova. Dort darf sich Prova selbst aktualisieren.
; Die Einstellungen liegen woanders (%APPDATA%\Prova\Prova) und bleiben beim Deinstallieren.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
AppId={{5D04F44E-6FAD-4D75-92CE-54495A636348}
AppName=Prova
AppVersion={#AppVersion}
AppVerName=Prova {#AppVersion}
AppPublisher=Prova
DefaultDirName={localappdata}\Programs\Prova
DisableDirPage=yes
DefaultGroupName=Prova
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\..\build\installer
OutputBaseFilename=Prova-Setup
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\Prova.exe
UninstallDisplayName=Prova
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern
ShowLanguageDialog=no
LanguageDetectionMethod=uilanguage
CloseApplications=force
RestartApplications=no

[Languages]
; Sprache nach Windows: Deutsch (Schweizer Schreibweise) oder Englisch.
Name: "de"; MessagesFile: "German-CH.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Prova"; Filename: "{app}\Prova.exe"
Name: "{autodesktop}\Prova"; Filename: "{app}\Prova.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\Prova.exe"; Description: "{cm:LaunchProgram,Prova}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; Programmordner ganz wegräumen (auch alte Dateien von Updates). Die Einstellungen
; liegen nicht hier und bleiben erhalten.
Type: filesandordirs; Name: "{app}"
