# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: GPL-3.0-only

# `nix run .#fex.update -- [oldest version]`, from the repo: rewrites pkgs/fex/sources.json with
# every FEX release tag (FEX-<yymm>[.<n>]) from that version up, 2611 by default, since older
# releases don't build with package.nix. Versions already listed keep their hash; a new one is
# fetched once for its hash, and left out with a warning if that fails.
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
    oldest=''${1:-2611}
    repo=$(git rev-parse --show-toplevel)
    sources=$repo/pkgs/fex/sources.json

    gh api repos/fex-emu/fex/tags --paginate --jq '.[] | "\(.name) \(.commit.sha)"' |
      sed -nE 's/^FEX-([0-9]{4}(\.[0-9]+)?) ([0-9a-f]{40})$/\1 \3/p' |
      sort -V |
      while read -r version rev; do
        [ "$(printf '%s\n%s\n' "$oldest" "$version" | sort -V | head -n 1)" = "$oldest" ] || continue
        hash=$(jq -r --arg v "$version" '.[$v].hash // empty' "$sources")
        if [ -z "$hash" ]; then
          echo "fetching FEX $version" >&2
          # An empty hash makes Nix fetch the source and print the hash it got
          hash=$(nix build --no-link --impure --expr "
            let p = (builtins.getFlake \"$repo\").packages.aarch64-darwin;
            in ((builtins.head (builtins.attrValues p.fex.versions)).override {
              version = \"$version\"; rev = \"$rev\"; hash = \"\";
            }).src" 2>&1 | sed -n 's/^ *got: *//p' || true)
          if [ -z "$hash" ]; then
            echo "FEX $version: fetching the source failed, left out" >&2
            continue
          fi
        fi
        jq -n --arg v "$version" --arg h "$hash" --arg r "$rev" '{ ($v): { hash: $h, rev: $r } }'
      done |
      jq -s 'add // {}' > "$sources.new"

    mv "$sources.new" "$sources"
    jq -r 'keys_unsorted[]' "$sources"
  '';
}
