# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: MIT

# A function, because it installs WineMetalGL: each Wine series' default.nix passes the one for this Wine.
# It replaces Wine's own opengl32.dll (see pkgs/winemetalgl), so a build with it has no
# Apple's-OpenGL fallback; for that, use the unpatched package, or withPatches without it.
{ winemetalgl, ... }:
{
  description = "WineMetalGL in place of Wine's opengl32, for OpenGL up to 4.6 on Metal (Apple's OpenGL stops at 4.1 core and 2.1 compatibility), and for Direct3D 1-9 through wined3d";
  source = "https://github.com/metalsharp/WineMetalGL";
  # ARM64 Wine only (11.23+), where it's tested; each Wine series' default.nix passes no WineMetalGL to the
  # x86_64 recipe
  ranges = [
    {
      min = "11.23";
      max = "13.0";
    }
  ];

  postInstall = ''
    for dir in ${winemetalgl}/*; do
      cp -f $dir/* $out/lib/wine/$(basename $dir)/
    done
  '';
}
