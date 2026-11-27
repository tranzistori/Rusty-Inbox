# Fresh per-user portable installation only. Existing target is never modified.
[CmdletBinding()]
param(
  [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'RustyInbox-Patched-0.2.2'),
  [string]$PatchPath,
  # Optional previously downloaded official archive; same pinned hash is mandatory.
  [string]$ArchivePath
)
$ErrorActionPreference = 'Stop'
$archiveHash = 'f5c4fa6b401d30ebc17aafc7ab46b69d2f23905995c8b0aacaa29e590ec76bea'
$originalHash = 'e9a72a4713199e319958d850123122ef59724534f42492dfa2fc3eca4e9c7481'
$patchHash = 'b9072384b07c11cf8666623aefe1d1bd6f0c43a22c24a143b3b543af5cd8bd3a'
$url = 'https://github.com/karem505/rusty-inbox/releases/download/v0.2.2/rusty-inbox-0.2.2-windows-x64.zip'
function AssertHash([string]$path,[string]$expected) {
  if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ine $expected) { throw "SHA-256 mismatch: $path" }
}
$stage = $null; $temp = $null
try {
  if (-not $PatchPath) { $PatchPath = Join-Path $PSScriptRoot 'rusty-inbox-patched.exe' }
  $target = [IO.Path]::GetFullPath($InstallDir).TrimEnd('\')
  $parent = [IO.Path]::GetDirectoryName($target)
  if (-not $parent -or -not [IO.Directory]::Exists($parent)) { throw 'Installation parent directory must already exist.' }
  if ([IO.File]::Exists($target) -or [IO.Directory]::Exists($target)) { throw "Target already exists; refusing to change it: $target" }
  AssertHash $PatchPath $patchHash
  $newTemp = Join-Path ([IO.Path]::GetTempPath()) ('rusty-inbox-download-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $newTemp -ErrorAction Stop | Out-Null
  $temp = $newTemp
  if ($ArchivePath) { $zip = [IO.Path]::GetFullPath($ArchivePath) }
  else {
    $zip = Join-Path $temp 'upstream.zip'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $client = New-Object Net.WebClient
    try { $client.DownloadFile($url,$zip) } finally { $client.Dispose() }
  }
  AssertHash $zip $archiveHash
  $newStage = Join-Path $parent ('.ri-' + [guid]::NewGuid().ToString('N').Substring(0,12))
  New-Item -ItemType Directory -Path $newStage -ErrorAction Stop | Out-Null
  $stage = $newStage
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $archive = [IO.Compression.ZipFile]::OpenRead($zip)
  try {
    $prefix = [IO.Path]::GetFullPath($stage).TrimEnd('\') + '\'
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($entry in $archive.Entries) {
      $name = $entry.FullName.Replace('/','\')
      if (-not $name -or $name.StartsWith('\') -or $name.Contains(':') -or ($name -split '\\' | Where-Object { $_ -eq '..' -or $_ -eq '.' })) { throw "Unsafe archive entry: $name" }
      $out = [IO.Path]::GetFullPath((Join-Path $stage $name))
      if (-not $out.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)) { throw "Archive entry escapes staging: $name" }
      if (-not $seen.Add($out)) { throw "Duplicate archive entry: $name" }
      # Reject UNIX symlink entries, if present.
      if (($entry.ExternalAttributes -shr 16 -band 0xF000) -eq 0xA000) { throw "Archive symlink refused: $name" }
      if ($name.EndsWith('\')) { [IO.Directory]::CreateDirectory($out) | Out-Null; continue }
      [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($out)) | Out-Null
      [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$out,$false)
    }
  } finally { $archive.Dispose() }
  $exe = Join-Path $stage 'rusty-inbox.exe'
  AssertHash $exe $originalHash
  # This is an isolated fresh staging directory, never an existing installation.
  Copy-Item -LiteralPath $PatchPath -Destination $exe -Force
  AssertHash $exe $patchHash
  $launcher = Join-Path $stage 'Launch Rusty Inbox.vbs'
  $vbs = @'
Option Explicit
Dim shell, fso, dir
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
dir = fso.GetParentFolderName(WScript.ScriptFullName)
shell.CurrentDirectory = dir
shell.Environment("PROCESS")("QML_DISABLE_DISK_CACHE") = "1"
shell.Run Chr(34) & fso.BuildPath(dir, "rusty-inbox.exe") & Chr(34), 1, False
'@
  [IO.File]::WriteAllText($launcher,$vbs,[Text.Encoding]::Unicode)
  $shell = New-Object -ComObject WScript.Shell
  $shortcut = $shell.CreateShortcut((Join-Path $stage 'Rusty Inbox.lnk'))
  $shortcut.TargetPath = Join-Path $env:SystemRoot 'System32\wscript.exe'
  $shortcut.Arguments = '//B //Nologo "' + (Join-Path $target 'Launch Rusty Inbox.vbs') + '"'
  $shortcut.WorkingDirectory = $target
  $shortcut.IconLocation = (Join-Path $target 'rusty-inbox.exe') + ',0'
  $shortcut.Save()
  # Directory.Move refuses an existing target, including one created during extraction.
  [IO.Directory]::Move($stage,$target)
  $stage = $null
  Write-Output "Installed: $target`nLaunch using: $(Join-Path $target 'Rusty Inbox.lnk')"
} catch {
  Write-Error ("Installation failed: " + $_.Exception.Message) -ErrorAction Continue
  exit 1
} finally {
  if ($stage -and [IO.Directory]::Exists($stage)) { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction Continue }
  if ($temp -and [IO.Directory]::Exists($temp)) { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction Continue }
}
