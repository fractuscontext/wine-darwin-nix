# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: GPL-3.0-only

# Every FEX release in sources.json, built by package.nix without patches, as fex_<version>
# (fex_2611_1), and `fex`, the newest. A release's entry is the hash of its source (with the
# submodules package.nix fetches) and the commit its tag points to; `nix run .#fex.update`
# rewrites the file from FEX's tags (update.nix).
#
# The top-level default.nix merges this set into its packages. Its names come from
# sources.json alone, so take callPackage from nixpkgs, not the repo's own, whose arguments
# would depend on these names: from pkgs-fex, a nixpkgs with the ARM64EC MinGW platform.
{ lib, callPackage }:

let
  sources = lib.importJSON ./sources.json;
  build = version: callPackage ./package.nix ({ inherit version; } // sources.${version});
  newest = lib.last (lib.sort lib.versionOlder (lib.attrNames sources));
in
lib.mapAttrs' (
  version: _: lib.nameValuePair "fex_${lib.replaceStrings [ "." ] [ "_" ] version}" (build version)
) sources
// {
  fex = (build newest).overrideAttrs (old: {
    passthru = old.passthru // {
      update = callPackage ./update.nix { };
    };
  });
}
