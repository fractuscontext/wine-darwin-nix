# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: GPL-3.0-only

{ lib, python3Packages }:

python3Packages.buildPythonPackage {
  pname = "nix-dylibbundler";
  version = "0.1.0";
  pyproject = true;
  src = ./.;
  build-system = [ python3Packages.setuptools ];
  dependencies = [
    python3Packages.typer
    python3Packages.pytest
  ];

  meta = {
    description = "";
    homepage = "https://github.com/fractuscontext/nix-dylibbundler";
    license = lib.licenses.gpl3Only;
    mainProgram = "nix-dylibbundler";
    maintainers = [
      {
        name = "Claire Tam";
        email = "claire2026t@posteo.net";
      }
    ];
  };
}
