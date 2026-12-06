# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: MIT

# Every Wine release, as two packages:
#   wine_<major>_<minor>          unpatched
#   wine_<major>_<minor>-patched  with DXMT and every patch in pkgs/wine-patches that applies
# wine-unstable and wine-unstable-patched are the newest release.
# Each also has every command in bin under its own name, bin/wine_<major>_<minor>[-patched]-<command>
# (wine_11_23-patched-winecfg), so several can share a PATH.
{
  pkgs,
  pkgs-x86_64,
  stdenv,
  stdenvArm64,
  fex,
  # DXMT for x86_64 Wine, and the one for ARM64 Wine
  dxmtPrebuilt,
  dxmtFromSource,
  # WineMetalGL for ARM64 Wine
  winemetalgl,
}:

let
  inherit (pkgs) lib;

  # 11.23 moved from x86_64 Wine under Rosetta to native ARM64 Wine
  isArm64 = version: lib.versionAtLeast version "11.23";

  # Oldest first: pkgs/wine-releases.json, then the newest one, which nvfetcher keeps up to date
  newestSource = (pkgs.callPackage ../_sources/generated.nix { }).wine;
  releases =
    map (r: {
      inherit (r) version;
      src = pkgs.fetchurl { inherit (r) url hash; };
    }) (lib.importJSON ../pkgs/wine-releases.json)
    ++ [ { inherit (newestSource) version src; } ];

  build =
    { version, src }:
    if isArm64 version then
      pkgs.callPackage ../pkgs/wine_11_23 {
        pkgs-aarch64 = pkgs;
        stdenv = stdenvArm64;
        dxmt = pkgs.symlinkJoin {
          name = "dxmt-arm64";
          paths = [
            dxmtFromSource.arm64
            dxmtFromSource.i386
          ];
        };
        inherit winemetalgl;
        inherit
          fex
          version
          src
          ;
      }
    else
      pkgs.callPackage ../pkgs/wine_11_0 {
        pkgs-aarch64 = pkgs;
        dxmt = dxmtPrebuilt;
        inherit
          pkgs-x86_64
          stdenv
          version
          src
          ;
      };
  # Every command in bin again under the package's name: bin/wine_11_23-winecfg for wine_11_23.
  # Programs that run through wine (winecfg -> wine) get a generated script, because wine
  # picks the program from the name it was started as; the rest are symlinks.
  alias =
    suffix: wine:
    let
      prefix = "wine_${lib.replaceStrings [ "." ] [ "_" ] wine.version}${suffix}";
    in
    wine.overrideAttrs (old: {
      postInstall = (old.postInstall or "") + ''
        for command in "$out"/bin/*; do
          name=$(basename "$command")
          if [ -L "$command" ] && [ "$(readlink "$command")" = wine ]; then
            printf '#!/bin/sh\nexec "%s" %s "$@"\n' "$out/bin/wine" "$name" > "$out/bin/${prefix}-$name"
            chmod +x "$out/bin/${prefix}-$name"
          else
            ln -s "$name" "$out/bin/${prefix}-$name"
          fi
        done
      '';
    });

  # Unaliased, so the patched build's postInstall doesn't add the unpatched alias as well
  rawWines = map build releases;
  wines = map (alias "") rawWines;

  # Patches that no longer apply to a new release are skipped
  patch =
    wine: alias "-patched" ((wine.tryPatches (ps: ps.all)).overrideAttrs { pname = "wine-patched"; });

  packagesFor = name: raw: wine: {
    ${name} = wine;
    "${name}-patched" = patch raw;
  };
in
{
  packages =
    lib.mergeAttrsList (
      lib.zipListsWith (
        release: raw:
        packagesFor "wine_${lib.replaceStrings [ "." ] [ "_" ] release.version}" raw (alias "" raw)
      ) releases rawWines
    )
    // packagesFor "wine-unstable" (lib.last rawWines) (lib.last wines);

  newestArm64 = lib.last wines;
  newestX86_64 = lib.last (lib.filter (w: !isArm64 w.version) wines);
}
