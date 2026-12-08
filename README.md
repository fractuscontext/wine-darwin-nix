<!--
SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>

SPDX-License-Identifier: GPL-3.0-only
-->

<!-- markdownlint-disable MD013 MD033 MD041 MD059 -->

# Wine builds for macOS, made with Nix ❄️

[![Release build status](https://github.com/fractuscontext/wine-darwin-nix/actions/workflows/release-build.yml/badge.svg)](https://github.com/fractuscontext/wine-darwin-nix/actions/workflows/release-build.yml) [![Latest release](https://img.shields.io/github/v/release/fractuscontext/wine-darwin-nix?label=download)](https://github.com/fractuscontext/wine-darwin-nix/releases/latest)

This repo provides:

- 11.23 / 12.0+: native ARM64 with FEX, no Rosetta needed
- 11.0-11.22: Rosetta 2
- Patched builds: Steam/CEF fixes, [DXMT](https://github.com/3Shain/dxmt) for D3D10/11, [WineMetalGL](https://github.com/metalsharp/WineMetalGL) for OpenGL up to 4.6

This README has a few parts:

- Normal users: [Download and run Wine](#getting-started-for-normal-users), if you just want a `.zip` to run Windows apps
- Nix users: [add Wine to your packages](#getting-started-for-nix-users), and pick your own patches
- [Build from source](#build-from-source-with-nix) with Nix: [Wine](#build-wine), [portable Wine](#make-it-portable) (no Nix needed at runtime), [FEX](#build-fex-dlls), [DXMT with LLVM](#build-dxmt-and-llvm), and [WineMetalGL](#build-winemetalgl)
- [Troubleshooting](#troubleshooting), if something doesn't work

Proudly built with [![Nix](https://img.shields.io/badge/Nix-5277C3?logo=nixos&logoColor=white)](https://nixos.org/) on GitHub Actions, stripped of Xcode, and with reproducible build steps.

## Getting Started (for normal users)

### 1. Download what you need

| | Wine 11.23 / 12.0+ | Wine 11.0 - 11.22 |
| :--- | :--- | :--- |
| **Requirements** | macOS 27+ (Apple Silicon) | macOS 15 up to 27 |
| **Architectiure** | Native ARM64, x86 via built-in [FEX-Emu](https://fex-emu.com/) | `darwin-x86_64` or Rosetta 2 |
| **DirectX 10 & 11** | `-patched.zip`: DXMT 0.81-rc.0 (Metal) <br> Unpatched: Apple's outdated OpenGL | `-patched.zip` (11.19+): DXMT 0.80 (Metal) <br> Unpatched: Apple's outdated OpenGL |
| **OpenGL** (and DirectX 1 - 9) | `-patched.zip`: up to 4.6 with WineMetalGL (Metal) <br> Unpatched: Apple's outdated OpenGL | Apple's outdated OpenGL (2.1 compatibility) |
| **Vulkan** | KosmicKrisp | MoltenVK |
| **Steam & CEF** | Working in `-patched.zip` (Metal GPU) | Working in `-patched.zip` (Metal GPU, 11.19+) |
| **Download Link** | [![Latest release](https://img.shields.io/github/v/release/fractuscontext/wine-darwin-nix?label=download)](https://github.com/fractuscontext/wine-darwin-nix/releases/latest) | [![Download wine-11.22](https://img.shields.io/badge/download-wine--11.22-blue?logo=github)](https://github.com/fractuscontext/wine-darwin-nix/releases/tag/wine-11.22) |

### 2. Run the Stuff

> [!IMPORTANT]
> **Wine 11.23 / 12.0+ prerequisite:** You need to boot into macOS Recovery and run `csrutil enable --without debug`. Alternatively, you can also [disable SIP & AMFI](docs/amfi-debugging.md#b-just-turn-off-amfi) entirely. Otherwise, macOS will kill Wine 11.23+ at launch due to entitlement requirements.

Unzip your download, then run in Terminal:

```bash
# 1. Authorize (choose your version)
xattr -dr com.apple.quarantine {wine-path-here}/   # Wine 11.0 – 11.22 (one time)
sudo ./{wine-path-here}/bin/run-this-before-wine   # Wine 11.23 / 12.0+ (after every reboot)

# 2. Launch
./{wine-path-here}/bin/wine wineboot -u            # Optional: update prefix from older Wine
./{wine-path-here}/bin/wine clock                  # Run your program
```

## Getting Started (for Nix users)

List the packages:

```bash
nix eval --json github:fractuscontext/wine-darwin-nix#packages.aarch64-darwin --apply builtins.attrNames
```

- `wine_<major>_<minor>`: one Wine release, e.g. `wine_11_22`
- `wine-unstable`: the newest release, currently 12.0-rc1. It moves with every release, so [use `ccache`](#build-wine) to rebuild faster
- Add `-patched` to either for the [patched build](#1-download-what-you-need), e.g. `wine_11_22-patched`

You can try Wine before adding it into your environment. Wine is compiled on your Mac, so the first time takes a while:

```bash
nix run github:fractuscontext/wine-darwin-nix#wine_11_22-patched -- winecfg
```

### Add to Your System

```nix
# flake.nix
inputs.wine-darwin-nix.url = "github:fractuscontext/wine-darwin-nix";

# nix-darwin (for Home Manager, use home.packages)
environment.systemPackages = [ inputs.wine-darwin-nix.packages.aarch64-darwin.wine_11_22-patched ];
```

Much like Wine from Nixpkgs, it puts its commands on your `PATH`, such as `wine`, `winecfg` and `wineserver`. To see all of them, list the package's `bin` folder:

```bash
ls $(nix build .\#wine_11_23-patched --no-link --print-out-paths)/bin
```

```text
function_grep.pl msidb msiexec notepad regedit regsvr32 widl wine wine_11_23-patched-wine wineboot winebuild winecfg wineconsole winecpp winedump winefile wineg++ winegcc winemaker winemine winepath wineserver wmc wrc
```

If you add several Wine versions to your config, they all fight over `wine`; run the one you want by its full name.

### Patches

To pick [patches](pkgs/wine-patches/) yourself, use `withPatches` on a package without `-patched`:

```nix
wine_11_22.withPatches (ps: [ ps.dxmt ps.cw20760-rosetta2-thunks ]) # only these
wine_11_22.withPatches (ps: lib.remove ps.opengl-batch ps.all) # everything except one
```

`ps.all` is every patch that supports your Wine version, like `-patched`.

## Build from source with Nix

This part is for people who want to build Wine themselves: DevOps folks, people worried about supply-chain attacks in community builds, or anyone who enjoys suffering. To keep the whole repo as readable and one-click as possible (for future me), everything here is built with Nix. If you need to translate it back into an unreadable 800-line monolithic Bash script, please ask LLMs for help (I recommened Gemini or Claude btw) or consider learning (translation: copy and pasting) Nix.

You need an Apple Silicon Mac with Nix. No Xcode is needed, and Rosetta 2 (for Wine 11.0 - 11.22) or turning off SIP and AMFI (for 11.23 / 12.0+, again, due to [4K pages and `com.apple.developer.cross-architecture-support`](./docs/amfi-debugging.md)) only matter when you run Wine, not when building it.

### Build Wine

```bash
nix build .#wine_11_22-patched
# for wine_11_23, you dont have to turn off SIP and AMFI until execution
./result/bin/wine clock
```

To make rebuilds faster with `ccache`, create its cache folder once, then put `ccache.` in front of the package name:

```bash
sudo mkdir -m0770 -p /nix/var/cache/ccache && sudo chown root:nixbld /nix/var/cache/ccache
nix build .#ccache.wine_11_22-patched
```

### Make it portable

To share your Nix builds with a Mac without Nix, turn it into a `.zip` like the ones on the Releases page:

```bash
nix run .#create-portable -- -i result -o my-wine.zip
```

The zip has only what Wine needs to run (no headers or build tools), with every library it uses copied in by [nix-dylibbundler](./nix-dylibbundler/README.md). Unzip it on the other Mac and follow [Run the stuff](#2-run-the-stuff).

### Build FEX DLLs

[FEX](https://fex-emu.com/) runs x86 programs on ARM64 Wine. Our 11.23 / 12.0+ builds include it already, so this is only for another ARM64 Wine built with `arm64ec` in `--enable-archs`:

```bash
nix run .#create-portable-fex -- -o fex.zip && unzip fex.zip
cp fex-*/*.dll "$WINEPREFIX/drive_c/windows/system32/"
wine regedit fex-*/fex.reg
```

### Build DXMT and LLVM

```bash
nix build .#dxmt_0_81        # also builds LLVM 15 and the other compilers
nix build .#llvm_15-arm64    # only LLVM 15
```

DXMT's shaders need the GPU to compile, so keep `sandbox` off in `nix.conf`, which should be the default on macOS.

### Build WineMetalGL

[WineMetalGL](https://github.com/metalsharp/WineMetalGL) runs OpenGL on Metal, and `-patched` Wine 11.23 / 12.0+ here already includes it in place of Wine's `opengl32`:

```bash
nix build .#winemetalgl
```

It builds from source with the same compilers as ARM64 Wine. Old games that ask for a resolution change still need a virtual desktop the size of that resolution, such as `wine explorer /desktop=Game,1024x768 game.exe`.

### Troubleshooting

| Component | Troubleshooting & Verification |
| --- | --- |
| **FEX / Rosetta** | [Is x86 code translated by FEX or Rosetta 2?](docs/fex-verification.md) |
| **Wine & ARM64 features** | [Does Wine see the host's ARM64 CPU features properly](docs/id-regs-verification.md) |
| **MoltenVK / KosmicKrisp / DXMT** | [Are the Vulkan and Direct3D 11 backends loaded?](docs/dxmt-verification.md) |
| **Steam / CEF** | [Why does out-of-process GPU rendering fail?](docs/steam-cef-debugging.md) |
| **AMFI & Wine 11.23 / 12.0+** | [Why is the ARM64 loader stopped with `Killed: 9`?](docs/amfi-debugging.md) |
| **AMFI & 16K pages** | [Can 16K pages get around the cross-architecture entitlement?](docs/bypassing-4k-ent-w-16k.md) |
| **Wine (winemac.drv)** | [How do we render at native Retina resolution?](docs/retina-debugging.md) |
| **Wine (GnuTLS)** | [Why do TLS connections fail?](docs/gnutls-debugging.md) |
| **Wine (GStreamer)** | [Why does prefix startup fail on `kernel32.dll` (`c0000135`)?](docs/gstreamer-debugging.md) |
| **Tests, in general** | TBD |

## Contributing

### PRs welcome

This repo is a downstream playground for upstream [Nixpkgs](https://github.com/NixOS/nixpkgs). All PRs are welcome!

For commit messages, basic [Conventional Commits](https://www.conventionalcommits.org/) or the [Nixpkgs style](https://github.com/NixOS/nixpkgs/blob/master/CONTRIBUTING.md#commit-conventions) is fine.

Package names should follow the [Nixpkgs rules](https://github.com/NixOS/nixpkgs/blob/master/pkgs/README.md#package-naming). `pname` is the upstream name in lowercase, without the version, e.g. `wine`. If there are several versions, add it to the package name, e.g. `wine_11_22`.
