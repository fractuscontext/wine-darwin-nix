# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: MIT

# Wine 12, native ARM64: every release in sources.json (followed by `nix run .#wine-update`,
# see update.nix) as wine_12_<minor> and wine_12_<minor>-patched, built by package.nix. See
# nix/wine.nix
{
  wine,
  pkgs,
  # Clang 23 or later, see the top-level default.nix
  stdenv,
  # DXMT built from source, for ARM64 Wine
  dxmt,
  winemetalgl,
  fex,
}:

wine.series {
  sources = ./sources.json;
  build =
    { version, src }:
    pkgs.callPackage ./package.nix {
      pkgs-aarch64 = pkgs;
      inherit
        stdenv
        dxmt
        winemetalgl
        fex
        version
        src
        ;
    };
}
