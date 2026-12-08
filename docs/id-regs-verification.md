<!--
SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>

SPDX-License-Identifier: GPL-3.0-or-later
-->

<!-- markdownlint-disable MD013 MD033 MD041 MD059 -->

# Wine: Does Wine see the host's ARM64 CPU features properly

`macos-id-regs.patch` (Wine 11.23 / 12.0+) fills the `CP xxxx` values under `HKLM\Hardware\Description\System\CentralProcessor\0` from the `hw.optional.arm.FEAT_*` sysctls. Wine rebuilds them every time `wineserver` starts, so turning a feature off should change them.

This article is written:

- on 8 Dec 2026
- using macOS 27.0.1, SIP on, AMFI on
- with Wine 12.0-rc1
- Fex 2612

Set `WINE` to the Wine you want to test first. That's `result/bin/wine` after `nix build`, or `bin/wine` in a download:

```bash
export WINE=./wine-<version>/bin/wine
export WINEPREFIX=/tmp/id-regs-prefix
mkdir "$WINEPREFIX"

cpregs() {
  "$WINE"server -k
  "$WINE" reg export 'HKLM\Hardware\Description\System\CentralProcessor\0' 'C:\cpu.reg' /y > /dev/null
  cat "$WINEPREFIX/drive_c/cpu.reg"
}
```

## 1. List all

```bash
cpregs
```

There should be nine values, `CP 4000` to `CP 5801`. Without the patch there are none.

## 2. Turn one off

The sysctls are read-only, so build a shim that reports one feature as missing:

```bash
clang -dynamiclib -o featoff.dylib -x c - <<'EOF'
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>

/* Report the hw.optional.arm feature named in FEAT_OFF as missing */
static int featoff_sysctlbyname( const char *name, void *val, size_t *len, void *newval, size_t newlen )
{
    const char *off = getenv( "FEAT_OFF" );

    if (off && val && !strncmp( name, "hw.optional.arm.", 16 ) && !strcmp( name + 16, off ))
    {
        *(int *)val = 0;
        return 0;
    }
    return sysctlbyname( name, val, len, newval, newlen );
}

__attribute__((used, section("__DATA,__interpose")))
static const void *interpose[] = { featoff_sysctlbyname, sysctlbyname };
EOF

FEAT_OFF=FEAT_LSE DYLD_INSERT_LIBRARIES="$PWD/featoff.dylib" cpregs
```

Only `CP 4030` should change. On an M2:

```text
"CP 4030"=hex(b):20,21,21,10,01,10,21,00   before
"CP 4030"=hex(b):20,21,01,10,01,10,21,00   FEAT_LSE off
```

## 3. Turn it back on

```bash
cpregs
```

`CP 4030` should be back to what step 1 printed. Then clean up:

```bash
"$WINE"server -k
rm -rf "$WINEPREFIX" featoff.dylib
```
