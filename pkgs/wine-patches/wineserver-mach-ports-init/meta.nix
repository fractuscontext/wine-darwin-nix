# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: MIT

{
  description = "Keep wineserver from crashing with EXC_GUARD as the first thread is created, so a prefix can be set up at all";
  source = "https://github.com/fractuscontext/wine-darwin-nix";
  # 12.0-rc1 only: 12.0-rc2 makes the same change upstream (server/thread.c)
  versions = [ "12.0-rc1" ];
}
