# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: MIT

# Every package in this repo. The flake calls this file and passes the arguments below.
{
  pkgs ? import <nixpkgs> { },
  # Packages for x86_64 macOS, which nixpkgs dropped after 26.05
  pkgs-x86_64 ? throw "default.nix: pass pkgs-x86_64, an x86_64-darwin package set from nixpkgs 26.05 or earlier (e.g. nixpkgs-26.05-darwin)",
  # The nixpkgs FEX is built from: it needs pkgsCross.mingw-ucrt-arm64ec
  # (NixOS/nixpkgs#597544), which nixos-unstable doesn't have yet
  pkgs-fex ? pkgs,
  # The packages of the flakes in ./nix-dylibbundler and ./xcrun-metal
  nix-dylibbundler ? null,
  xcrun-metal ? throw "default.nix: pass xcrun-metal, the package of the flake in ./xcrun-metal",
  # The compiler Wine is built with; pass a ccacheStdenv to build through ccache
  stdenv ? pkgs.stdenv,
  # The compiler for ARM64 Wine, which needs clang 23 or later. Older versions pass the wrong
  # arguments when ARM64EC code calls a variadic function through x86_64 code. Wine's first RPC
  # call to its service manager does that, so 64-bit x86 programs crashed when they loaded
  # secur32.dll ("Secur32.dll" failed to initialize).
  # Fixed in https://github.com/llvm/llvm-project/pull/208453
  # Same error on Linux: https://github.com/FEX-Emu/FEX/discussions/6013
  stdenvArm64 ? pkgs.llvmPackages_23.stdenv,
  # Shell code that sets up ccache (nix/ccache-config.nix), to build DXMT through it too
  ccacheConfig ? null,
}:

let
  inherit (pkgs) lib;

  # Fills in each package's arguments by name, from nixpkgs and from the packages below
  callPackage = lib.callPackageWith (pkgs // packages);

  # Wine, one series per recipe folder (see nix/wine.nix): 11.0-11.22 x86_64 under Rosetta,
  # then native ARM64 11.23 and 12
  wine = import ./nix/wine.nix { inherit pkgs; };
  arm64Wine = {
    inherit wine pkgs;
    stdenv = stdenvArm64;
    dxmt = pkgs.symlinkJoin {
      name = "dxmt-arm64";
      paths = [
        packages.dxmt_0_81.arm64
        packages.dxmt_0_81.i386
      ];
    };
    inherit (packages) winemetalgl fex;
  };
  wine_11_0 = import ./pkgs/wine_11_0 {
    inherit
      wine
      pkgs
      pkgs-x86_64
      stdenv
      ;
    dxmt = packages.dxmt_0_80;
  };
  # 11.23 is frozen, and so are its add-ons: FEX 2612, and WineMetalGL 4.6.0 built against
  # 11.23's own headers. Wine 12 takes the newest of each
  wine_11_23 = import ./pkgs/wine_11_23 (
    arm64Wine
    // {
      fex = packages.fex_2612;
      winemetalgl =
        (packages.winemetalgl.override {
          wineSrc = wine.fetchSource (lib.head (lib.importJSON ./pkgs/wine_11_23/sources.json));
        }).overrideAttrs
          (old: {
            version = "4.6.0";
            src = old.src.override {
              tag = "winemetalgl-4.6.0";
              hash = "sha256-m1ZWMVfUu93X1Ak7bdjrvtThcLgWSYPbgKlNP8XGCEQ=";
            };
          });
    }
  );
  wine_12_0 = import ./pkgs/wine_12_0 arm64Wine;

  # The newest release overall is wine-unstable; create-portable and the tools take the newest
  # of each kind
  newestArm64 = wine.alias "" (lib.last (wine_11_23.raws ++ wine_12_0.raws));
  newestX86_64 = wine.alias "" (lib.last wine_11_0.raws);

  packages =
    wine_11_0.packages
    // wine_11_23.packages
    // wine_12_0.packages
    // wine.unstable (lib.last (wine_11_0.raws ++ wine_11_23.raws ++ wine_12_0.raws))
    // {
      # DXMT runs Direct3D 10 and 11 on Metal: upstream's prebuilt release, and a newer
      # version built from source that also works on ARM64 Wine
      dxmt_0_80 = callPackage ./pkgs/dxmt_0_80 { };
      dxmt_0_81 = callPackage ./pkgs/dxmt_0_81 { inherit ccacheConfig; };

      # WineMetalGL runs OpenGL on Metal, for ARM64 Wine; any Wine 11.x source has the
      # headers it needs. Clang 23, like ARM64 Wine: SDK 27's math.h takes NAN and INFINITY
      # from the compiler's float.h (__need_infinity_nan) in C++20, which clang 21's lacks
      winemetalgl = callPackage ./pkgs/winemetalgl {
        inherit (pkgs.llvmPackages_23) stdenv;
        wineSrc = newestArm64.src;
      };

      # What DXMT is built with: a Metal shader compiler, a Windows compiler that supports
      # ARM64EC, and LLVM 15 for each kind of Mac
      inherit xcrun-metal;
      mingw-w64 = callPackage ./pkgs/mingw-w64 { };
      llvm-mingw = callPackage ./pkgs/llvm-mingw { };
      llvm_15-arm64 = callPackage ./pkgs/llvm_15 {
        arch = "arm64";
        inherit (pkgs.llvmPackages) compiler-rt;
      };
      llvm_15-x86_64 = callPackage ./pkgs/llvm_15 {
        arch = "x86_64";
        inherit (pkgs-x86_64.llvmPackages) compiler-rt;
      };

      # Tools
      create-portable-fex = callPackage ./pkgs/create-portable-fex { inherit (packages) fex; };
      wine-checks-wrapper = callPackage ./pkgs/wine-checks-wrapper { };
      amfi-allow = callPackage ./pkgs/amfi-allow { };
      # nix run .#wine-update: adds new Wine releases to pkgs/wine_12_0/sources.json
      wine-update = callPackage ./nix/wine-update.nix { };
      wine-loader-variants = callPackage ./pkgs/wine-loader-variants {
        wine = newestArm64;
      };
    }
    # FEX, which runs x86 programs on ARM64 Wine: fex and fex_<version>
    // import ./pkgs/fex {
      inherit lib;
      inherit (pkgs-fex) callPackage;
    }
    // lib.optionalAttrs (nix-dylibbundler != null) {
      create-portable = callPackage ./pkgs/create-portable {
        inherit pkgs-x86_64 nix-dylibbundler;
        pkgs-aarch64 = pkgs;
        x86_64WineDeps = newestX86_64.targetDeps;
        aarch64WineDeps = newestArm64.targetDeps;
        x86_64VulkanDriver = newestX86_64.vulkanDriver;
        aarch64VulkanDriver = newestArm64.vulkanDriver;
        inherit (packages) amfi-allow;
      };
    };
in
packages
