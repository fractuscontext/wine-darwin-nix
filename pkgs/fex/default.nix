# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: GPL-3.0-only

# FEX from its main branch, as `fex`: sources.json pins one commit (its version, rev and the
# hash of its source with the submodules dll.nix fetches), and `nix run .#fex.update` moves it
# to main's newest commit (update.nix). FEX rarely breaks between commits, so unlike Wine it
# tracks main rather than every release.
#
# The top-level default.nix merges this set into its packages, so take callPackage from
# nixpkgs, not the repo's own: from pkgs-fex, a nixpkgs with the ARM64EC MinGW platform.
{ lib, callPackage }:

{
  fex = (callPackage ./package.nix (lib.importJSON ./sources.json)).overrideAttrs (old: {
    passthru = old.passthru // {
      update = callPackage ./update.nix { };
    };
  });
}
