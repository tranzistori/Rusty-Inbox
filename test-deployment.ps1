$ErrorActionPreference='Stop'
$base=Join-Path $env:ProgramData ('RIF-fixture-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $base | Out-Null
$exe=Join-Path $base 'fixture-app.exe';$link=Join-Path $base 'fixture shortcut.lnk'
$profile=Join-Path $base 'profile';New-Item -ItemType Directory $profile | Out-Null
$env:APPDATA=Join-Path $profile 'Roaming';$env:LOCALAPPDATA=Join-Path $profile 'Local';$env:USERPROFILE=$profile
New-Item -ItemType Directory $env:APPDATA,$env:LOCALAPPDATA | Out-Null
$sentinel=Join-Path $env:APPDATA 'accounts.fixture';[IO.File]::WriteAllText($sentinel,'do not change')
Expand-Archive -LiteralPath 'C:\Users\Administrator\AppData\Local\hermes\cache\scratch\rusty-upstream-022.zip' -DestinationPath $base
Move-Item (Join-Path $base 'rusty-inbox.exe') $exe
if ((Get-FileHash $exe).Hash -ne 'e9a72a4713199e319958d850123122ef59724534f42492dfa2fc3eca4e9c7481') { throw 'fixture original hash mismatch' }
$shell=New-Object -ComObject WScript.Shell;$sc=$shell.CreateShortcut($link);$sc.TargetPath=$exe;$sc.WorkingDirectory=$base;$sc.Save()
$aclExe=(Get-Acl $exe).Sddl;$aclLink=(Get-Acl $link).Sddl;$accountHash=(Get-FileHash $sentinel).Hash
$worker=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'worker-production.ps1'))
$worker=$worker.Replace('C:\ProgramData\RustyInbox\rusty-inbox.exe',$exe).Replace('C:\Users\Public\Desktop\Rusty Inbox.lnk',$link)
# Keep protected logs inside the fixture, not System32.
$worker=$worker.Replace("Join-Path `$env:SystemRoot ('System32\RIF-'+[guid]::NewGuid().ToString('N'))", "Join-Path '$base' ('RIF-'+[guid]::NewGuid().ToString('N'))")
$testWorker=Join-Path $base 'worker-production.ps1';[IO.File]::WriteAllText($testWorker,$worker,(New-Object Text.UTF8Encoding($false)))
Copy-Item (Join-Path $PSScriptRoot 'build-deployment.py') $base
& python (Join-Path $base 'build-deployment.py')
if ($LASTEXITCODE) { throw 'fixture command generation failed' }
$command=Get-Content (Join-Path $base 'screenconnect-command.txt') -Raw
$cmdFile=Join-Path $base 'fixture-command.cmd';[IO.File]::WriteAllText($cmdFile,('@'+$command),[Text.Encoding]::ASCII)
function RunWorker($expected) {
 $before=@(Get-ChildItem $base -Filter task.log -Recurse | ForEach-Object FullName)
 $sw=[Diagnostics.Stopwatch]::StartNew();$output=& cmd.exe /c $cmdFile 2>&1;$result=$LASTEXITCODE;$sw.Stop()
 Write-Host ($output -join "`n");Write-Host "LAUNCH_SECONDS=$($sw.Elapsed.TotalSeconds)"
 if($result -ne 0 -or $sw.Elapsed.TotalSeconds -ge 10){throw 'scheduler launch failed or timed out'}
 $match=[regex]::Match(($output -join "`n"),'STARTED task=(RIF-[0-9a-f]+) worker=(\S+)')
 if(!$match.Success){throw 'task start output missing'}
 $task=$match.Groups[1].Value;$workerFile=$match.Groups[2].Value
 $log=$null;$text='';for($i=0;$i -lt 180;$i++){Start-Sleep -Seconds 1;$log=Get-ChildItem $base -Filter task.log -Recurse | Where-Object { $_.FullName -notin $before } | Sort-Object LastWriteTime -Descending | Select-Object -First 1;if($log){$text=Get-Content $log.FullName -Raw;if($text.Contains($expected) -or $text.Contains('ERROR ')){break}}}
 $info=Get-ScheduledTaskInfo -TaskName $task;Write-Host "WORKER $expected TASK=$task RESULT=$($info.LastTaskResult) LOG=$($log.FullName) `n$text"
 $pointer=Join-Path (Split-Path $workerFile) 'log-path.txt';if ((Get-Content -LiteralPath $pointer -Raw) -ne $log.FullName) { throw 'Log pointer mismatch' }
 Unregister-ScheduledTask -TaskName $task -Confirm:$false;Remove-Item (Split-Path $workerFile) -Recurse -Force
 if(!$text.Contains($expected) -or !$text.Contains('identity=NT AUTHORITY\SYSTEM')){throw 'SYSTEM worker failed'}
 if((Get-Acl $exe).Sddl -cne $aclExe -or (Get-Acl $link).Sddl -cne $aclLink -or (Get-FileHash $sentinel).Hash -ne $accountHash){throw 'ACL or account sentinel changed'}
}
# Real upstream application in the interactive fixture profile; SYSTEM cannot
# necessarily send WM_CLOSE across sessions and must fall back to termination.
$running=Start-Process -FilePath $exe -WorkingDirectory $base -PassThru
Start-Sleep -Seconds 8
if ($running.HasExited) { throw 'Original fixture app exited before install' }
Write-Host "ORIGINAL_RUNNING pid=$($running.Id)"
RunWorker 'INSTALLER_EXIT=0'
$running.Refresh();if (!$running.HasExited) { throw 'Original fixture process still running' }
$installLog=Get-ChildItem $base -Filter task.log -Recurse | Where-Object { (Get-Content $_.FullName -Raw).Contains('INSTALLER_EXIT=0') } | Select-Object -First 1
$installText=Get-Content $installLog.FullName -Raw
if (!$installText.Contains("STOP_FORCE pid=$($running.Id)") -or !$installText.Contains("STOPPED pid=$($running.Id)")) { throw 'Process stop was not logged' }
Write-Host "FORCE_FALLBACK=$($installText.Contains('STOP_FORCE pid='+$running.Id))"
if((Get-FileHash $exe).Hash -ne 'b9072384b07c11cf8666623aefe1d1bd6f0c43a22c24a143b3b543af5cd8bd3a'){throw 'patch mismatch'}
$vbs=Join-Path $base 'rusty-qmlfix-launch.vbs';$v=[IO.File]::ReadAllText($vbs)
if(!$v.Contains('shell.Run Chr(34) & exe & Chr(34), 1, False')){throw 'launcher hidden'}
$sc=(New-Object -ComObject WScript.Shell).CreateShortcut($link);if($sc.TargetPath -ine "$env:SystemRoot\System32\wscript.exe" -or $sc.Arguments -cne ('"'+$vbs+'" "'+$exe+'"')) {throw "bad shortcut target=$($sc.TargetPath) expected=$env:SystemRoot\System32\wscript.exe args=$($sc.Arguments) expect=$('"'+$vbs+'" "'+$exe+'"')"}
RunWorker 'ALREADY_INSTALLED_VISIBLE'
[IO.File]::WriteAllText($vbs,$v.Replace(', 1, False',', 0, False'),[Text.Encoding]::ASCII)
RunWorker 'REPAIRED_HIDDEN_LAUNCHER'
if ((Get-FileHash $vbs).Hash -ne 'dc389235e3260a2c97022dd3c952bf2137b62ef86b4a2a8b0712faa2ebe3142c') {throw 'repair hash mismatch'}
RunWorker 'ALREADY_INSTALLED_VISIBLE'
Write-Host "PASS installation, shortcut, visible style, repair, idempotency, ACLs, isolated sentinel; fixture=$base"
# Launch in this interactive session under the isolated environment, never the real profile.
Start-Process $link
$p=$null;for($i=0;$i -lt 60;$i++){Start-Sleep -Milliseconds 500;$p=Get-Process fixture-app -ErrorAction SilentlyContinue;if($p -and $p.MainWindowHandle -ne 0){break}}
if(!$p){throw 'fixture process did not start'}
Add-Type 'using System;using System.Runtime.InteropServices; public static class RIFWindow { [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h); [DllImport("kernel32.dll")] public static extern IntPtr OpenProcess(uint a,bool b,int p); [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h); }'
$visible=$p.MainWindowHandle -ne 0 -and [RIFWindow]::IsWindowVisible($p.MainWindowHandle)
Write-Host "REAL_EXECUTABLE pid=$($p.Id) hwnd=$($p.MainWindowHandle) visible=$visible title=$($p.MainWindowTitle)"
$p.CloseMainWindow() | Out-Null
Start-Sleep 3
if(Get-Process -Id $p.Id -ErrorAction SilentlyContinue){Stop-Process -Id $p.Id -Force}
if(!$visible){throw 'fixture window not visible'}
