<!--
SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>

SPDX-License-Identifier: MIT
-->

<!-- markdownlint-disable MD013 MD033 MD041 MD059 -->

# Can 16K pages get around the cross-architecture entitlement?

In short, you can't, maybe you can. I wrote this on 7 Dec 2026, with Wine 11.23. Please feel free to open a PR and expand this article.

> Wine lays out its address space in 4K pages. ntdll starts new processes
> in 4K page mode (preloader_exec()), and so does Wine's launcher, bin/wine,
> which starts the loader through ntdll. A loader started directly, through
> a link to it as Hadron does, ran with the host's 16K pages. Switch to 4K
> pages then. The mode needs the cross-architecture entitlement; without
> it, go on with 16K pages.
>
> — Hadron, [`patches/wine/0050`](https://github.com/Broyojo/hadron/blob/09d4f4e57aa14ebaba6284a9614024ffe4c54b4d/patches/wine/0050-loader-Switch-to-4K-page-mode-when-started-directly-.patch)

I suppose Hadron claims that running Wine with 16K pages instead of 4K can bypass `com.apple.developer.cross-architecture-support`. According to my tests, without the entitlement, the kernel kills Wine during the switch to 4K pages, before it can fall back to 16K.

First, a sanity check outside Wine. [`pkgs/16k-pages`](../pkgs/16k-pages) has 3 small C programs; two of them re-execute themselves, just like Wine's ntdll loader: request-4k opts into 4K pages, while request-16k keeps the default 16K. They simply verify whether macOS permits that switch without an entitlement:

```bash
for t in request-4k request-16k map-fixed; do /usr/bin/cc -O1 -Wall -mmacosx-version-min=27.0 -o "/tmp/$t" "pkgs/16k-pages/$t.c"; done
/tmp/request-16k; echo "exit $?"
/tmp/request-4k; echo "exit $?"
```

Output (macOS 27.0.1):

```text
before the switch: 16384-byte pages
after the switch: 16384-byte pages
exit 0
before the switch: 16384-byte pages
exit 137
```

Next, we apply [`ntdll-16k.patch`](../pkgs/16k-pages/ntdll-16k.patch) to drop the 4K request from ntdll's preloader_exec(), forcing the loader to restart via plain execv() with the host's 16K pages, and rebuild Wine 11.23 with it whose loader has no entitlement (`none`) from [`.#wine-loader-variants`](../pkgs/wine-loader-variants/default.nix):

```bash
V=$(nix build --impure --no-link --print-out-paths --expr 'let p = (builtins.getFlake (toString ./.)).packages.aarch64-darwin; in (p.wine-loader-variants.override { wine = p.wine_11_23.overrideAttrs (o: { patches = o.patches or [ ] ++ [ ./pkgs/16k-pages/ntdll-16k.patch ]; }); }).builds')
WINEDEBUG=trace+virtual "$V/none/bin/wine" cmd /c ver 2>&1 | grep -E 'host page size|^err:virtual|^Microsoft Windows' | awk '!seen[$0]++'
```

Output (macOS 27.0.1, AMFI on):

```text
trace:virtual:virtual_init host page size: 16k
err:virtual:map_fixed_area out of memory for 0x7ffe0000-0x7ffe1000
err:virtual:virtual_alloc_first_thread_data wine: failed to map the shared user data: c0000017
```

With 16K pages, Wine starts, but it needs to access the shared user data at `0x7ffe0000`, which is in the low 4 GB, the 32-bit address range. Without the entitlement, macOS doesn't let a process map anything there. `map-fixed`, from the same package, asks for memory at fixed addresses without the entitlement:

```bash
/tmp/map-fixed
```

Output (macOS 27.0.1):

```text
16384-byte pages, one page every 4GB:
               0-   0x100000000  (os/kern) invalid address
     0x200000000-  0x6f00000000  (os/kern) no space available
    0x7000000000-  0x7700000000  mapped
    0x7800000000-  0x7d00000000  (os/kern) no space available
    0x7e00000000- 0x1ff00000000  mapped
```

Using 16K pages doesn't change the address layout. Anything below 4 GB is still invalid, and fixed mappings only work from `0x7000000000` up (apart from a gap at `0x7800000000`-`0x7d00000000`). So Wine either needs the entitlement, or everything has to move up to `0x7000000000` and above.

Hadron's [patch 0001](https://github.com/Broyojo/hadron/blob/09d4f4e57aa14ebaba6284a9614024ffe4c54b4d/patches/wine/0001-ntdll-Allow-building-with-KUSER_SHARED_DATA-above-4G.patch) adds a build option to do that. It moves the shared user data from `0x7ffe0000` to `0x1007ffe0000` and starts Windows memory at `0x7000000000`, though programs that read `0x7ffe0000` directly still look there.

To get it working, I compiled Wine 11.23 with patch 0001 and `ntdll-16k.patch`, dropped i386 triple (32-bit apps can't reach above 4 GB anyways), signed the loader with no entitlements ([`pkgs/16k-pages/default.nix`](../pkgs/16k-pages/default.nix)), and ran `cmd /c ver` with AMFI on:

```bash
W=$(nix build --impure --no-link --print-out-paths --expr 'let f = builtins.getFlake (toString ./.); in f.inputs.nixpkgs.legacyPackages.aarch64-darwin.callPackage ./pkgs/16k-pages { wine = f.packages.aarch64-darwin.wine_11_23; }')
WINEDEBUG=trace+virtual "$W/bin/wine" cmd /c ver
```

```text
trace:virtual:virtual_init host page size: 16k
002c:trace:virtual:map_view got mem in reserved area 0x1358e000000-0x1358e030000
002c:err:sync:RtlpWaitForCriticalSection section 00006FBE53DC0BE8 "dlls/ntdll/unwind.c: dynamic_unwind_section" wait timed out in thread 002c, blocked by 0000, retrying (60 sec)
0024:err:environ:run_wineboot boot event wait timed out
```

So it isn't killed, and it maps memory above `0x7000000000`, but it then hangs on a lock in ntdll's `unwind.c` and never prints the Windows version.

I give up. Further investigation TBD when i have time.
