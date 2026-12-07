# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: MIT

# `nix run .#wine-update -- [major...]`, from the repo: for each Wine series listed below
# (pkgs/wine_<major>_0/update.nix; all of them by default), rewrites its sources.json with
# every wine-<major>.* tag on WineHQ's GitLab, oldest first. A release candidate is listed only while it's the newest
# one of a release that isn't out yet: 12.0-rc2 replaces 12.0-rc1, and 12.0 both. Releases
# already listed keep their entry; a new one gets GitLab's archive of its tag (type =
# "tarball", hashed unpacked, see nix/wine.nix), fetched once for its hash. Prints the newest
# release of each series. Needs nix (nix-prefetch-url) on PATH.
{
  lib,
  writeShellApplication,
  coreutils,
  gnused,
  gnugrep,
  curl,
  jq,
}:

let
  # Wine 11 is frozen: pkgs/wine_11_0/sources.json ends at 11.23, and its stable releases
  # (11.0.x) aren't followed
  series = map import [
    ../pkgs/wine_12_0/update.nix
  ];
in
writeShellApplication {
  name = "wine-update";
  # GNU sort -V, sed and grep, also on macOS
  runtimeInputs = [
    coreutils
    gnused
    gnugrep
    curl
    jq
  ];
  text = ''
    repo=$(git rev-parse --show-toplevel)
    api=https://gitlab.winehq.org/api/v4/projects/wine%2Fwine/repository/tags
    headers=$(mktemp)
    tags=$(mktemp)
    trap 'rm -f "$headers" "$tags"' EXIT

    # update <major> <sources.json, from the repo>
    update() {
      local major=$1 releases=$repo/$2 page=1 version base entry url hash
      : > "$tags"
      # Every wine-<major>.* tag, 100 per page; GitLab names the next page in x-next-page
      while [ -n "$page" ]; do
        curl -fsS --retry 5 -D "$headers" "$api?per_page=100&page=$page&search=%5Ewine-$major." |
          jq -r '.[].name' >> "$tags"
        page=$(sed -n 's/^x-next-page: *\([0-9]*\).*/\1/ip' "$headers")
      done

      # Oldest first; sort -V puts -rc after the release, ~rc before it
      local versions
      mapfile -t versions < <(
        sed -nE "s/^wine-($major\.[0-9]+(\.[0-9]+)?(-rc[0-9]+)?)$/\1/p" "$tags" |
          sed 's/-rc/~rc/' | sort -uV | sed 's/~rc/-rc/'
      )

      for version in "''${versions[@]}"; do
        base=''${version%-rc*}
        if [ "$base" != "$version" ]; then
          # Skip a release candidate once its release or a later candidate is out
          printf '%s\n' "''${versions[@]}" | grep -xF "$base" > /dev/null && continue
          [ "$(printf '%s\n' "''${versions[@]}" | grep -F "$base-rc" | sort -V | tail -n 1)" = "$version" ] || continue
        fi
        entry=$(jq -c --arg v "$version" 'map(select(.version == $v)) | first // empty' "$releases")
        if [ -z "$entry" ]; then
          url="https://gitlab.winehq.org/wine/wine/-/archive/wine-$version/wine-wine-$version.tar.gz"
          echo "fetching Wine $version" >&2
          hash=$(nix hash convert --hash-algo sha256 --to sri "$(nix-prefetch-url --unpack --type sha256 "$url" 2>/dev/null)")
          entry=$(jq -cn --arg v "$version" --arg u "$url" --arg h "$hash" \
            '{ version: $v, url: $u, hash: $h, type: "tarball" }')
        fi
        echo "$entry"
      done | jq -s '.' > "$releases.new"

      mv "$releases.new" "$releases"
      echo "Wine $major: $(jq -r '.[-1].version // "no releases yet"' "$releases")"
    }

    ${lib.concatMapStrings (s: ''
      if [ $# = 0 ] || printf '%s\n' "$@" | grep -xF ${s.major} > /dev/null; then
        update ${s.major} ${s.releases}
      fi
    '') series}
  '';
}
