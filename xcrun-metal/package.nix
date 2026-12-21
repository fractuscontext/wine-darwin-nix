# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
# SPDX-FileContributor: AI-assisted
#
# SPDX-License-Identifier: CC0-1.0

{ lib, stdenv }:

stdenv.mkDerivation {
  name = "xcrun-metal";
  src = ./xcrun-metal.m;
  dontUnpack = true;

  buildPhase = ''
    runHook preBuild
    $CC -O2 -fobjc-arc -framework Foundation -framework Metal $src -o xcrun-metal
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 xcrun-metal $out/bin/xcrun-metal
    runHook postInstall
  '';

  meta = {
    description = "Compile Metal shaders to AIR without Xcode";
    license = lib.licenses.cc0;
    mainProgram = "xcrun-metal";
    platforms = [ "aarch64-darwin" ];
  };
}
