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
  if ($shortcut.TargetPath -ieq $wscript -and $shortcut.Arguments -ceq ('"'+$vbs+'" "'+$exe+'"') -and (Test-Path -LiteralPath $vbs -PathType Leaf) -and (Get-FileHash -LiteralPath $vbs).Hash -in @('241b679c59205422496a5a328715f3c30321b7500b356f22078602f2a178fe9c','7c28b1f521d6a49d574743cae2912daf6e40aed1f58d2849b74af0d3c4525e0b') -and (Test-Path -LiteralPath ($link+'.qmlfix-original') -PathType Leaf) -and (Test-Path -LiteralPath ($exe+'.qmlfix-original') -PathType Leaf) -and (Get-FileHash -LiteralPath ($exe+'.qmlfix-original')).Hash -ieq $orig) { Log 'ALREADY_INSTALLED';exit 0 }
  $action='Upgrade'
 } else { throw 'Unknown executable hash; refusing to modify' }
 Log ('INSTALLER_START action='+$action)
 Log 'TARGET_ACL_UNCHANGED_AND_NOT_VALIDATED'
 $src=Join-Path $root 'install-patch-no-console.ps1';$text=[IO.File]::ReadAllText($src)
 $needle='[IO.File]::Replace('; if (([regex]::Matches($text,[regex]::Escape($needle))).Count -ne 5) { throw 'Unexpected installer replacement sites' }
 $fn=@'
function PreserveFile([string]$source,[string]$destination,[string]$journal) {
 [IO.File]::Copy($destination,$journal,$false)
 $inputStream=[IO.File]::Open($source,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
 try { $outputStream=[IO.File]::Open($destination,[IO.FileMode]::Open,[IO.FileAccess]::Write,[IO.FileShare]::None)
  try { $inputStream.CopyTo($outputStream);$outputStream.SetLength($inputStream.Length);$outputStream.Flush($true) } finally { $outputStream.Dispose() }
 } finally { $inputStream.Dispose() }
 [IO.File]::Delete($source)
}
'@
 $text=$text.Replace($needle,'PreserveFile(')
 # PowerShell function calls use space-separated arguments rather than .NET syntax.
 $text=$text.Replace('PreserveFile($stage,$exe,$oldExe)','PreserveFile $stage $exe $oldExe').Replace('PreserveFile($shortcutStage,$shortcut,$oldShortcut)','PreserveFile $shortcutStage $shortcut $oldShortcut')
 $marker=[string]::Concat('$ErrorActionPreference=',[char]39,'Stop',[char]39); if (-not $text.Contains($marker)) { throw 'Installer marker missing' }; $text=$text.Replace($marker,($marker+"`r`n"+$fn))
 $adjusted=Join-Path $root 'install-preserve-acl.ps1';[IO.File]::WriteAllText($adjusted,$text,[Text.Encoding]::UTF8)
 Log 'INSTALLER_ADAPTED_IN_PLACE_WRITES_NOT_ATOMIC'
 & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $adjusted -Action $action -ExePath 'C:\ProgramData\RustyInbox\rusty-inbox.exe' -ShortcutPath 'C:\Users\Public\Desktop\Rusty Inbox.lnk' -PatchPath (Join-Path $root 'rusty-inbox-patched.exe') *>> (Join-Path $root 'installer-output.log')
 $code=$LASTEXITCODE
 Log ('INSTALLER_EXIT='+$code)
 exit $code
} catch {
 try { Log ('ERROR '+$_.Exception.ToString()) } catch { }
 exit 1
}