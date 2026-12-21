# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
# SPDX-FileContributor: AI-assisted
#
# SPDX-License-Identifier: CC0-1.0

{
  inputs.nixpkgs.url = "git+https://github.com/NixOS/nixpkgs?shallow=1&ref=nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      system = "aarch64-darwin";
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      packages.${system}.default = pkgs.callPackage ./package.nix { };
    };
}
