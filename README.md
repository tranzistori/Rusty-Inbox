# Rusty Inbox — Windows

Versiune neoficială Rusty Inbox 0.2.2 cu atașamente reparate și aplicație grafică fără consolă. Pachetul este nesemnat digital.

## ScreenConnect — repararea clienților existenți

Folosește **doar comanda din fișierul de mai jos**:

[Deschide comanda finală pentru ScreenConnect](deployment/screenconnect/command-attachment-repair.txt)

Link raw pentru copiere directă:

```text
https://raw.githubusercontent.com/tranzistori/Rusty-Inbox/main/deployment/screenconnect/command-attachment-repair.txt
```

Comanda rulează ca SYSTEM, descarcă worker-ul și ZIP-ul `v0.2.2-attachment-fix1`, verifică SHA-256, păstrează configurația existentă, instalează pachetul nou în `C:\Program Files\RustyInboxNative` și schimbă shortcut-ul către `Launch-Rusty-Inbox.vbs`, fără terminal.

Salvează ciornele înainte de rulare: reparația închide forțat Rusty Inbox. `START_REQUESTED` indică doar pornirea taskului; succesul se verifică prin `WORKER_EXIT=0` în log.

## Pachetul aplicației

[Descarcă ZIP-ul Windows cu remedierea atașamentelor](https://github.com/tranzistori/Rusty-Inbox/releases/download/v0.2.2-attachment-fix1/rusty-inbox-0.2.2-windows-x64-patched.zip)

ZIP-ul trebuie extras complet, iar pornirea se face prin `Launch-Rusty-Inbox.vbs`, nu direct prin executabil.
