# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: GPL-3.0-only

# FEX's x86 emulator DLLs for ARM64 Wine, installed to lib/wine/aarch64-windows next to
# Wine's own DLLs:
#   libarm64ecfex.dll  x86_64 programs (ARM64EC), in place of Windows' xtajit64.dll
#   libwow64fex.dll    32-bit x86 programs (WoW64), in place of Windows' xtajit.dll
# Each is built by dll.nix in its own MinGW package set of nixpkgs, which needs a nixpkgs
# with the mingw-ucrt-arm64ec platform (NixOS/nixpkgs#597544); this joins the two.
{
  lib,
  symlinkJoin,
  linkFarmFromDrvs,
  pkgsCross,
  # One entry of sources.json
  version,
  hash,
  rev,
}:

let
  sets = {
    aarch64 = pkgsCross.mingw-ucrt-aarch64;
    arm64ec = pkgsCross.mingw-ucrt-arm64ec;
  };

  dlls = lib.mapAttrs (
    _: pkgs:
    pkgs.callPackage ./dll.nix {
      inherit version hash rev;
    }
  ) sets;
in
symlinkJoin {
  pname = "fex";
  inherit version;

  paths = lib.attrValues dlls;

  passthru = {
    inherit dlls;
    # The source, for its hash (update.nix) and its licence (create-portable-fex)
    inherit (dlls.aarch64) src;
    # What the DLLs are built with, for each set: the cross compiler (with its libc++,
    # compiler-rt and MinGW-w64) and winpthreads. CI keeps this so its cache doesn't
    # lose them; the DLLs themselves don't refer to any of it
    toolchains = linkFarmFromDrvs "fex-toolchains" (
      lib.concatMap (pkgs: [
        pkgs.stdenv.cc
        pkgs.windows.pthreads
      ]) (lib.attrValues sets)
    );
  };

  meta = dlls.aarch64.meta // {
    description = "FEX x86 emulator DLLs for ARM64 Wine (libarm64ecfex.dll and libwow64fex.dll)";
    platforms = lib.platforms.darwin;
  };
}
