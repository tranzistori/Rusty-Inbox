$ErrorActionPreference='Stop'
$root=Join-Path $env:SystemRoot ('System32\RIF-'+[guid]::NewGuid().ToString('N'))
$log=Join-Path $root 'task.log'
try {
 $acl=New-Object Security.AccessControl.DirectorySecurity
 $acl.SetAccessRuleProtection($true,$false)
 foreach($sid in 'S-1-5-18','S-1-5-32-544') {
  $id=New-Object Security.Principal.SecurityIdentifier($sid)
  $rule=New-Object Security.AccessControl.FileSystemAccessRule($id,'FullControl','ContainerInherit,ObjectInherit','None','Allow')
  $acl.AddAccessRule($rule)
 }
 [IO.Directory]::CreateDirectory($root,$acl)|Out-Null
 if ($PSCommandPath) { [IO.File]::WriteAllText((Join-Path (Split-Path -Parent $PSCommandPath) 'log-path.txt'),$log) }
 function Log($s) { [IO.File]::AppendAllText($log,((Get-Date -Format o)+' '+$s+"`r`n")) }
 Log ('START task=RustyInboxBootstrap identity='+[Security.Principal.WindowsIdentity]::GetCurrent().Name)
 [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
 $client=New-Object Net.WebClient
 foreach($item in @(@('install-patch-no-console.ps1','4fd9f6c2352441ccc4513fd38c99bd500ee026f03230450df7f4b41b8f61902b'),@('rusty-inbox-patched.exe','b9072384b07c11cf8666623aefe1d1bd6f0c43a22c24a143b3b543af5cd8bd3a'))) {
  $dest=Join-Path $root $item[0]
  Log ('DOWNLOAD '+$item[0])
  $client.DownloadFile(('https://raw.githubusercontent.com/tranzistori/Rusty-Inbox/85db95d2a543a992f09cc5259d04f7a6076d26db/'+$item[0]),$dest)
  if ((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ine $item[1]) { throw ('SHA256 mismatch: '+$item[0]) }
  Log ('SHA256_OK '+$item[0]+' '+$item[1])
 }
 $client.Dispose()
 $exe='C:\ProgramData\RustyInbox\rusty-inbox.exe';$link='C:\Users\Public\Desktop\Rusty Inbox.lnk';$hash=(Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
 $orig='e9a72a4713199e319958d850123122ef59724534f42492dfa2fc3eca4e9c7481'
 if ($hash -ieq $orig) { $action='Install' }
 elseif ($hash -ieq 'b9072384b07c11cf8666623aefe1d1bd6f0c43a22c24a143b3b543af5cd8bd3a') {
  $shell=New-Object -ComObject WScript.Shell;$shortcut=$shell.CreateShortcut($link)
  $dir=[IO.Path]::GetDirectoryName($exe);$vbs=Join-Path $dir 'rusty-qmlfix-launch.vbs'
  $wscript=Join-Path $env:SystemRoot 'System32\wscript.exe'
  if ($shortcut.TargetPath -ieq $wscript -and $shortcut.Arguments -ceq ('"'+$vbs+'" "'+$exe+'"') -and (Test-Path -LiteralPath $vbs -PathType Leaf) -and (Test-Path -LiteralPath ($link+'.qmlfix-original') -PathType Leaf) -and (Test-Path -LiteralPath ($exe+'.qmlfix-original') -PathType Leaf) -and (Get-FileHash -LiteralPath ($exe+'.qmlfix-original')).Hash -ieq $orig) {
   $old='shell.Run Chr(34) & exe & Chr(34), 0, False';$new='shell.Run Chr(34) & exe & Chr(34), 1, False'
   $content=[IO.File]::ReadAllText($vbs)
   $vbsHash=(Get-FileHash -LiteralPath $vbs -Algorithm SHA256).Hash
   if ($vbsHash -in @('dc389235e3260a2c97022dd3c952bf2137b62ef86b4a2a8b0712faa2ebe3142c','e330010735fb1fbe899cafc83724688756899af7a5d010bafb7d18dfb1399124')) { Log 'ALREADY_INSTALLED_VISIBLE';exit 0 }
   if ((Get-FileHash -LiteralPath $vbs).Hash -notin @('241b679c59205422496a5a328715f3c30321b7500b356f22078602f2a178fe9c','7c28b1f521d6a49d574743cae2912daf6e40aed1f58d2849b74af0d3c4525e0b') -or -not $content.Contains($old) -or $content.Contains($new)) { throw 'Unknown VBS launcher; refusing repair' }
   $backupVbs=$vbs+'.hidden-original';$stageVbs=$vbs+'.repair-stage'
   if ((Test-Path -LiteralPath $backupVbs) -or (Test-Path -LiteralPath $stageVbs)) { throw 'Existing launcher repair files; refusing repair' }
   [IO.File]::WriteAllText($stageVbs,$content.Replace($old,$new),[Text.Encoding]::ASCII)
   Set-Acl -LiteralPath $stageVbs -AclObject (Get-Acl -LiteralPath $vbs)
   [IO.File]::Replace($stageVbs,$vbs,$backupVbs)
   if (-not ([IO.File]::ReadAllText($vbs).Contains($new))) { throw 'Launcher repair verification failed' }
   Log 'REPAIRED_HIDDEN_LAUNCHER';exit 0
  }
  $action='Upgrade'
 } else { throw 'Unknown executable hash; refusing to modify' }
 # The operator authorized forced closure of this exact installation. A process
 # handle pins identity so PID reuse cannot redirect termination.
 Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class RIFProcess {
 [DllImport("kernel32.dll", SetLastError=true)] public static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
 [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)] public static extern bool QueryFullProcessImageName(IntPtr handle, int flags, StringBuilder path, ref int size);
 [DllImport("kernel32.dll", SetLastError=true)] public static extern bool TerminateProcess(IntPtr handle, uint exitCode);
 [DllImport("kernel32.dll", SetLastError=true)] public static extern uint WaitForSingleObject(IntPtr handle, uint milliseconds);
 [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr handle);
}
'@
 $name=[IO.Path]::GetFileName($exe).Replace("'","''")
 foreach ($candidate in @(Get-CimInstance Win32_Process -Filter "Name='$name'")) {
  if (-not $candidate.ExecutablePath) { throw "Cannot establish executable path for PID $($candidate.ProcessId); refusing to proceed" }
  if ([IO.Path]::GetFullPath($candidate.ExecutablePath) -ine [IO.Path]::GetFullPath($exe)) { continue }
  $h=[RIFProcess]::OpenProcess(0x101001,$false,[int]$candidate.ProcessId)
  if ($h -eq [IntPtr]::Zero) { throw "Cannot open target PID $($candidate.ProcessId); refusing to proceed" }
  try {
   $buf=New-Object Text.StringBuilder 32768;$len=$buf.Capacity
   if (-not [RIFProcess]::QueryFullProcessImageName($h,0,$buf,[ref]$len)) { throw 'Cannot verify target process handle path' }
   if ([IO.Path]::GetFullPath($buf.ToString()) -ine [IO.Path]::GetFullPath($exe)) { throw 'Process identity changed; refusing to terminate' }
   Log ('STOP_FORCE pid='+$candidate.ProcessId)
   $wait=[RIFProcess]::WaitForSingleObject($h,0)
   if ($wait -eq 258) {
    if (-not [RIFProcess]::TerminateProcess($h,1)) { if ([RIFProcess]::WaitForSingleObject($h,0) -ne 0) { throw 'Forced termination failed' } }
    $wait=[RIFProcess]::WaitForSingleObject($h,5000)
   }
   if ($wait -ne 0) { throw "Target process did not exit; wait result=$wait" }
   Log ('STOPPED pid='+$candidate.ProcessId)
  } finally { [void][RIFProcess]::CloseHandle($h) }
 }
 Log ('INSTALLER_START action='+$action)
 Log 'TARGET_ACL_NOT_VALIDATED'
 $src=Join-Path $root 'install-patch-no-console.ps1';$text=[IO.File]::ReadAllText($src)
 $hidden='shell.Run Chr(34) & exe & Chr(34), 0, False';$visible='shell.Run Chr(34) & exe & Chr(34), 1, False'
 if (([regex]::Matches($text,[regex]::Escape($hidden))).Count -ne 2) { throw 'Unexpected pinned launcher contents' }
 $text=$text.Replace($hidden,$visible)
 Log 'PATCHED_PINNED_INSTALLER_LAUNCHER_VISIBLE'
 $needle='[IO.File]::Replace('; if (([regex]::Matches($text,[regex]::Escape($needle))).Count -ne 5) { throw 'Unexpected installer replacement sites' }
 $text=$text.Replace('[IO.File]::Replace($stage,$exe,$oldExe)', 'Set-Acl -LiteralPath $stage -AclObject (Get-Acl -LiteralPath $exe); [IO.File]::Replace($stage,$exe,$oldExe)').Replace('[IO.File]::Replace($shortcutStage,$shortcut,$oldShortcut)', 'Set-Acl -LiteralPath $shortcutStage -AclObject (Get-Acl -LiteralPath $shortcut); [IO.File]::Replace($shortcutStage,$shortcut,$oldShortcut)')
 $adjusted=Join-Path $root 'install-visible.ps1';[IO.File]::WriteAllText($adjusted,$text,[Text.Encoding]::UTF8)
 Log 'INSTALLER_USES_ATOMIC_REPLACEMENT'
 & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $adjusted -Action $action -ExePath 'C:\ProgramData\RustyInbox\rusty-inbox.exe' -ShortcutPath 'C:\Users\Public\Desktop\Rusty Inbox.lnk' -PatchPath (Join-Path $root 'rusty-inbox-patched.exe') *>> (Join-Path $root 'installer-output.log')
 $code=$LASTEXITCODE
 Log ('INSTALLER_EXIT='+$code)
 exit $code
} catch {
 try { Log ('ERROR '+$_.Exception.ToString()) } catch { }
 exit 1
}