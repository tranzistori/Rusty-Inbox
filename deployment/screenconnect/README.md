# Reparare Rusty Inbox prin ScreenConnect

Pentru clienții existenți, folosește comanda din `command-production.txt`.

Comanda:

- se rulează în consola ScreenConnect ca SYSTEM sau Administrator elevat;
- creează un task temporar și revine rapid, pentru a nu depăși timeout-ul ScreenConnect;
- descarcă automat worker-ul și executabilul de pe GitHub;
- folosește commituri fixe și verificări SHA-256;
- păstrează conturile și configurația Rusty Inbox;
- scrie logurile în `C:\Windows\System32\RIF-*`;
- consideră reparația reușită doar când apare `INSTALLER_EXIT=0`.

Comanda nu trebuie modificată și nu trebuie combinată cu o versiune veche care descarcă `worker-production.ps1` la commitul `637e06...`.

Fișier raw pentru copiere directă:

https://raw.githubusercontent.com/tranzistori/Rusty-Inbox/main/deployment/screenconnect/command-production.txt

Nu distribui comanda pe clienți în masă fără un test pe un singur client existent și o verificare a logului final.
