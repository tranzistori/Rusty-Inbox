[CmdletBinding()]
param(
 [Parameter(Mandatory)][ValidateSet('Fresh','Repair')][string]$Mode,
 [string]$InstallDir = (Join-Path $env:ProgramData 'RustyInbox'),
 [string]$ShortcutPath = (Join-Path ([Environment]::GetFolderPath('CommonDesktopDirectory')) 'Rusty Inbox.lnk'),
 [string]$NativeRoot = (Join-Path $env:ProgramFiles 'RustyInboxNative'),
 [string]$ArchivePath,
 [string]$WorkerUrl = 'https://raw.githubusercontent.com/tranzistori/Rusty-Inbox/9da72c4a01d263ce5e02ac3d387322ad27a5ea34/deployment/worker.ps1',
 [string]$WorkerHash = 'd22ab400a620b95f1205003798982e652bede2254b00a6636b0e56f515ff683a',
 [string]$LogDir
)
$ErrorActionPreference='Stop'
if (!$LogDir) { $LogDir=Join-Path $env:windir ('System32\RustyDeploy-'+[guid]::NewGuid().ToString('N')) }
$log=Join-Path $LogDir 'deploy.log'
function Log([string]$s) { [IO.File]::AppendAllText($log,([DateTime]::UtcNow.ToString('o')+' '+$s+"`r`n"),[Text.Encoding]::UTF8) }
try {
 if (Test-Path -LiteralPath $LogDir) { throw 'Log directory already exists' }
 $acl=New-Object Security.AccessControl.DirectorySecurity
 $acl.SetAccessRuleProtection($true,$false)
 $acl.SetOwner([Security.Principal.SecurityIdentifier]'S-1-5-18')
 foreach($sid in 'S-1-5-18','S-1-5-32-544') { $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule([Security.Principal.SecurityIdentifier]$sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))) }
 [IO.Directory]::CreateDirectory($LogDir,$acl)|Out-Null
 $actual=Get-Acl -LiteralPath $LogDir
 if (!$actual.AreAccessRulesProtected -or $actual.GetOwner([Security.Principal.SecurityIdentifier]).Value -ne 'S-1-5-18') { throw 'Staging ACL owner/protection mismatch' }
 foreach($ace in $actual.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])) { if($ace.AccessControlType -eq 'Allow' -and $ace.IdentityReference.Value -notin @('S-1-5-18','S-1-5-32-544')) { throw 'Unexpected staging ACL' } }
 Log ('BOOTSTRAP_START identity='+[Security.Principal.WindowsIdentity]::GetCurrent().Name)
 [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
 $wc=New-Object Net.WebClient
 try {$bytes=$wc.DownloadData($WorkerUrl)} finally {$wc.Dispose()}
 $sha=[Security.Cryptography.SHA256]::Create(); try {$hash=([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()} finally {$sha.Dispose()}
 if($hash -ne $WorkerHash.ToLowerInvariant()) { throw ('WORKER_HASH_MISMATCH '+$hash) }
 $file=Join-Path $LogDir 'worker.ps1'; [IO.File]::WriteAllBytes($file,$bytes)
 if((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ine $WorkerHash) { throw 'STAGED_HASH_MISMATCH' }
 Log ('WORKER_HASH_OK '+$hash)
 $argsWorker=@('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',('"'+$file+'"'),'-Mode',$Mode,'-InstallDir',('"'+$InstallDir+'"'),'-ShortcutPath',('"'+$ShortcutPath+'"'),'-NativeRoot',('"'+$NativeRoot+'"'))
 if ($ArchivePath) { $argsWorker+=@('-ArchivePath',('"'+$ArchivePath+'"')) }
 if ($Mode -eq 'Repair') { $argsWorker+='-ForceClose' }
 $ErrorActionPreference='Continue'
 & powershell.exe @argsWorker 2>&1 | Out-String | ForEach-Object { [IO.File]::AppendAllText($log,$_+[Environment]::NewLine,[Text.Encoding]::UTF8) }
 $rc=$LASTEXITCODE; $ErrorActionPreference='Stop'; Log ('WORKER_EXIT='+$rc); Log ('TASK_EXIT='+$rc); exit $rc
} catch {
 try { Log ('BOOTSTRAP_ERROR '+($_ | Out-String)); Log 'TASK_EXIT=1' } catch { [Console]::Error.WriteLine('Unable to write bootstrap log: '+$_) }
 exit 1
}
