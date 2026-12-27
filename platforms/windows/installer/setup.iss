; Inno Setup 6 script: iscc setup.iss
; Sign the DLLs before compiling, and the resulting setup program afterwards.
#define Tip "0449:{E3BC993D-804F-4F9D-8D4A-8B350F5494DF}{06FA42D2-CAE5-4A9A-8DF1-AB0B7B9D26B8}"

[Setup]
AppId={{F6DC5955-EB8A-4EF2-ACCB-B10CD102CAB6}
AppName=Kalas_Tamil (OT)
AppVersion=0.1.1
AppPublisher=KALAS (Kalusulingam Pitchaikani)
AppContact=connect.kalas@gmail.com
DefaultDirName={autopf}\KALAS\TamilTypewriter
DisableDirPage=yes
DisableProgramGroupPage=yes
PrivilegesRequired=admin
; An x64 DLL cannot load into native Arm64 apps, so do not offer the install there.
ArchitecturesAllowed=x64os
ArchitecturesInstallIn64BitMode=x64os
MinVersion=10.0
OutputDir=..\dist
OutputBaseFilename=Kalas_Tamil (OT)
SetupIconFile=..\..\..\assets\kalas-tamil.ico
; The DLL lives inside running applications; replace it at the next restart.
CloseApplications=no
RestartIfNeededByRun=no

[Files]
Source: "..\dist\x64\tamil-old-typewriter.json"; DestDir: "{app}\x64"; Flags: ignoreversion
Source: "..\dist\x86\tamil-old-typewriter.json"; DestDir: "{app}\x86"; Flags: ignoreversion
Source: "..\dist\x64\KalasTamilTypewriter.dll"; DestDir: "{app}\x64"; Flags: ignoreversion restartreplace uninsrestartdelete regserver 64bit
Source: "..\dist\x86\KalasTamilTypewriter.dll"; DestDir: "{app}\x86"; Flags: ignoreversion restartreplace uninsrestartdelete regserver 32bit

[Code]
{ input.dll adds or removes the keyboard for the current user, as Settings does. }
function InstallLayoutOrTip(Tip: String; Flags: DWORD): BOOL;
  external 'InstallLayoutOrTip@input.dll stdcall delayload';

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
    InstallLayoutOrTip('{#Tip}', 0);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
    InstallLayoutOrTip('{#Tip}', 1);  { ILOT_UNINSTALL }
end;
