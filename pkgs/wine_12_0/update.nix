# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: MIT

# The Wine 12 series for nix/wine-update.nix (`nix run .#wine-update`): the wine-12.* tags
# on WineHQ's GitLab go into sources.json here
{
  major = "12";
  releases = "pkgs/wine_12_0/sources.json";
}
