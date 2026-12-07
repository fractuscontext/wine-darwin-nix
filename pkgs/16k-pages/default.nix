# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: GPL-3.0-only

# Temporary experiment, not a supported build: Wine 11.23 that starts without the
# cross-architecture entitlement, so with AMFI on and no amfi-allow. It's pkgs/wine_11_23 with:
#   - no i386: only ARM64 and ARM64EC (x86_64 programs through FEX), no 32-bit programs
#   - ntdll-16k.patch: the loader keeps 16K pages instead of asking for 4K
#   - high-user-shared-data.patch, built with WINE_HIGH_USER_SHARED_DATA: the shared user data
#     moves from 0x7ffe0000 to 0x1007ffe0000 and Windows memory starts at 0x7000000000, since
#     map-fixed.c shows nothing below that can be mapped without the entitlement.
#     Hadron's patches/wine/0001, unchanged:
#     https://github.com/Broyojo/hadron/blob/09d4f4e57aa14ebaba6284a9614024ffe4c54b4d/patches/wine/0001-ntdll-Allow-building-with-KUSER_SHARED_DATA-above-4G.patch
#   - a loader signed with no entitlements
# Programs that read 0x7ffe0000 directly still expect it there and will crash.
# Not exported from the flake; build it with the command in docs/bypassing-4k-ent-w-16k.md.
{
  wine,
}:

let
  define = "-DWINE_HIGH_USER_SHARED_DATA";
in
wine.overrideAttrs (old: {
  pname = "wine-64only";

  patches = old.patches ++ [
    ./ntdll-16k.patch
    ./high-user-shared-data.patch
  ];

  # Unix side and every PE target, so ntdll's Unix and Windows halves agree on the address
  env = old.env // {
    CFLAGS = "${old.env.CFLAGS} ${define}";
    aarch64_CFLAGS = "${old.env.aarch64_CFLAGS} ${define}";
    arm64ec_CFLAGS = "${old.env.arm64ec_CFLAGS} ${define}";
    x86_64_CFLAGS = "${old.env.x86_64_CFLAGS} ${define}";
  };

  configureFlags = map (
    flag:
    if flag == "--enable-archs=arm64ec,aarch64,i386" then "--enable-archs=arm64ec,aarch64" else flag
  ) old.configureFlags;

  # Wine signs the loader with this file at build time; leave it empty
  postPatch = old.postPatch + ''
    cat > loader/wine_arm64_entitlements.plist <<'EOF'
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
    </dict>
    </plist>
    EOF
  '';

  meta = old.meta // {
    description = "Experiment: ARM64 Wine 11.23 without i386 or the cross-architecture entitlement";
  };
})
