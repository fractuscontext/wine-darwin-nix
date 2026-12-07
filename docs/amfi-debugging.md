<!--
SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>

SPDX-License-Identifier: MIT
-->

<!-- markdownlint-disable MD013 MD033 MD041 MD059 -->

# Wine 11.23 / 12.0+ ARM64 Loader `SIGKILL` (`137`)

## Symptom

```bash
export WINE=./wine-<version>/bin/wine   # or result/bin/wine after nix build
"$WINE" cmd /c ver
# Works:   Microsoft Windows 10.0.19045
# Killed:  Killed: 9 (exit 137)
```

## Cause

Since [Wine 11.23](https://gitlab.winehq.org/wine/wine/-/releases/wine-11.23), the ARM64 loader (`lib/wine/aarch64-unix/wine.app/Contents/MacOS/wine`) switches to 4K memory pages. On stock macOS this gets killed either with:

* The kernel kills any process requesting 4K pages without a cross-architecture entitlement, even with SIP and AMFI disabled.
* AMFI kills any ad-hoc signed binary carrying that entitlement because it has no Apple provisioning profile.

Running it requires relaxing AMFI (see [Workarounds](#workarounds)). You can confirm AMFI is the one killing it by streaming logs while launching Wine (use `/usr/bin/log` in zsh to avoid the `log` builtin):

```bash
/usr/bin/log stream --style compact --predicate 'sender == "AppleMobileFileIntegrity" OR process == "amfid"'

```

```text
amfid: Adhoc signed app with restricted entitlements detected
AMFI: bailing out because of restricted entitlements.

```

### Entitlements

Our builds sign the loader with both entitlements the kernel recognizes ([`pkgs/wine_11_23`](../pkgs/wine_11_23/default.nix)):

| Entitlement | Source |
| --- | --- |
| `com.apple.developer.cross-architecture-support` | Wine's build |
| `com.apple.developer.cross-architecture-support-unmanaged` | Added by us as stub (also restricted by AMFI and idk how it works) |

Inspecting the loader:

```bash
LOADER="$(dirname "$(readlink -f "$WINE")")/../lib/wine/aarch64-unix/wine.app/Contents/MacOS/wine"
codesign -d --entitlements - --xml "$LOADER" 2>/dev/null | plutil -p -

```

```text
{
  "com.apple.developer.cross-architecture-support" => true
  "com.apple.developer.cross-architecture-support-unmanaged" => true
}

```

Both strings are present in the XNU binary (checked on macOS 27.0.1, `xnu-13432.1.9`, M2):

```bash
K=/System/Library/Kernels/kernel.release.$(uname -v | sed 's/.*RELEASE_ARM64_//' | tr '[:upper:]' '[:lower:]')
strings -a "$K" | grep cross-architecture-support

```

```text
com.apple.developer.cross-architecture-support
com.apple.developer.cross-architecture-support-unmanaged

```

### Provisioning profiles

Using a provisioning profile requires a paid Apple Developer account and breaks reproducible Nix builds, and no one knows how to `-unmanaged` (as of 7 Dec, the moment I'm writing thi):

> Technically, the Cross-architecture Compatibility Framework capability maps to the `com.apple.developer.cross-architecture-support` entitlement which is only available to paid teams.
> The story with `com.apple.developer.cross-architecture-support-unmanaged` is a little muddy. It looks like it's actually a thing — that is, the system treats it as equivalent to `com.apple.developer.cross-architecture-support` — but I can't see any way to provision it. Note that it's in the `com.apple.developer.` hierarchy, not `com.apple.security.`, which makes it a restricted entitlement. Such entitlements must be authorised by a profile. The only way to create profiles for a Personal Team is with Xcode, and Xcode 27 doesn't offer it as an option.
> — Quinn "The Eskimo!", Apple DTS, [Apple Developer Forums](https://developer.apple.com/forums/thread/845976?answerId=909410022#909410022)

Running the loader with 16K pages instead doesn't avoid the entitlement either, see [Can 16K pages get around the cross-architecture entitlement?](bypassing-4k-ent-w-16k.md).

## Test matrix

Tested on macOS 27.0.1 with Wine 11.23 and 12.0-rc1 ("Runs" includes 32-bit binaries via FEX):

| Setup | SIP / `boot-args` | Wine's entitlement | `-unmanaged` | No entitlement |
| --- | --- | --- | --- | --- |
| Stock | SIP off, AMFI on (should be the same as SIP on) | Killed (AMFI) | Killed (AMFI) | Killed (kernel) |
| `amfi-allow` | `csrutil enable --without debug`, none | Runs | Runs | Killed (kernel) |
| AMFI off | `csrutil disable`, `amfi_get_out_of_my_way=1` | Runs | Runs | Killed (kernel) |

To reproduce locally, [`.#wine-loader-variants`](../pkgs/wine-loader-variants/default.nix) copies `wine-unstable` with loaders signed individually (`xarch`, `unmanaged`, `none`) and launches each in a fresh prefix:

```bash
nix run .#wine-loader-variants

```

If using `amfi-allow`, allowlist `xarch` and `unmanaged` first:

```bash
V=$(nix build --no-link --print-out-paths .#wine-loader-variants.builds)
sudo "$(nix build --no-link --print-out-paths .#amfi-allow)/bin/amfi-allow" allow \
  "$V"/{xarch,unmanaged}/lib/wine/aarch64-unix/wine.app/Contents/MacOS/wine
nix run .#wine-loader-variants

```

## Workarounds

### A. `amfi-allow` (recommended)

[`amfi-allow`](https://github.com/Lakr233/amfi-allow) (packaged as [`.#amfi-allow`](../pkgs/amfi-allow/default.nix)) allowlists a single loader binary while leaving AMFI enabled for everything else.

Thanks to [Lakr233](https://github.com/Lakr233) for writing amfi-allow, and to u/Aware-Bath7518 on Reddit for pointing us to it.

1. In Recovery, run `csrutil enable --without debug` and reboot. Clear any old boot-args with `sudo nvram -d boot-args`.
2. Allowlist the loader. With a downloaded zip, it comes with amfi-allow and `run-this-before-wine`, a script that does this for its own loader (after removing the download's quarantine):

```bash
sudo ./wine-*/bin/run-this-before-wine

```

With Nix:

```bash
WINE=$(nix build --no-link --print-out-paths .#wine-unstable)
sudo "$(nix build --no-link --print-out-paths .#amfi-allow)/bin/amfi-allow" allow \
  "$WINE/lib/wine/aarch64-unix/wine.app/Contents/MacOS/wine"

```

`sudo amfi-allow status` prints the current list (it needs root to read `amfid`); `sudo amfi-allow off` clears it. `run-this-before-wine` takes the same `status`, `off` and `--hold N`.

Notes:

* The allowlist lives in `amfid` memory, so it resets on reboot. `allow --hold 60 <loader>` keeps the entry active for 60 seconds; already-running Wine processes stay alive after it expires.
* Entries are keyed by the loader's code hash, so you have to re-run it after rebuilding Wine. The portable zip's loader has the same hash as the Nix store one.

### B. Just turn off AMFI

1. In Recovery, run `csrutil disable` and reboot. If `nvram` ignores `boot-args`, set **Permissive Security** in Startup Security Utility.
2. Run `sudo nvram boot-args="amfi_get_out_of_my_way=1"` and reboot.

To revert: `sudo nvram -d boot-args`, then `csrutil enable` in Recovery.
