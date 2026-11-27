# Rusty Inbox 0.2.2 — Windows attachment workaround

> **Temporarily unavailable:** the current deployment command does not support all existing `conhost --headless` shortcuts. Do not run it while the corrected GUI build and deployment are being tested.

Unofficial patch for the portable Windows x64 build of [Rusty Inbox v0.2.2](https://github.com/karem505/rusty-inbox). It corrects conversion of local drive-letter file URLs in the composer. The application is distributed by its original authors under MIT or Apache-2.0; original license texts are included. This is a modified binary, not an official release, and is not digitally signed.

This workaround is limited to the exact upstream executable SHA-256 `e9a72a4713199e319958d850123122ef59724534f42492dfa2fc3eca4e9c7481`. Patched SHA-256: `b9072384b07c11cf8666623aefe1d1bd6f0c43a22c24a143b3b543af5cd8bd3a`. The patched binary must run with `QML_DISABLE_DISK_CACHE=1` to use the changed embedded QML. `install-patch-no-console.ps1` changes the specified shortcut accordingly without a visible console, keeps backups, refuses replacement while the app is running and does not modify account files. Other shortcuts or direct launches are not fixed. Updating the app can overwrite the patch. Close the app normally before installing to avoid losing unsaved work. A native file picker test passed; drag-and-drop and email delivery were not verified.

Only use for a matching installation. An incomplete operation may require manual recovery from backups. See the source patch script for reproducibility. Repository content does not include email account data.

## Downloads and source

- [Windows x64 release ZIP and executable](https://github.com/tranzistori/Rusty-Inbox/releases/tag/v0.2.2-attachment-fix1). Extract the full ZIP and run `Launch-Rusty-Inbox.vbs`; the standalone executable is not a complete installation.
- [Complete upstream v0.2.2 source with path fix](source/). The source-level fix and the distributed patched executable are two independently prepared fixes; the binary was not built from this source on this machine.
- [Fresh per-user installation](FRESH-INSTALL.md).

## ScreenConnect CMD (administrator)

Comanda pentru repararea instalărilor existente este retrasă temporar. Va fi publicată aici după verificarea versiunii corectate.
