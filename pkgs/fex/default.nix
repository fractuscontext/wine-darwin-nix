# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: GPL-3.0-only

# Every FEX release in sources.json, built by package.nix without patches. `fex` is the
# newest; `fex.versions."<version>"` is any one of them. A release's entry is the hash of its
# source (with the submodules package.nix fetches) and the commit its tag points to
# (`git ls-remote --tags https://github.com/FEX-Emu/FEX.git 'FEX-<version>^{}'`).
{ lib, callPackage }:

let
  sources = lib.importJSON ./sources.json;
  versions = lib.mapAttrs (
    version: source: callPackage ./package.nix ({ inherit version; } // source)
  ) sources;
  newest = lib.last (lib.sort lib.versionOlder (lib.attrNames sources));
in
versions.${newest}.overrideAttrs (old: {
  passthru = old.passthru // {
    inherit versions;
    # nix run .#fex.update
    update = callPackage ./update.nix { };
  };
})
