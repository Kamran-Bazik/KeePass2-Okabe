# KeePass2-Okabe

An **unofficial** build of [KeePass 2.62](https://keepass.info/) by Dominik Reichl, made from the author's own source zip.
It is **not signed by the author**, not made, checked or endorsed by them. If you want the author's build, get it from
keepass.info.

This repo holds only the recipe: a patch, tests and the workflow. KeePass is free software under the GNU GPL, version 2 or
later. The complete source of this build is `KeePass-2.62-Source.zip` from the
[KeePass project on SourceForge](https://sourceforge.net/projects/keepass/files/KeePass%202.x/2.62/)
(sha256 `9c07b0539a013ee5e22b26fd806e472c1858bc2f3f7b3b4406f4404774263ac0`, as published on
[keepass.info/integrity.html](https://keepass.info/integrity.html)) plus `okabe/patch.py`. The workflow stops if the hash differs.

## What is different from the official portable zip

- **No automatic update check**, no question to turn it on, and no such option. *Help > Check for Updates* still works:
  it contacts the author's server only when you click it. Look for new versions yourself now and then.
- **Settings stay beside the exe** (`KeePass.config.xml` is included). Compiled `.plgx` plugins are still cached in
  `%LOCALAPPDATA%\KeePass\PluginCache`, as upstream does.
- **No signing key.** *Help > About* shows "Okabe, unofficial".
- `KeePassLibN` (faster key derivation, process protection) is built from source for x64 and x86. The ARM64 one is left
  out; KeePass then uses its slower built-in code.
- `ShInstUtil.exe` is left out. It only serves the installer (native image, preload at login, shortcuts).
- `KeePass.chm` is left out; help opens the website.

## Plugins

KeePass loads every plugin in `Plugins\` (and plugin files beside the exe) with full access to your open passwords and
without a signature check. Add only plugins you trust. **Use `.plgx` plugins.** Plugins that come only as a `.dll` were
compiled against the author's signed KeePass and will normally not load in this unsigned build.

## Updating

Unpack a new version over the old folder but **keep your own `KeePass.config.xml`**. Keep your database outside this
folder, with a backup.

## Tests in every build

Databases with random entries and a throwaway password (KDBX 4: Argon2d + AES, Argon2id + ChaCha20, AES-KDF + AES) are
saved, reopened and compared, on x64 and x86, with and without the native library, and exchanged both ways with the
author's own 2.62 build. A wrong password and a damaged file must be refused. Then the program is started once.
