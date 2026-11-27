from pathlib import Path
import hashlib
repo=Path(r'C:\Users\Administrator\AppData\Local\hermes\cache\scratch\rusty-concise-bootstrap\repo')
fixture=Path(r'C:\ProgramData\RIF-fixture-0f4edf55b3dd43b18480ba17630b5774\worker-production.ps1')
def make(url,hash):
    inner="[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12;$b=(New-Object Net.WebClient).DownloadData(''URL'');if(([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($b))).Replace(''-'','''') -ne ''HASH''){throw ''SHA256 mismatch''};& ([ScriptBlock]::Create([Text.Encoding]::UTF8.GetString($b)))".replace('URL',url).replace('HASH',hash)
    return '''powershell.exe -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop';$n='RIF-'+[guid]::NewGuid().ToString('N');$s='''+"'"+inner+"'"+''';$a=New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command '+$s);Register-ScheduledTask -TaskName $n -Action $a -User SYSTEM -RunLevel Highest|Out-Null;Start-ScheduledTask -TaskName $n;Write-Output ('STARTED '+$n)"'''
prod=make('https://raw.githubusercontent.com/tranzistori/Rusty-Inbox/7148f0312c100f1f8e8b007cf58659cb91da106a/worker-production.ps1','070530db4b58ca4fd511aac12fc8dea1d4c0d00e3f0d9121e516e099db5425e0')
test=make(fixture.as_uri(),hashlib.sha256(fixture.read_bytes()).hexdigest())
(repo/'screenconnect-command-short.txt').write_text(prod+'\n',encoding='ascii')
(fixture.parent/'short-scheduler-test.cmd').write_text('@'+test+'\n',encoding='ascii')
print('production length',len(prod),'test file',fixture.parent/'short-scheduler-test.cmd')
