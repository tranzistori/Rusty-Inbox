# Run in an elevated PowerShell if installation or shortcut requires it.
# Never modifies user profiles, registry, or account data. A shortcut-specific
# environment is used; direct exe launches do NOT receive the workaround.
[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][ValidateSet('Install','Upgrade','Rollback')][string]$Action,
  [Parameter(Mandatory=$true)][string]$ExePath,
  [Parameter(Mandatory=$true)][string]$ShortcutPath,
  [string]$PatchPath
)
$ErrorActionPreference='Stop'
$originalHash='e9a72a4713199e319958d850123122ef59724534f42492dfa2fc3eca4e9c7481'
$patchHash='b9072384b07c11cf8666623aefe1d1bd6f0c43a22c24a143b3b543af5cd8bd3a'
$exe=[IO.Path]::GetFullPath($ExePath)
$shortcut=[IO.Path]::GetFullPath($ShortcutPath)
$dir=[IO.Path]::GetDirectoryName($exe)
$backup="$exe.qmlfix-original"
$shortcutBackup="$shortcut.qmlfix-original"
$launcher=Join-Path $dir 'rusty-qmlfix-launch.vbs'
$legacyLauncher=Join-Path $dir 'rusty-qmlfix-launch.cmd'
$wscript=Join-Path $env:SystemRoot 'System32\wscript.exe'
$log=Join-Path $dir 'rusty-qmlfix-install.log'
$stage="$exe.qmlfix-stage"
$shortcutStage="$shortcut.qmlfix-stage.lnk"
$oldExe="$exe.qmlfix-$Action-replaced"
$oldShortcut="$shortcut.qmlfix-$Action-replaced"
function Log([string]$message) {
  $line="$(Get-Date -Format o) [$Action] $message"
  Write-Host $line
  Add-Content -LiteralPath $log -Value $line -Encoding UTF8
}
function Hash([string]$path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant() }
function AssertStopped {
  # Refuse on any same-name process, even in another installation/session.
  # CIM failure also aborts, rather than assuming the application is closed.
  $name=[IO.Path]::GetFileName($exe).Replace("'","''")
  $p=@(Get-CimInstance Win32_Process -Filter "Name='$name'")
  if ($p.Count -gt 0) { throw "Application process named $name is running (PID $($p.ProcessId -join ',')); close it normally and retry." }
}
function SaveShortcut([string]$path,[string]$target,[string]$shortcutArgs,[string]$working,[string]$icon) {
  $shell=New-Object -ComObject WScript.Shell
  $link=$shell.CreateShortcut($path)
  $link.TargetPath=$target; $link.Arguments=$shortcutArgs; $link.WorkingDirectory=$working; $link.IconLocation=$icon
  $link.Save()
}
try {
  if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw "Executable not found: $exe" }
  if (-not (Test-Path -LiteralPath $shortcut -PathType Leaf)) { throw "Shortcut not found: $shortcut" }
  if ((Test-Path -LiteralPath $oldExe) -or (Test-Path -LiteralPath $oldShortcut)) { throw 'Replace journal files already exist; inspect before proceeding.' }
  if ([IO.Path]::GetExtension($shortcut) -ine '.lnk') { throw 'Shortcut must be a .lnk file.' }
  if ($exe.IndexOfAny([char[]]'%`!&|<>^') -ge 0 -or $dir.IndexOfAny([char[]]'%`!&|<>^') -ge 0) { throw 'Unsafe command-shell metacharacter in executable path.' }
  if ($Action -ne 'Upgrade') { AssertStopped }
  if ($Action -eq 'Install') {
    if (-not $PatchPath) { throw 'PatchPath is required for Install.' }
    $patch=[IO.Path]::GetFullPath($PatchPath)
    if ((Hash $exe) -ne $originalHash) { throw 'Installed executable hash does not match the expected original.' }
    if ((Hash $patch) -ne $patchHash) { throw 'Patch executable hash does not match the expected candidate.' }
    if ((Test-Path -LiteralPath $backup) -or (Test-Path -LiteralPath $shortcutBackup) -or (Test-Path -LiteralPath $launcher) -or (Test-Path -LiteralPath $stage) -or (Test-Path -LiteralPath $shortcutStage)) { throw 'Existing backup, launcher, or staging file found; refusing to overwrite.' }
    $shell=New-Object -ComObject WScript.Shell
    $link=$shell.CreateShortcut($shortcut)
    if ([IO.Path]::GetFullPath($link.TargetPath) -ine $exe -or $link.Arguments) { throw 'Shortcut must target the original executable directly and have no arguments.' }
    Copy-Item -LiteralPath $exe -Destination $backup
    if ((Hash $backup) -ne $originalHash) { throw 'Backup verification failed.' }
    Copy-Item -LiteralPath $shortcut -Destination $shortcutBackup
    Copy-Item -LiteralPath $patch -Destination $stage
    if ((Hash $stage) -ne $patchHash) { throw 'Staged executable verification failed.' }
    $vbs=@'
Option Explicit
Dim shell, exe, fso
If WScript.Arguments.Count <> 1 Then WScript.Quit 2
exe = WScript.Arguments(0)
Set fso = CreateObject("Scripting.FileSystemObject")
If Not fso.FileExists(exe) Then WScript.Quit 3
Set shell = CreateObject("WScript.Shell")
shell.Environment("PROCESS")("QML_DISABLE_DISK_CACHE") = "1"
shell.CurrentDirectory = fso.GetParentFolderName(exe)
shell.Run Chr(34) & exe & Chr(34), 1, False
'@
    [IO.File]::WriteAllText($launcher,$vbs,[Text.Encoding]::ASCII)
    SaveShortcut $shortcutStage $wscript "`"$launcher`" `"$exe`"" $dir "$exe,0"
    AssertStopped
    [IO.File]::Replace($stage,$exe,$oldExe)
    [IO.File]::Replace($shortcutStage,$shortcut,$oldShortcut)
    if ((Hash $exe) -ne $patchHash) { throw 'Installed executable verification failed.' }
    Log 'Installed; original executable and shortcut backups retained. Start via the modified shortcut.'
  } elseif ($Action -eq 'Upgrade') {
    if ((Hash $exe) -ne $patchHash -or (Hash $backup) -ne $originalHash) { throw 'Executable or original backup hash mismatch.' }
    if (-not (Test-Path -LiteralPath $shortcutBackup -PathType Leaf) -or -not (Test-Path -LiteralPath $legacyLauncher -PathType Leaf)) { throw 'Original shortcut backup or legacy launcher missing.' }
    if ((Test-Path -LiteralPath $launcher) -or (Test-Path -LiteralPath $shortcutStage)) { throw 'Launcher or staging file already exists.' }
    $shell=New-Object -ComObject WScript.Shell
    $link=$shell.CreateShortcut($shortcut)
    $comspec=Join-Path $env:SystemRoot 'System32\cmd.exe'
    if ($link.TargetPath -ine $comspec -or $link.Arguments -ne "/d /c `"`"$legacyLauncher`"`"") { throw 'Shortcut does not match the original workaround; refusing upgrade.' }
    $vbs=@'
Option Explicit
Dim shell, exe, fso
If WScript.Arguments.Count <> 1 Then WScript.Quit 2
exe = WScript.Arguments(0)
Set fso = CreateObject("Scripting.FileSystemObject")
If Not fso.FileExists(exe) Then WScript.Quit 3
Set shell = CreateObject("WScript.Shell")
shell.Environment("PROCESS")("QML_DISABLE_DISK_CACHE") = "1"
shell.CurrentDirectory = fso.GetParentFolderName(exe)
shell.Run Chr(34) & exe & Chr(34), 1, False
'@
    [IO.File]::WriteAllText($launcher,$vbs,[Text.Encoding]::ASCII)
    SaveShortcut $shortcutStage $wscript "`"$launcher`" `"$exe`"" $dir "$exe,0"
    [IO.File]::Replace($shortcutStage,$shortcut,$oldShortcut)
    Log 'Upgraded shortcut; executable and original backups unchanged. Legacy launcher retained.'
  } else {
    if ((Hash $exe) -ne $patchHash) { throw 'Installed executable is not the expected patch; refusing rollback.' }
    if ((Hash $backup) -ne $originalHash) { throw 'Original executable backup hash mismatch.' }
    if (-not (Test-Path -LiteralPath $shortcutBackup -PathType Leaf)) { throw 'Original shortcut backup missing.' }
    if ((Test-Path -LiteralPath $stage) -or (Test-Path -LiteralPath $shortcutStage)) { throw 'Staging file exists; inspect before rollback.' }
    $shell=New-Object -ComObject WScript.Shell
    $link=$shell.CreateShortcut($shortcut)
    if ($link.TargetPath -ine $wscript -or $link.Arguments -ne "`"$launcher`" `"$exe`"") { throw 'Shortcut no longer points to the workaround; refusing to overwrite changes.' }
    Copy-Item -LiteralPath $backup -Destination $stage
    Copy-Item -LiteralPath $shortcutBackup -Destination $shortcutStage
    AssertStopped
    [IO.File]::Replace($stage,$exe,$oldExe)
    [IO.File]::Replace($shortcutStage,$shortcut,$oldShortcut)
    if ((Hash $exe) -ne $originalHash) { throw 'Rollback verification failed.' }
    Remove-Item -LiteralPath $launcher -ErrorAction SilentlyContinue
    Log 'Rolled back; backups retained for audit.'
  }
  exit 0
} catch {
  $msg=$_.Exception.Message
  try { Log "ERROR: $msg. Backups and staging files, if present, were retained for manual recovery." } catch { Write-Error "ERROR: $msg (also could not write log)" -ErrorAction Continue }
  exit 1
}
