# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: MIT

# `wine-loader-variants`: copies of an ARM64 Wine 11.23+ build whose loader
# (lib/wine/aarch64-unix/wine.app/Contents/MacOS/wine, the file Wine's makedep signs) is
# signed ad-hoc with different entitlements, and a runner that starts each one in a fresh
# prefix. It shows what Wine itself does with and without the cross-architecture entitlement:
#   none       no entitlements
#   x18        only com.apple.security.custom-x18-abi-toggle
#   xarch      only com.apple.developer.cross-architecture-support, Wine's own key
#   unmanaged  only com.apple.developer.cross-architecture-support-unmanaged, the key the
#              kernel accepts in its place
# The original build carries both keys (see pkgs/wine_11_23), so xarch and unmanaged each
# test one of them alone. Their copies under `builds` are also what to give amfi-allow.
# The copies are cloned where the filesystem supports it (APFS), so they cost little space.
{
  lib,
  runCommand,
  writeShellApplication,
  coreutils,
  gnugrep,
  darwin,
  # An ARM64 Wine 11.23+ build, e.g. wine-unstable
  wine,
}:

let
  variants = {
    none = [ ];
    x18 = [ "com.apple.security.custom-x18-abi-toggle" ];
    xarch = [ "com.apple.developer.cross-architecture-support" ];
    unmanaged = [ "com.apple.developer.cross-architecture-support-unmanaged" ];
  };

  plist = keys: ''
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0"><dict>
    ${lib.concatMapStrings (k: "<key>${k}</key><true/>\n") keys}</dict></plist>
  '';

  loader = "lib/wine/aarch64-unix/wine.app/Contents/MacOS/wine";

  builds =
    runCommand "wine-loader-variants-${wine.version}"
      {
        # codesign, and the codesign_allocate it runs (runCommand's stdenv has no cctools)
        nativeBuildInputs = [
          darwin.sigtool
          darwin.cctools
        ];
      }
      (
        lib.concatStrings (
          lib.mapAttrsToList (name: keys: ''
            mkdir -p $out
            cp -R --reflink=auto ${wine} $out/${name}
            chmod -R u+w $out/${name}
            cat > ${name}.plist <<'EOF'
            ${plist keys}
            EOF
            codesign -f -s - ${
              lib.optionalString (keys != [ ]) "--entitlements ${name}.plist"
            } $out/${name}/${loader}
          '') variants
        )
      );
in
writeShellApplication {
  name = "wine-loader-variants";

  runtimeInputs = [
    coreutils
    gnugrep
  ];

  # Each variant gets its own prefix under $1 (default: a new temporary folder), and its
  # output in <prefix>.log. A variant killed at launch exits 137.
  text = ''
    base=''${1:-$(mktemp -d -t wine-loader-variants)}
    mkdir -p "$base"
    echo "macOS $(/usr/bin/sw_vers -productVersion) ($(/usr/bin/sw_vers -buildVersion))"
    /usr/bin/csrutil status
    echo "boot-args: $(/usr/sbin/nvram boot-args 2>/dev/null | cut -f2-)"
    echo "prefixes and logs in $base"
    for variant in ${lib.concatStringsSep " " (lib.attrNames variants)}; do
      wine=${builds}/$variant/bin/wine
      export WINEPREFIX="$base/$variant"
      log="$base/$variant.log"
      echo
      echo "######## $variant: $(/usr/bin/codesign -d --entitlements - --xml ${builds}/$variant/${loader} 2>/dev/null | grep -o 'com\.apple[a-z0-9.-]*' | tr '\n' ' ')"
      status=0
      WINEDEBUG=trace+virtual timeout 300 "$wine" wineboot -i > "$log" 2>&1 || status=$?
      echo "wineboot -i: exit $status"
      grep -m1 'host page size' "$log" || echo "(no host page size trace)"
      status=0
      timeout 120 "$wine" cmd /c ver >> "$log" 2>&1 || status=$?
      echo "cmd /c ver: exit $status: $(grep -m1 'Microsoft Windows' "$log" || echo 'no version line')"
      echo "last lines of $log:"
      { grep -v '^trace:virtual' "$log" || true; } | tail -5 | sed 's/^/  /'
      timeout 60 ${builds}/$variant/bin/wineserver -k > /dev/null 2>&1 || true
    done
  '';

  passthru = { inherit builds; };

  meta = {
    description = "Run an ARM64 Wine with its loader signed with different entitlements";
    platforms = [ "aarch64-darwin" ];
  };
}
