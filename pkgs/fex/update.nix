# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: GPL-3.0-only

# `nix run .#fex.update`, from the repo: points pkgs/fex/sources.json at the newest commit on
# FEX's main branch. The version is <newest release>-unstable-<commit date>, and the source is
# fetched once for its hash.
{
  writeShellApplication,
  gh,
  jq,
}:

writeShellApplication {
  name = "fex-update";
  runtimeInputs = [
    gh
    jq
  ];
  text = ''
    repo=$(git rev-parse --show-toplevel)
    sources=$repo/pkgs/fex/sources.json

    read -r rev date < <(gh api repos/fex-emu/fex/commits/main --jq '"\(.sha) \(.commit.committer.date[:10])"')
    if [ "$rev" = "$(jq -r .rev "$sources")" ]; then
      echo "FEX is already at main ($rev)"
      exit 0
    fi
    release=$(gh api repos/fex-emu/fex/tags --paginate --jq '.[].name' |
      sed -nE 's/^FEX-([0-9]{4}(\.[0-9]+)?)$/\1/p' | sort -V | tail -n 1)
    version="$release-unstable-$date"

    echo "fetching FEX $version ($rev)" >&2
    # An empty hash makes Nix fetch the source and print the hash it got
    hash=$(nix build --no-link --impure --expr "
      let p = (builtins.getFlake \"$repo\").packages.aarch64-darwin;
      in (p.fex.override {
        version = \"$version\"; rev = \"$rev\"; hash = \"\";
      }).src" 2>&1 | sed -n 's/^ *got: *//p' || true)
    if [ -z "$hash" ]; then
      echo "FEX $version: fetching the source failed" >&2
      exit 1
    fi

    jq -n --arg v "$version" --arg r "$rev" --arg h "$hash" \
      '{ version: $v, rev: $r, hash: $h }' > "$sources"
    echo "FEX $version"
  '';
}
