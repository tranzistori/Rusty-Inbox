# Rusty Inbox — Windows

Versiune neoficială Rusty Inbox 0.2.2 cu atașamente reparate și aplicație grafică fără consolă. Pachetul este nesemnat digital.

## ScreenConnect: CMD ca administrator

Comenzile creează un task SYSTEM și revin imediat; instalarea continuă în fundal. Reparația închide forțat aplicația și poate pierde ciornele nesalvate. Directorul vechi și datele conturilor nu sunt șterse. Sunt acceptate doar versiunile și scurtăturile recunoscute; dacă instalarea este diferită, operația se oprește.

### Repară o instalare existentă

```cmd
powershell.exe -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop';$n='RustyBootstrap-'+[guid]::NewGuid().ToString('N');$s='$ErrorActionPreference=''Stop'';try{[Net.ServicePointManager]::SecurityProtocol=3072;$b=(New-Object Net.WebClient).DownloadData(''https://raw.githubusercontent.com/tranzistori/Rusty-Inbox/42d27402b5ff70669053a01e186eaefd60433c61/deployment/bootstrap.ps1'');$h=([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($b))).Replace(''-'','''');if($h -ne ''8428c323ee9513f2b3e6a595b17a4b827a5e1e5c12fae24e8349d1da2427b929''){throw ''BOOTSTRAP_HASH_MISMATCH''};& ([ScriptBlock]::Create([Text.Encoding]::UTF8.GetString($b))) -Mode ''Repair'' -InstallDir ''C:\ProgramData\RustyInbox'' -NativeRoot ''C:\Program Files\RustyInboxNative'' -ShortcutPath ''C:\Users\Public\Desktop\Rusty Inbox.lnk''}catch{try{[IO.File]::AppendAllText($env:windir+''\System32\RustyBootstrap-error.log'',([DateTime]::UtcNow.ToString(''o'')+'' ''+$_+[Environment]::NewLine))}catch{};exit 1}';$a=New-ScheduledTaskAction -Execute powershell.exe -Argument ('-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand '+[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($s)));Register-ScheduledTask -TaskName $n -Action $a -User SYSTEM -RunLevel Highest|Out-Null;Start-ScheduledTask $n;Write-Output $n"
```

### Instalare nouă

Doar dacă nu există deja scurtătura Rusty Inbox sau directorul `C:\Program Files\RustyInboxNative`; nu suprascrie o instalare existentă.

```cmd
powershell.exe -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop';$n='RustyBootstrap-'+[guid]::NewGuid().ToString('N');$s='$ErrorActionPreference=''Stop'';try{[Net.ServicePointManager]::SecurityProtocol=3072;$b=(New-Object Net.WebClient).DownloadData(''https://raw.githubusercontent.com/tranzistori/Rusty-Inbox/42d27402b5ff70669053a01e186eaefd60433c61/deployment/bootstrap.ps1'');$h=([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($b))).Replace(''-'','''');if($h -ne ''8428c323ee9513f2b3e6a595b17a4b827a5e1e5c12fae24e8349d1da2427b929''){throw ''BOOTSTRAP_HASH_MISMATCH''};& ([ScriptBlock]::Create([Text.Encoding]::UTF8.GetString($b))) -Mode ''Fresh'' -InstallDir ''C:\ProgramData\RustyInbox'' -NativeRoot ''C:\Program Files\RustyInboxNative'' -ShortcutPath ''C:\Users\Public\Desktop\Rusty Inbox.lnk''}catch{try{[IO.File]::AppendAllText($env:windir+''\System32\RustyBootstrap-error.log'',([DateTime]::UtcNow.ToString(''o'')+'' ''+$_+[Environment]::NewLine))}catch{};exit 1}';$a=New-ScheduledTaskAction -Execute powershell.exe -Argument ('-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand '+[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($s)));Register-ScheduledTask -TaskName $n -Action $a -User SYSTEM -RunLevel Highest|Out-Null;Start-ScheduledTask $n;Write-Output $n"
```

## Verifică rezultatul

Numele afișat de comandă confirmă numai pornirea taskului, nu instalarea. După 1–2 minute, în CMD administrator:

```cmd
powershell.exe -NoProfile -Command "$p=Get-ChildItem C:\Windows\System32\RustyDeploy-*\deploy.log | Sort-Object LastWriteTime -Descending | Select-Object -First 1; if($p){Get-Content $p.FullName}; if(Test-Path C:\Windows\System32\RustyBootstrap-error.log){Get-Content C:\Windows\System32\RustyBootstrap-error.log}"
```

`REPAIR_OK` sau `FRESH_OK`, urmat de `WORKER_EXIT=0`, indică succesul. Dacă apare o eroare, păstrează logul și backupurile pentru verificare; nu șterge directoarele vechi.

[Testele](https://github.com/tranzistori/Rusty-Inbox/releases/tag/v0.2.2-native1): selecția atașamentelor a fost verificată într-un cont de test offline. Drag-and-drop, trimiterea de email și ScreenConnect real nu au fost verificate. [Descarcă pachetul complet](https://github.com/tranzistori/Rusty-Inbox/releases/tag/v0.2.2-native1); codul sursă este în `source/`.
