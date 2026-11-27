# Fresh portable install (Windows x64)

Put `install-fresh.ps1` and the unmodified `rusty-inbox-patched.exe` from this project in the same directory. In a normal, non-elevated Windows PowerShell session run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install-fresh.ps1
```

This downloads the official [v0.2.2 Windows portable archive](https://github.com/karem505/rusty-inbox/releases/tag/v0.2.2), checks its SHA-256 (`f5c4fa6b401d30ebc17aafc7ab46b69d2f23905995c8b0aacaa29e590ec76bea`, recorded from the release API), validates the original and patched executables, then installs to `%LOCALAPPDATA%\RustyInbox-Patched-0.2.2`. Launch via **Rusty Inbox.lnk** in that folder; it invokes `wscript.exe` and a VBS launcher to set `QML_DISABLE_DISK_CACHE=1` without a console. Direct exe launches lack this setting. Windows Script Host must be enabled.

No registry, account files, other installations, privilege settings or existing target directories are changed. This is fresh-install-only: if the destination exists, the script refuses to proceed; it does not upgrade existing installations. Use `-InstallDir` to select a different absent folder whose parent already exists. Short paths may be necessary on Windows systems without long-path support. A manually downloaded archive can be supplied with `-ArchivePath`; the same pinned digest is always checked. The archive and executable pins are specific to v0.2.2; no hash is inferred from untrusted downloads.

The patched executable is unofficial and unsigned. Installation does not launch the app. Existing account data is not migrated or verified, and the new copy may use the same user profile as another installation; close other copies and back up accounts before first launch. Installation needs network access unless an archive is supplied. Download or verification failure aborts before publishing the staged folder.

For isolated tests, supply the path of the official ZIP to `test-install-fresh.ps1 -ArchivePath <path>`; add `-Online` to exercise network download as well. Tests use disposable scratch directories and a dummy GUI executable to check launcher environment inheritance.
