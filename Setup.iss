#define AppName "WireGuard Domain Bypass"
#define AppVersion "0.4.0"
#define AppExe "WireGuardDomainBypass.exe"
#define AppFolder "WireGuard-Domain-Bypass"

[Setup]
AppId=TempleKa.WireGuardDomainBypass
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=TempleKa
AppPublisherURL=https://github.com/TempleKa/WireGuard-Domain-Bypass
AppSupportURL=https://github.com/TempleKa/WireGuard-Domain-Bypass/issues
AppUpdatesURL=https://github.com/TempleKa/WireGuard-Domain-Bypass/releases
DefaultDirName={autopf}\{#AppFolder}
DisableDirPage=yes
UsePreviousAppDir=no
DisableProgramGroupPage=yes
DefaultGroupName={#AppName}
PrivilegesRequired=admin
SetupArchitecture=x64
MinVersion=10.0
AppMutex=Global\WireGuardDomainBypassGui
SetupMutex=Global\WireGuardDomainBypassSetup
CloseApplications=no
RestartApplications=no
Uninstallable=yes
UninstallFilesDir={autopf}\{#AppFolder}-Setup
UninstallDisplayIcon={app}\{#AppExe}
LicenseFile=LICENSE
SetupIconFile=app.ico
OutputDir=Output
OutputBaseFilename=WireGuard-Domain-Bypass-Setup-v{#AppVersion}
VersionInfoVersion=0.4.0.0
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: unchecked

[Dirs]
Name: "{autopf}\{#AppFolder}-Setup"; Flags: uninsalwaysuninstall

[Files]
; Extract the installation payload only after the user confirms installation.
Source: "Install.ps1"; DestDir: "{tmp}"; Flags: dontcopy
Source: "WireGuardDomainBypass.exe"; DestDir: "{tmp}"; Flags: dontcopy
Source: "WireGuard-Domain-Bypass.ps1"; DestDir: "{tmp}"; Flags: dontcopy
Source: "Run-Scheduled.ps1"; DestDir: "{tmp}"; Flags: dontcopy
Source: "Configure-Task.ps1"; DestDir: "{tmp}"; Flags: dontcopy
Source: "Uninstall.ps1"; DestDir: "{tmp}"; Flags: dontcopy
Source: "README.txt"; DestDir: "{tmp}"; Flags: dontcopy
Source: "domains.txt"; DestDir: "{tmp}"; Flags: dontcopy
Source: "settings.json"; DestDir: "{tmp}"; Flags: dontcopy
; Keep a cleanup helper with Inno's uninstaller, even if the application
; directory has already been removed during an interrupted uninstall.
Source: "Uninstall.ps1"; DestDir: "{autopf}\{#AppFolder}-Setup"; Flags: ignoreversion

[Icons]
Name: "{commondesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "Launch WireGuard Domain Bypass"; WorkingDir: "{app}"; Flags: nowait postinstall skipifsilent runascurrentuser

[Code]
var
  BackendInstalled: Boolean;

function RunHelper(const ScriptPath, ExtraArgs: String): String;
var
  ExitCode, I: Integer;
  Output: TExecOutput;
  Details, Line: String;
begin
  Result := '';
  Details := '';
  if not ExecAndCaptureOutput(
    ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),
    '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + ScriptPath + '" ' + ExtraArgs,
    ExpandConstant('{sys}'), SW_HIDE, ewWaitUntilTerminated, ExitCode, Output) then
  begin
    Result := 'Could not start PowerShell: ' + SysErrorMessage(ExitCode);
    Exit;
  end;
  for I := 0 to GetArrayLength(Output.StdOut) - 1 do
  begin
    Line := Output.StdOut[I];
    Log(Line);
    if Line <> '' then Details := Details + Line + #13#10;
  end;
  for I := 0 to GetArrayLength(Output.StdErr) - 1 do
  begin
    Line := Output.StdErr[I];
    Log(Line);
    if Line <> '' then Details := Details + Line + #13#10;
  end;
  if ExitCode <> 0 then
  begin
    if Length(Details) > 2500 then
      Details := Copy(Details, Length(Details) - 2499, 2500);
    Result := 'Operation failed (PowerShell exit code ' + IntToStr(ExitCode) + ').' + #13#10 + Details;
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if CompareText(ExpandConstant('{app}'), ExpandConstant('{autopf}\{#AppFolder}')) <> 0 then
  begin
    Result := 'The application must be installed in its standard Program Files directory.';
    Exit;
  end;
  if BackendInstalled then Exit;
  try
    ExtractTemporaryFile('Install.ps1');
    ExtractTemporaryFile('WireGuardDomainBypass.exe');
    ExtractTemporaryFile('WireGuard-Domain-Bypass.ps1');
    ExtractTemporaryFile('Run-Scheduled.ps1');
    ExtractTemporaryFile('Configure-Task.ps1');
    ExtractTemporaryFile('Uninstall.ps1');
    ExtractTemporaryFile('README.txt');
    ExtractTemporaryFile('domains.txt');
    ExtractTemporaryFile('settings.json');
    Result := RunHelper(ExpandConstant('{tmp}\Install.ps1'), '-FromSetup');
    BackendInstalled := Result = '';
  except
    Result := GetExceptionMessage;
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Choice: Integer;
  Args, Failure: String;
begin
  if CurUninstallStep <> usUninstall then Exit;
  Args := '-FromSetup';
  if not UninstallSilent then
  begin
    Choice := MsgBox('Delete your saved domains, settings and logs as well?' + #13#10 + #13#10 +
      'Yes: permanently delete all application data.' + #13#10 +
      'No: keep your data for a future installation.' + #13#10 +
      'Cancel: stop uninstalling.', mbConfirmation, MB_YESNOCANCEL or MB_DEFBUTTON2);
    if Choice = IDCANCEL then Abort;
    if Choice = IDYES then Args := Args + ' -Purge';
  end;
  try
    Failure := RunHelper(ExpandConstant('{autopf}\{#AppFolder}-Setup\Uninstall.ps1'), Args);
  except
    Failure := GetExceptionMessage;
  end;
  if Failure <> '' then
  begin
    MsgBox('Uninstall stopped. Fix the problem and try again.' + #13#10 + #13#10 + Failure, mbError, MB_OK);
    Abort;
  end;
end;
