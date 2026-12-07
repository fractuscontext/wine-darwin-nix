# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: MIT

# Wine 11.23, the first native ARM64 release: its one release in sources.json (frozen) as
# wine_11_23 and wine_11_23-patched, built by package.nix. See nix/wine.nix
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
