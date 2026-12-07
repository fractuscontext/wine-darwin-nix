<!--
SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>

SPDX-License-Identifier: MIT
-->

<!-- markdownlint-disable MD013 MD033 MD041 MD059 -->

# Wine / winemac.drv: How do we render at native Retina resolution?

Set `WINE` to the Wine you want to test first. That's `result/bin/wine` after `nix build`, or `bin/wine` in a download:

```bash
export WINE=./wine-<version>/bin/wine
```

Wine draws at the scaled resolution, which looks blurry on a Retina display. Retina mode is off in every build here, as it is in CrossOver. In my testing, it makes some games the wrong size or puts the mouse in the wrong place, makes everything twice as big on a monitor that isn't Retina, and has games render at the full native resolution, which costs GPU time.

To draw at full resolution anyway, turn on Retina mode and double the DPI from 96 to 192, so that windows keep their usual size:

```bash
"$WINE" reg add 'HKCU\Software\Wine\Mac Driver' /v RetinaMode /t REG_SZ /d Y /f
"$WINE" reg add 'HKCU\Control Panel\Desktop' /v LogPixels /t REG_DWORD /d 192 /f
"$(dirname "$WINE")/wineserver" -k    # closes every Windows program that's open
```

This applies the next time you start Wine. To turn it off again, set `RetinaMode` back to `N` and `LogPixels` back to `96` the same way. Do that too in prefixes made or updated (`wineboot -u`) by a `-patched` build up to and including Wine 12.0-rc1, which turned Retina mode on by default.
