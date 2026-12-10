# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: GPL-3.0-only

# One of FEX's emulator DLLs, built in a MinGW package set of nixpkgs (package.nix calls
# this from pkgsCross.mingw-ucrt-aarch64 and pkgsCross.mingw-ucrt-arm64ec), installed to
# lib/wine/aarch64-windows:
#   aarch64  libwow64fex.dll    32-bit x86 programs (WoW64), in place of Windows' xtajit.dll
#   arm64ec  libarm64ecfex.dll  x86_64 programs (ARM64EC), in place of Windows' xtajit64.dll
# The same recipe as nixpkgs' fex-dlls. FEX's Unix side library is left out: it only wraps
# Linux prctl calls, and the DLLs work without it.
{
  lib,
  stdenv,
  fetchFromGitHub,
  windows,
  cmake,
  ninja,
  python3,
  # One entry of sources.json
  version,
  hash,
  rev,
}:

let
  # The FEX CMake target that builds the DLL for each Windows architecture
  dll =
    {
      aarch64 = "wow64fex";
      arm64ec = "arm64ecfex";
    }
    .${stdenv.hostPlatform.parsed.cpu.name};
in
stdenv.mkDerivation (finalAttrs: {
  pname = "fex";
  inherit version;

  src = fetchFromGitHub {
    owner = "FEX-Emu";
    repo = "FEX";
    tag = "FEX-${finalAttrs.version}";
    inherit hash;

    # Only the submodules this build uses, as in nixpkgs' fex package; the test
    # binary repositories alone are hundreds of MB
    leaveDotGit = true;
    postFetch = ''
      cd $out
      git reset
      git submodule update --init --depth 1 \
        External/Vulkan-Headers \
        External/drm-headers \
        External/fmt \
        External/range-v3 \
        External/rpmalloc \
        External/unordered_dense \
        External/vixl \
        External/xxhash \
        Source/Common/cpp-optparse
      find . -name .git -print0 | xargs -0 rm -rf
      rm -r External/vixl/src/aarch32 External/vixl/test
    '';
  };

  # FEX 2612 reads CTR_EL0 directly at startup (GetCPUIDFeatureRegisters), which macOS
  # traps; take it from Wine's registry like FEX's other Windows ID registers
  patches = [ ./ctr-el0-from-registry.patch ];

  # The DLLs link FEX's own CRT in place of the UCRT; nixpkgs' libc++ for MinGW also
  # imports these two from the UCRT (in its number formatting), so FEX's CRT gets them
  # too. The "C" locale is the only one
  postPatch = ''
    cat >> Source/Windows/Common/CRT/String.cpp <<'EOF'

    DLLEXPORT_FUNC(int, _isdigit_l, (int C, _locale_t)) {
      return C >= '0' && C <= '9';
    }

    DLLEXPORT_FUNC(int, _isxdigit_l, (int C, _locale_t)) {
      return (C >= '0' && C <= '9') || (C >= 'a' && C <= 'f') || (C >= 'A' && C <= 'F');
    }
    EOF
  '';

  nativeBuildInputs = [
    cmake
    ninja
    python3
  ];

  # winpthreads, for its sched.h and pthread.h; FEX links its own CRT, not this library
  buildInputs = [ windows.pthreads ];

  strictDeps = true;
  __structuredAttrs = true;

  # The settings of FEX's Data/CMake/toolchain_mingw.cmake, which expects llvm-mingw's
  # tool names; the cross stdenv gives the compilers and the target. The DLLs link
  # -nostdlib against FEX's own CRT, libc++ and libunwind, all statically
  cmakeFlags = [
    (lib.cmakeFeature "CMAKE_DLLTOOL" "${stdenv.cc.targetPrefix}dlltool")
    (lib.cmakeFeature "CMAKE_SHARED_LINKER_FLAGS_INIT" "-static -Wl,--file-alignment=4096,/mllvm:-align-loops=1")
    (lib.cmakeFeature "CMAKE_C_STANDARD_LIBRARIES" "")
    (lib.cmakeFeature "CMAKE_CXX_STANDARD_LIBRARIES" "")
    # CMake's C++20 module scan runs clang-scan-deps without cc-wrapper's include
    # paths, and FEX uses no modules
    (lib.cmakeBool "CMAKE_CXX_SCAN_FOR_MODULES" false)
    (lib.cmakeBool "FMT_MODULE" false)
    # The source has no .git to read these from
    (lib.cmakeFeature "OVERRIDE_VERSION" "FEX-${finalAttrs.version}")
    (lib.cmakeFeature "OVERRIDE_HASH" rev)
    # Flags from FEX's .github/workflows/wine_build
    (lib.cmakeBool "BUILD_TESTING" false)
    (lib.cmakeBool "ENABLE_LTO" false)
    (lib.cmakeBool "ENABLE_ASSERTIONS" false)
    (lib.cmakeBool "ENABLE_JEMALLOC_GLIBC_ALLOC" false)
    (lib.cmakeFeature "TUNE_ARCH" "generic")
    (lib.cmakeFeature "TUNE_CPU" "none")
    (lib.cmakeBool "RANGES_NATIVE" false)
  ];

  # Only the DLL; FEXCore is linked into it statically
  ninjaFlags = [ dll ];

  installPhase = ''
    runHook preInstall
    install -Dm644 -t $out/lib/wine/aarch64-windows Bin/lib${dll}.dll
    runHook postInstall
  '';

  meta = {
    description = "FEX x86 emulator DLL for ARM64 Wine (lib${dll}.dll)";
    homepage = "https://fex-emu.com/";
    changelog = "https://github.com/FEX-Emu/FEX/releases/tag/FEX-${finalAttrs.version}";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.fromSource ];
    platforms = [
      "aarch64-windows"
      "arm64ec-windows"
    ];
  };
})
