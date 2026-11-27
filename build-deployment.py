from pathlib import Path
import base64, gzip, hashlib
p=Path(__file__).parent
worker=(p/'worker-production.ps1').read_bytes()
h=hashlib.sha256(worker).hexdigest()
b=base64.b64encode(gzip.compress(worker,mtime=0)).decode()
ps=("$ErrorActionPreference='Stop';$b=[Convert]::FromBase64String('"+b+"');$m=New-Object IO.MemoryStream(,$b);$z=New-Object IO.Compression.GzipStream($m,[IO.Compression.CompressionMode]::Decompress);$o=New-Object IO.MemoryStream;$z.CopyTo($o);$z.Dispose();$x=$o.ToArray();$h=([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($x))).Replace('-','');if($h -ne '"+h+"'){throw 'Worker hash mismatch'};"
    "$id=[guid]::NewGuid().ToString('N');$d=Join-Path $env:SystemRoot ('System32\\RIF-launch-'+$id);$a=New-Object Security.AccessControl.DirectorySecurity;$a.SetAccessRuleProtection($true,$false);foreach($s in 'S-1-5-18','S-1-5-32-544'){$i=New-Object Security.Principal.SecurityIdentifier($s);$r=New-Object Security.AccessControl.FileSystemAccessRule($i,'FullControl','ContainerInherit,ObjectInherit','None','Allow');$a.AddAccessRule($r)};[IO.Directory]::CreateDirectory($d,$a)|Out-Null;$f=Join-Path $d 'worker.ps1';[IO.File]::WriteAllBytes($f,$x);if((Get-FileHash $f).Hash -ne $h){throw 'Worker readback mismatch'};"
    "$n='RIF-'+$id;$act=New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -NonInteractive -ExecutionPolicy Bypass -File '+$f);$pr=New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest;Register-ScheduledTask -TaskName $n -Action $act -Principal $pr|Out-Null;$t=Get-ScheduledTask -TaskName $n;if($t.Principal.UserId -notin @('SYSTEM','S-1-5-18') -or $t.Actions.Arguments -notlike ('*'+$f)){throw 'Task readback mismatch'};Start-ScheduledTask -TaskName $n;Write-Output ('STARTED task='+$n+' worker='+$f);exit 0")
cmd='powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "'+ps+'"'
(p/'screenconnect-command.txt').write_text(cmd+'\n',encoding='ascii')
print('worker SHA256:',h,'command length:',len(cmd))
if len(cmd)>8191: raise SystemExit('exceeds cmd.exe command-line limit')
