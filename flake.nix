# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: MIT

{
  inputs = {
    nixpkgs.url = "git+https://github.com/NixOS/nixpkgs?shallow=1&ref=nixos-unstable";
    nixpkgs-darwin.url = "git+https://github.com/NixOS/nixpkgs?shallow=1&ref=nixpkgs-26.05-darwin";
    # FEX's DLLs are built with pkgsCross.mingw-ucrt-arm64ec (NixOS/nixpkgs#597544), which
    # isn't in nixos-unstable yet; once it is, this can follow nixpkgs
    nixpkgs-fex.url = "git+https://github.com/NixOS/nixpkgs?shallow=1&ref=master";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    mac-bundler = {
      url = "path:./nix-dylibbundler";
      inputs.nixpkgs.follows = "nixpkgs-darwin";
    };

    xcrun-metal = {
      url = "path:./xcrun-metal";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [ inputs.git-hooks.flakeModule ];

      # Linux systems are here so GitHub's ubuntu-latest runners can evaluate the
      # flake and run wine-update in the daily update workflow.
      # Builds run on aarch64-darwin and target x86_64-darwin (pkgs-x86_64 below),
      # so x86_64-darwin is deliberately not a host system here.
      systems = [
        "aarch64-darwin"
        "x86_64-linux"
        "aarch64-linux"
      ];

      perSystem =
        {
          config,
          lib,
          pkgs,
          system,
          ...
        }:
        let
          wineDarwin =
            args:
            import ./default.nix (
              {
                inherit pkgs;
                pkgs-x86_64 = inputs.nixpkgs-darwin.legacyPackages.x86_64-darwin;
                pkgs-fex = inputs.nixpkgs-fex.legacyPackages.${system};
                nix-dylibbundler = inputs.mac-bundler.packages.${system}.default;
                xcrun-metal = inputs.xcrun-metal.packages.${system}.default;
              }
              // args
            );
        in
        {
          # Exposed as checks.<system>.pre-commit, so `nix flake check` runs the hooks
          pre-commit.settings.hooks = {
            nixfmt.enable = true;

            actionlint.enable = true;

            rumdl = {
              enable = true;
              name = "Markdown Lint Check (rumdl)";
              entry = "${pkgs.rumdl}/bin/rumdl check";
              types = [ "markdown" ];
              pass_filenames = false;
            };

            reuse = {
              enable = true;
              name = "SPDX License Check";
              entry = "${pkgs.reuse}/bin/reuse lint";
              pass_filenames = false;
            };
          };

          # `nix fmt` formats every .nix file with the same nixfmt as the hook
          formatter = pkgs.nixfmt-tree;

          devShells.default = pkgs.mkShell {
            name = "wow64-dev-env";

            packages = with pkgs; [
              bashInteractive
              git
              python3
            ];

            shellHook = config.pre-commit.shellHook;
          };

          # Wine builds only on aarch64-darwin; the other systems get the dev shell and
          # wine-update, for the daily update workflow
          packages =
            if system == "aarch64-darwin" then
              wineDarwin { }
            else
              { wine-update = pkgs.callPackage ./nix/wine-update.nix { }; };

          # The same packages, but Wine and DXMT compile through ccache, which needs a folder
          # outside the Nix store (see nix/ccache-config.nix): nix build .#ccache.wine_11_22
          legacyPackages = lib.optionalAttrs (system == "aarch64-darwin") {
            ccache = wineDarwin {
              stdenv = pkgs.callPackage ./nix/ccache-stdenv.nix { };
              stdenvArm64 = pkgs.callPackage ./nix/ccache-stdenv.nix {
                inherit (pkgs.llvmPackages_23) stdenv;
              };
              ccacheConfig = import ./nix/ccache-config.nix;
            };
          };
        };
    };
}
