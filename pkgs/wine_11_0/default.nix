# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: MIT

# Wine 11.0 to 11.22, x86_64 under Rosetta: every release in sources.json (frozen) as
# wine_11_<minor> and wine_11_<minor>-patched, built by package.nix. See nix/wine.nix
{
  wine,
  pkgs,
  pkgs-x86_64,
  stdenv,
  # DXMT's prebuilt release, for x86_64 Wine
  dxmt,
}:

wine.series {
  sources = ./sources.json;
  build =
    { version, src }:
    pkgs.callPackage ./package.nix {
      pkgs-aarch64 = pkgs;
      inherit
        pkgs-x86_64
        stdenv
        dxmt
        version
        src
        ;
    };
}
