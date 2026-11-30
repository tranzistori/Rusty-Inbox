# Local test candidate. Release URL and ZIP hash must be substituted before deployment.
[CmdletBinding()]
param(
 [Parameter(Mandatory)][ValidateSet('Fresh','Repair','Rollback')][string]$Mode,
 [Parameter(Mandatory)][string]$InstallDir,
 [string]$NativeRoot = (Join-Path ${env:ProgramFiles} 'RustyInboxNative'),
 [Parameter(Mandatory)][string]$ShortcutPath,
 [string]$ArchivePath,
 [string]$ArchiveSha256 = 'e306faf19c8131471d6945d7ea25bd7bcf987d8e125716d902d04aa40b5dc7d7',
 [string]$ArchiveUrl = 'https://github.com/tranzistori/Rusty-Inbox/releases/download/v0.2.2-attachment-fix1/rusty-inbox-0.2.2-windows-x64-patched.zip',
 [switch]$ForceClose
)
$ErrorActionPreference='Stop'
$originalHash='e9a72a4713199e319958d850123122ef59724534f42492dfa2fc3eca4e9c7481'
$patchedHash='b9072384b07c11cf8666623aefe1d1bd6f0c43a22c24a143b3b543af5cd8bd3a'
$nativeHash='b9072384b07c11cf8666623aefe1d1bd6f0c43a22c24a143b3b543af5cd8bd3a'
$target=[IO.Path]::GetFullPath($InstallDir).TrimEnd('\')
$linkPath=[IO.Path]::GetFullPath($ShortcutPath)
$exe=Join-Path $target 'rusty-inbox.exe'
$legacyNativeDir=Join-Path ([IO.Path]::GetDirectoryName($target)) 'RustyInbox-native-test'
$legacyNativeExe=Join-Path $legacyNativeDir 'rusty-inbox.exe'
$legacyVbs=Join-Path $target 'rusty-qmlfix-launch.vbs'
$nativeRoot=[IO.Path]::GetFullPath($NativeRoot).TrimEnd('\')
$nativeDir=Join-Path $nativeRoot 'rusty-native-gui'
$nativeExe=Join-Path $nativeDir 'rusty-inbox.exe'
$nativeLauncher=Join-Path $nativeDir 'Launch-Rusty-Inbox.vbs'
$backup=Join-Path $nativeRoot 'rusty-native-original-shortcut.lnk'
$journal=Join-Path $nativeRoot 'rusty-native-journal.txt'
$stage=$null; $shortcutStage=$null; $download=$null; $private=$null; $mutex=$null; $locked=$false
function Hash($p) { (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() }
function CheckHash($p,$h) { if ((Hash $p) -ne $h) { throw "Hash mismatch: $p" } }
function Link($p) { (New-Object -ComObject WScript.Shell).CreateShortcut($p) }
function CheckNoReparse($p) {
 $cur=[IO.Path]::GetFullPath($p)
 while ($cur) { if (Test-Path -LiteralPath $cur) { if ((Get-Item -LiteralPath $cur -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Reparse point refused: $cur" } }; $cur=[IO.Path]::GetDirectoryName($cur) }
}
# Conservative ACL check: reject non-admin mutation rights, regardless of deny ACEs.
function AssertTrustedPath($path, [switch]$AllowShortcutDeleteOnly) {
 if ($AllowShortcutDeleteOnly) {
  if ([IO.Path]::GetExtension($path) -ine '.lnk') { throw 'Delete-only exception requires .lnk.' }
  # Parent must reject untrusted child creation as well as delete and ACL writes.
  AssertTrustedPath ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($path)))
 }
 # Trust only direct *user* members of the local Administrators group, never
 # nested groups or all authenticated users. Resolve its localized name by SID.
 if ($null -eq $script:rustyTrustedSids) {
  $trusted=@('S-1-5-18','S-1-5-32-544','S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464')
  $adminSid=New-Object Security.Principal.SecurityIdentifier('S-1-5-32-544')
  $groupName=$adminSid.Translate([Security.Principal.NTAccount]).Value.Split('\')[-1]
  $group=[ADSI]("WinNT://./$groupName,group")
  foreach ($member in @($group.psbase.Invoke('Members'))) {
   $entry=[ADSI]$member
   if ($entry.SchemaClassName -ieq 'User') {
    $sidBytes=$entry.psbase.InvokeGet('objectSid')
    $trusted += (New-Object Security.Principal.SecurityIdentifier($sidBytes,0)).Value
   }
  }
  $script:rustyTrustedSids=$trusted
 }
 $trusted=$script:rustyTrustedSids
 $cur=[IO.Path]::GetFullPath($path)
 $mustProtect=$cur
 if (!(Test-Path -LiteralPath $mustProtect)) { $mustProtect=[IO.Path]::GetDirectoryName($mustProtect) }
 while ($cur) {
  if (Test-Path -LiteralPath $cur) {
   $item=Get-Item -LiteralPath $cur -Force
   if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Reparse point refused: $cur" }
   $acl=Get-Acl -LiteralPath $cur
   $owner=$acl.GetOwner([Security.Principal.SecurityIdentifier]).Value
   if ($owner -notin $trusted) { throw "Untrusted owner: $cur ($owner)" }
   # Creating unrelated children of an existing ancestor does not permit replacing
   # its protected child; DELETE_CHILD, DELETE, WRITE_DAC/OWNER still fail closed.
   $mask=if ($cur -ieq $mustProtect) { 0x500D0156 } else { 0x500D0150 }
   if ($AllowShortcutDeleteOnly -and $cur -ieq [IO.Path]::GetFullPath($path) -and !$item.PSIsContainer) { $mask = $mask -band (-bnot 0x00010040) }
   foreach ($ace in $acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])) {
    if (($ace.PropagationFlags -band [Security.AccessControl.PropagationFlags]::InheritOnly) -ne 0) { continue }
    if ($ace.AccessControlType -eq 'Allow' -and $ace.IdentityReference.Value -notin $trusted -and (([int]$ace.FileSystemRights -band $mask) -ne 0)) { throw "Untrusted write ACL: $cur ($($ace.IdentityReference.Value))" }
   }
  }
  $cur=[IO.Path]::GetDirectoryName($cur)
 }
}
function AssertTree($p) {
 AssertTrustedPath $p
 if (Test-Path -LiteralPath $p -PathType Container) {
  foreach ($item in (Get-ChildItem -LiteralPath $p -Force -Recurse)) { AssertTrustedPath $item.FullName }
 }
}
function NewPrivateDir($p) {
 $sec=New-Object Security.AccessControl.DirectorySecurity
 $sec.SetAccessRuleProtection($true,$false)
 $sec.SetOwner((New-Object Security.Principal.SecurityIdentifier('S-1-5-18')))
 foreach ($sid in @('S-1-5-18','S-1-5-32-544')) {
  $rule=New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier($sid)), 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')
  $sec.AddAccessRule($rule)
 }
 [IO.Directory]::CreateDirectory($p,$sec) | Out-Null
 AssertTrustedPath $p
}
# The package is staged privately, then made readable/executable but never writable
# by ordinary users before it is moved into its final location.
function GrantUsersReadExecute($p, [bool]$recursive) {
 $sid=New-Object Security.Principal.SecurityIdentifier('S-1-5-32-545')
 $items=@(Get-Item -LiteralPath $p -Force)
 if ($recursive) { $items += @(Get-ChildItem -LiteralPath $p -Force -Recurse) }
 foreach ($item in $items) {
  $acl=Get-Acl -LiteralPath $item.FullName
  $inherit=if ($item.PSIsContainer) { 'ContainerInherit,ObjectInherit' } else { 'None' }
  $rule=New-Object Security.AccessControl.FileSystemAccessRule($sid,'ReadAndExecute',$inherit,'None','Allow')
  $acl.AddAccessRule($rule); Set-Acl -LiteralPath $item.FullName -AclObject $acl
 }
 AssertTree $p
}
function ValidateNativeLink($p) { $l=Link $p; $wscript=Join-Path $env:SystemRoot 'System32\wscript.exe'; if ($l.TargetPath -ine $wscript -or $l.Arguments -ne ('"'+$nativeLauncher+'"') -or $l.WorkingDirectory -ine $nativeDir) { throw 'Native shortcut changed; refusing.' } }
function CheckLegacyState {
 CheckNoReparse $exe; CheckHash $exe $script:legacyExeHash
 if ($script:legacyExeHash -eq $patchedHash) { CheckNoReparse ($exe+'.qmlfix-original'); CheckHash ($exe+'.qmlfix-original') $originalHash }
 if ($script:legacyKind -eq 'test-native') { CheckNoReparse $legacyNativeExe; CheckHash $legacyNativeExe $nativeHash }
 if ($script:legacyKind -eq 'vbs') { CheckNoReparse $legacyVbs; CheckHash $legacyVbs $script:legacyVbsHash }
}
Add-Type @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class RustyProcessNative {
 [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)] public static extern bool QueryFullProcessImageName(IntPtr h, int flags, StringBuilder path, ref int size);
 [DllImport("kernel32.dll", SetLastError=true)] public static extern bool TerminateProcess(IntPtr h, uint code);
}
'@
try {
 # Caller must authenticate the worker before execution; this check is not a signature.
 if (-not $PSCommandPath) { throw 'Worker must run from a trusted script file.' }
 AssertTrustedPath $PSCommandPath
 $mutex=New-Object Threading.Mutex($false,'Global\RustyNativeDeployWorker-v1')
 try { $locked=$mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked=$true; throw 'Abandoned deployment mutex: inspect prior state.' }
 if (!$locked) { throw 'Another deployment is running.' }
 $sys=[IO.Path]::GetFullPath((Join-Path $env:SystemRoot 'System32'))
 AssertTrustedPath $sys; AssertTrustedPath $nativeRoot; AssertTrustedPath $linkPath -AllowShortcutDeleteOnly
 CheckNoReparse $target; CheckNoReparse $exe
 if ($nativeRoot -ieq $target -or $nativeRoot.StartsWith($target+'\',[StringComparison]::OrdinalIgnoreCase) -or $target.StartsWith($nativeRoot+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Original and native directories must be separate.' }
 if ([IO.Path]::GetPathRoot($target) -ine [IO.Path]::GetPathRoot($sys) -or [IO.Path]::GetPathRoot($nativeRoot) -ine [IO.Path]::GetPathRoot($sys) -or [IO.Path]::GetPathRoot($linkPath) -ine [IO.Path]::GetPathRoot($sys)) { throw 'Target, native root, shortcut and System32 staging must be on the same volume.' }
 if (Test-Path -LiteralPath $nativeRoot) { AssertTree $nativeRoot }
 $private=Join-Path $sys ('.rusty-deploy-'+[guid]::NewGuid().ToString('N'))
 NewPrivateDir $private
 CheckNoReparse $target; CheckNoReparse $linkPath
 if ([IO.Path]::GetExtension($linkPath) -ine '.lnk') { throw 'Shortcut must end in .lnk' }
 if (-not (Test-Path -LiteralPath ([IO.Path]::GetDirectoryName($target)) -PathType Container) -or -not (Test-Path -LiteralPath ([IO.Path]::GetDirectoryName($nativeRoot)) -PathType Container) -or -not (Test-Path -LiteralPath ([IO.Path]::GetDirectoryName($linkPath)) -PathType Container)) { throw 'Parent directories must exist.' }
 if ($Mode -eq 'Rollback') {
   $rollbackHash=Hash $exe
   if ($rollbackHash -ne $originalHash -and $rollbackHash -ne $patchedHash) { throw 'Unknown legacy executable.' }
   if ($rollbackHash -eq $patchedHash) { CheckNoReparse ($exe+'.qmlfix-original'); CheckHash ($exe+'.qmlfix-original') $originalHash }
   CheckHash $nativeExe $nativeHash
   if (!(Test-Path -LiteralPath $backup -PathType Leaf) -or !(Test-Path -LiteralPath $journal -PathType Leaf)) { throw 'Missing repair backup/journal.' }
   ValidateNativeLink $linkPath
   $expected=[IO.File]::ReadAllText($journal).Trim(); CheckHash $backup $expected
   $shortcutStage=Join-Path $private 'rollback.lnk'
   [IO.File]::Copy($backup,$shortcutStage,$false)
   $acl=Get-Acl -LiteralPath $linkPath; $linkAclBefore=$acl.Sddl; Set-Acl -LiteralPath $shortcutStage -AclObject $acl
   $replaced=Join-Path $private 'replaced.lnk'
   AssertTrustedPath $linkPath -AllowShortcutDeleteOnly
   if (!(Test-Path -LiteralPath $linkPath -PathType Leaf)) { throw 'Shortcut disappeared before replace.' }
   [IO.File]::Replace($shortcutStage,$linkPath,$replaced); $shortcutStage=$null
   Set-Acl -LiteralPath $linkPath -AclObject $acl
   if ((Get-Acl -LiteralPath $linkPath).Sddl -cne $linkAclBefore) { throw 'Shortcut ACL could not be preserved during rollback.' }
   CheckHash $linkPath $expected
   Write-Output 'ROLLBACK_OK: original shortcut restored; native package and backups retained.'; exit 0
 }
 if ($Mode -eq 'Fresh') {
   if ((Test-Path -LiteralPath $nativeRoot) -or (Test-Path -LiteralPath $linkPath)) { throw 'Fresh target or shortcut already exists; refusing.' }
 } else {
   if (!(Test-Path -LiteralPath $target -PathType Container) -or !(Test-Path -LiteralPath $linkPath -PathType Leaf)) { throw 'Repair requires original installation and shortcut.' }
   $legacyExeHash=Hash $exe
   if ($legacyExeHash -ne $originalHash -and $legacyExeHash -ne $patchedHash) { throw 'Unknown legacy executable.' }
   if ($legacyExeHash -eq $patchedHash) { CheckNoReparse ($exe+'.qmlfix-original'); CheckHash ($exe+'.qmlfix-original') $originalHash }
   if (Test-Path -LiteralPath $nativeRoot) { throw 'Prior native package or backup exists; refusing to overwrite.' }
   $originalLinkHash=Hash $linkPath
   $originalLinkAcl=(Get-Acl -LiteralPath $linkPath).Sddl
   $l=Link $linkPath
   $conhost=Join-Path $env:SystemRoot 'System32\conhost.exe'
   $quotedArgs='--headless "'+$exe+'"'
   $plainArgs='--headless '+$exe
   $recognizedConhost=($l.TargetPath -ieq $conhost -and ($l.Arguments -ieq $quotedArgs -or $l.Arguments -ieq $plainArgs))
   $recognizedDirect=($l.TargetPath -ieq $exe -and $l.Arguments -ceq '')
   $recognizedTest=($legacyExeHash -eq $patchedHash -and $l.TargetPath -ieq $legacyNativeExe -and $l.Arguments -ceq '' -and $l.WorkingDirectory -ieq $legacyNativeDir)
   $recognizedVbs=($legacyExeHash -eq $patchedHash -and $l.TargetPath -ieq (Join-Path $env:SystemRoot 'System32\wscript.exe') -and $l.Arguments -ceq ('"'+$legacyVbs+'" "'+$exe+'"') -and $l.WorkingDirectory -ieq $target)
   $legacyKind='original'
   if ($recognizedTest) { $legacyKind='test-native' }
   elseif ($recognizedVbs) {
     $legacyKind='vbs'; CheckNoReparse $legacyVbs; $legacyVbsHash=Hash $legacyVbs
     if ($legacyVbsHash -notin @('241b679c59205422496a5a328715f3c30321b7500b356f22078602f2a178fe9c','7c28b1f521d6a49d574743cae2912daf6e40aed1f58d2849b74af0d3c4525e0b','dc389235e3260a2c97022dd3c952bf2137b62ef86b4a2a8b0712faa2ebe3142c','e330010735fb1fbe899cafc83724688756899af7a5d010bafb7d18dfb1399124')) { throw 'Unknown VBS launcher.' }
   } elseif ((!$recognizedConhost -and !$recognizedDirect) -or $l.WorkingDirectory -ine $target) { throw "Unrecognized original shortcut: $($l.TargetPath) $($l.Arguments)" }
   CheckLegacyState
 }
 if ($ArchiveSha256 -notmatch '^[0-9a-fA-F]{64}$') { throw 'Release ZIP SHA-256 placeholder must be replaced.' }
 if (!$ArchivePath) {
   if ($ArchiveUrl -notmatch '^https://github\.com/[^/]+/[^/]+/releases/download/[^/]+/[^/]+$' -or $ArchiveUrl -match '/OWNER/REPO/|/TAG/') { throw 'Release URL placeholder must be replaced.' }
   $download=Join-Path $private 'download.zip'
   [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
   $web=New-Object Net.WebClient; try { $web.DownloadFile($ArchiveUrl,$download) } finally { $web.Dispose() }; $ArchivePath=$download
 }
 if (!$download) { $download=Join-Path $private 'input.zip'; [IO.File]::Copy([IO.Path]::GetFullPath($ArchivePath),$download,$false); $ArchivePath=$download }
 CheckHash $ArchivePath $ArchiveSha256
 $stage=Join-Path $private 'package'
 [IO.Directory]::CreateDirectory($stage) | Out-Null
 Add-Type -AssemblyName System.IO.Compression.FileSystem
 $zip=[IO.Compression.ZipFile]::OpenRead([IO.Path]::GetFullPath($ArchivePath))
 try {
   $seen=New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
   foreach ($entry in $zip.Entries) {
     $name=$entry.FullName.Replace('/','\')
     if (!$name -or $name.StartsWith('\') -or $name.Contains(':') -or ($name -split '\\' | Where-Object { $_ -eq '..' -or $_ -eq '.' -or $_ -eq '' })) { throw "Unsafe ZIP entry: $name" }
     if (($entry.ExternalAttributes -shr 16 -band 0xF000) -eq 0xA000) { throw 'ZIP symlink refused.' }
     $out=[IO.Path]::GetFullPath((Join-Path $stage $name))
     if (!$out.StartsWith($stage+'\',[StringComparison]::OrdinalIgnoreCase) -or !$seen.Add($out)) { throw 'ZIP entry escapes or duplicates destination.' }
     [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($out)) | Out-Null
     [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$out,$false)
   }
 } finally { $zip.Dispose() }
 CheckHash (Join-Path $stage 'rusty-inbox.exe') $nativeHash
 # Verify every extracted byte against the already pinned archive.
 $zip=[IO.Compression.ZipFile]::OpenRead([IO.Path]::GetFullPath($ArchivePath)); $sha=[Security.Cryptography.SHA256]::Create()
 try { foreach ($entry in $zip.Entries) { $s=$entry.Open(); try { $h=([BitConverter]::ToString($sha.ComputeHash($s))).Replace('-','').ToLowerInvariant() } finally { $s.Dispose() }; CheckHash (Join-Path $stage ($entry.FullName.Replace('/','\'))) $h } } finally { $sha.Dispose(); $zip.Dispose() }
 GrantUsersReadExecute $stage $true
 $shortcutStage=Join-Path $private 'shortcut.lnk'
 $l=Link $shortcutStage; $wscript=Join-Path $env:SystemRoot 'System32\wscript.exe'; $l.TargetPath=$wscript; $l.Arguments=('"'+$nativeLauncher+'"'); $l.WorkingDirectory=$nativeDir; $l.IconLocation=$nativeExe+',0'; $l.Save()
 ValidateNativeLink $shortcutStage
 if ($Mode -eq 'Repair') {
   AssertTrustedPath $linkPath -AllowShortcutDeleteOnly; CheckNoReparse $exe
   CheckLegacyState; CheckHash $linkPath $originalLinkHash
   if ((Get-Acl -LiteralPath $linkPath).Sddl -cne $originalLinkAcl) { throw 'Original shortcut ACL changed.' }
   NewPrivateDir $nativeRoot
   GrantUsersReadExecute $nativeRoot $false
   [IO.File]::Copy($linkPath,$backup,$false)
   CheckHash $backup $originalLinkHash
   [IO.File]::WriteAllText($journal,$originalLinkHash)
   # Pin a process object/handle, then check its path from that same handle before killing.
   $processes=@(Get-Process -Name 'rusty-inbox' -ErrorAction SilentlyContinue)
   foreach ($p in $processes) {
     try { $handle=$p.Handle; $size=32768; $buf=New-Object Text.StringBuilder $size; if (![RustyProcessNative]::QueryFullProcessImageName($handle,0,$buf,[ref]$size)) { throw 'QueryFullProcessImageName failed' }; $path=$buf.ToString() } catch { throw "Cannot validate process $($p.Id): $($_.Exception.Message)" }
     if ($path -ieq $exe -or ($legacyKind -eq 'test-native' -and $path -ieq $legacyNativeExe)) { if (!$ForceClose) { throw 'Matching application is running; -ForceClose is required (unsaved work may be lost).' }; if (![RustyProcessNative]::TerminateProcess($handle,1)) { throw 'TerminateProcess failed' }; if (!$p.WaitForExit(15000)) { throw 'Could not stop matching process.' } }
   }
   CheckLegacyState
   AssertTrustedPath $linkPath -AllowShortcutDeleteOnly; CheckNoReparse $exe
   CheckHash $linkPath $originalLinkHash
   if ((Get-Acl -LiteralPath $linkPath).Sddl -cne $originalLinkAcl) { throw 'Original shortcut ACL changed.' }

   [IO.Directory]::Move($stage,$nativeDir); $stage=$null
   $acl=Get-Acl -LiteralPath $linkPath; Set-Acl -LiteralPath $shortcutStage -AclObject $acl
   $replaced=Join-Path $private 'replaced.lnk'
   AssertTrustedPath $linkPath -AllowShortcutDeleteOnly
   if (!(Test-Path -LiteralPath $linkPath -PathType Leaf)) { throw 'Shortcut disappeared before replace.' }
   [IO.File]::Replace($shortcutStage,$linkPath,$replaced); $shortcutStage=$null
   Set-Acl -LiteralPath $linkPath -AclObject $acl
   if ((Get-Acl -LiteralPath $linkPath).Sddl -cne $originalLinkAcl) { throw 'Original shortcut ACL could not be preserved.' }
   ValidateNativeLink $linkPath; CheckLegacyState; CheckHash $nativeExe $nativeHash
   Write-Output "REPAIR_OK; original binary untouched; backup $backup"
 } else {
   # Stage needs a versioned subdirectory, since both modes use the same direct shortcut.
   $outer=Join-Path $private 'fresh'
   [IO.Directory]::CreateDirectory($outer) | Out-Null
   GrantUsersReadExecute $outer $false
   GrantUsersReadExecute $shortcutStage $false
   [IO.Directory]::Move($stage,(Join-Path $outer 'rusty-native-gui')); $stage=$outer
   [IO.Directory]::Move($stage,$nativeRoot); $stage=$null
   try { [IO.File]::Move($shortcutStage,$linkPath); $shortcutStage=$null; ValidateNativeLink $linkPath; CheckHash $nativeExe $nativeHash }
   catch { throw "Fresh install incomplete; target retained for inspection: $nativeRoot. $($_.Exception.Message)" }
   Write-Output 'FRESH_OK'
 }
} catch { Write-Error ("FAILED: "+$_.Exception.Message+". Any backups/staging left in place require inspection; no automatic deletion of existing client data.") -ErrorAction Continue; exit 1 }
finally { if ($private -and (Test-Path -LiteralPath $private)) { Remove-Item -LiteralPath $private -Recurse -Force -ErrorAction SilentlyContinue }; if ($locked) { $mutex.ReleaseMutex() }; if ($mutex) { $mutex.Dispose() } }
