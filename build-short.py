from pathlib import Path
import hashlib
repo=Path(r'C:\Users\Administrator\AppData\Local\hermes\cache\scratch\rusty-concise-bootstrap\repo')
fixture=Path(r'C:\ProgramData\RIF-fixture-0f4edf55b3dd43b18480ba17630b5774\worker-production.ps1')
def make(url,hash):
    inner="[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12;$b=(New-Object Net.WebClient).DownloadData(''URL'');if(([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($b))).Replace(''-'','''') -ne ''HASH''){throw ''SHA256 mismatch''};& ([ScriptBlock]::Create([Text.Encoding]::UTF8.GetString($b)))".replace('URL',url).replace('HASH',hash)
    return '''powershell.exe -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop';$n='RIF-'+[guid]::NewGuid().ToString('N');$s='''+"'"+inner+"'"+''';$a=New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command '+$s);Register-ScheduledTask -TaskName $n -Action $a -User SYSTEM -RunLevel Highest|Out-Null;Start-ScheduledTask -TaskName $n;Write-Output ('STARTED '+$n)"'''
prod=make('https://raw.githubusercontent.com/tranzistori/Rusty-Inbox/05cb94fbc8a2966c571dc66de6359fe841fc4d1d/worker-production.ps1','4894cec886b26d1c2880147971a1dbbfcb71c563d15a4204709141d4e8abc006')
test=make(fixture.as_uri(),hashlib.sha256(fixture.read_bytes()).hexdigest())
(repo/'screenconnect-command-short.txt').write_text(prod+'\n',encoding='ascii')
(fixture.parent/'short-scheduler-test.cmd').write_text('@'+test+'\n',encoding='ascii')
print('production length',len(prod),'test file',fixture.parent/'short-scheduler-test.cmd')
