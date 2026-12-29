[Setup]
AppId=Rayhoon.Windows
AppName=Rayhoon
AppVersion=0.4.0
DefaultDirName={localappdata}\Programs\Rayhoon
DefaultGroupName=Rayhoon
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.22000
OutputDir=dist
OutputBaseFilename=Rayhoon-Setup-x64
SetupIconFile=Rayhoon.ico
UninstallDisplayIcon={app}\Rayhoon.exe
Compression=lzma2/fast
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no

[Files]
Source: ".build\publish\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{userprograms}\Rayhoon"; Filename: "{app}\Rayhoon.exe"

[Run]
Filename: "{app}\Rayhoon.exe"; Description: "Launch Rayhoon"; Flags: postinstall nowait skipifsilent
