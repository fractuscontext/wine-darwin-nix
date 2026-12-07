# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: MIT

# What every Wine series (pkgs/wine_<major>_<minor>/default.nix) shares. A series turns each
# release in its sources.json into two packages:
#   wine_<major>_<minor>          unpatched
#   wine_<major>_<minor>-patched  with DXMT and every patch in pkgs/wine-patches that applies
# and the top-level default.nix adds wine-unstable and wine-unstable-patched, the newest release.
# Each also has every command in bin under its own name, bin/wine_<major>_<minor>[-patched]-<command>
# (wine_11_23-patched-winecfg), so several can share a PATH.
{ pkgs }:

let
  inherit (pkgs) lib;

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

  # Patches that no longer apply to a new release are skipped. From the unaliased build, so
  # the patched one's postInstall doesn't add the unpatched alias as well
  patch =
    raw: alias "-patched" ((raw.tryPatches (ps: ps.all)).overrideAttrs { pname = "wine-patched"; });

  # The source of a sources.json entry
  fetchSource =
    r:
    if r.type or "url" == "tarball" then
      pkgs.fetchzip { inherit (r) url hash; }
    else
      pkgs.fetchurl { inherit (r) url hash; };

  packagesFor = name: raw: {
    ${name} = alias "" raw;
    "${name}-patched" = patch raw;
  };
in
{
  # series { sources = ./sources.json; build = { version, src }: <the recipe>; }
  # Each entry of sources.json is a release tarball from dl.winehq.org, or with
  # type = "tarball" GitLab's archive of the release tag, which is hashed unpacked
  # (12.0-rc1 onwards). Returns the packages, and the unaliased builds oldest first (raws)
  series =
    { sources, build }:
    let
      releases = lib.importJSON sources;
      raws = map (
        r:
        build {
          inherit (r) version;
          src = fetchSource r;
        }
      ) releases;
    in
    {
      inherit raws;
      # The names come from sources.json alone, so listing them evaluates no build
      packages = lib.mergeAttrsList (
        lib.zipListsWith (
          r: raw: packagesFor "wine_${lib.replaceStrings [ "." ] [ "_" ] r.version}" raw
        ) releases raws
      );
    };

  # wine-unstable and wine-unstable-patched, from an unaliased build
  unstable = packagesFor "wine-unstable";

  inherit alias fetchSource;
}
