[Setup]
AppId={{6B0E3F0B-7B5C-4B7E-9C55-2C0E5D0C8A11}
AppName=Auto Clicker
AppVersion=1.0.1
AppPublisher=PoggyBobby
DefaultDirName={autopf}\Auto Clicker
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
AppMutex=AutoClickerRunning
SetupIconFile=..\assets\icon.ico
UninstallDisplayIcon={app}\AutoClicker.exe
OutputDir=..\dist
OutputBaseFilename=Auto-Clicker-Windows-Setup
WizardStyle=modern

[Files]
Source: "..\build\AutoClicker.exe"; DestDir: "{app}"

[Icons]
Name: "{autoprograms}\Auto Clicker"; Filename: "{app}\AutoClicker.exe"
Name: "{autodesktop}\Auto Clicker"; Filename: "{app}\AutoClicker.exe"

[Run]
Filename: "{app}\AutoClicker.exe"; Description: "Start Auto Clicker now"; Flags: nowait postinstall skipifsilent unchecked
