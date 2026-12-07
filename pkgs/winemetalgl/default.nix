# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: MIT

# WineMetalGL, OpenGL 1.0-4.6 on Metal for Wine, built from source for ARM64 Wine (11.23+)
# and laid out like Wine's lib/wine so pkgs/wine-patches/winemetalgl can copy it in:
#   aarch64-unix      libwinemetalgl.dylib (the core) and winemetalgl.so
#   aarch64-windows   winemetalgl.dll and opengl32.dll, ARM64X (ARM64 and x86_64 programs)
#   i386-windows      the same for 32-bit programs
# The same steps as upstream's scripts/stage-arm64-core.sh (the core, one CMake target) and
# scripts/build-wine-module-arm64.sh (the Wine module, with llvm-mingw and a Wine source
# tree's headers).
#
# Its opengl32.dll only forwards to winemetalgl.dll, and upstream installs it into each
# prefix with an opengl32=native override. Here it replaces Wine's own opengl32.dll,
# stamped as a builtin the way MetalSharp's Wine ships it, so every prefix uses it with no
# setup.
{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  python3,
  apple-sdk_27,
  llvm-mingw,
  # A Wine source, unpacked or a tarball, for the headers the module's unix side includes
  wineSrc,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "winemetalgl";
  version = "4.5.2";

  src = fetchFromGitHub {
    owner = "metalsharp";
    repo = "WineMetalGL";
    tag = "winemetalgl-${finalAttrs.version}";
    hash = "sha256-TFBtuKvb/C605R39IN4/1yrPu0+zKvfMkIgff7mdCCk=";
  };

  # Fixes of our own, applied to upstream's source
  patches = [ ];

  nativeBuildInputs = [
    cmake
    ninja
    python3
    llvm-mingw
  ];

  buildInputs = [ apple-sdk_27 ];

  dontUseCmakeConfigure = true;

  postPatch = ''
    patchShebangs scripts tools
  '';

  buildPhase = ''
    runHook preBuild

    # llvm-mingw's bin also has a plain `clang`, which targets Windows: name the Mac
    # compiler by its full path wherever a build picks one
    macCC=${stdenv.cc}/bin/cc
    macCXX=${stdenv.cc}/bin/c++

    # The core: what stage-arm64-core.sh builds. Without ThinLTO, whose bitcode the stdenv's
    # ar and linker (an older LLVM than the compiler) can't read
    cmake -S . -B build/arm64-release -G Ninja -DWMGL_HOST_ONLY=ON -DWMGL_LTO=OFF \
      -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 \
      -DCMAKE_C_COMPILER=$macCC -DCMAKE_CXX_COMPILER=$macCXX \
      -DCMAKE_OBJC_COMPILER=$macCC -DCMAKE_OBJCXX_COMPILER=$macCXX
    cmake --build build/arm64-release --target winemetalgl_core -j $NIX_BUILD_CORES

    # The Wine module, against the headers of a Wine source tree
    mkdir wine-src
    if [ -d ${wineSrc} ]; then
      cp -R ${wineSrc}/include wine-src/
      chmod -R u+w wine-src
    else
      tar -xf ${wineSrc} -C wine-src --strip-components=1 --wildcards '*/include/*'
    fi
    UNIX_CC=$macCC scripts/build-wine-module-arm64.sh $PWD/wine-src $PWD/build/wine-module-arm64

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    module=build/wine-module-arm64
    mkdir -p $out/aarch64-unix
    cp -R $module/aarch64-windows $module/i386-windows $out/
    cp $module/aarch64-unix/winemetalgl.so build/arm64-release/libwinemetalgl.dylib $out/aarch64-unix/
    # The Wine builtin signature at offset 64, which Wine wants on the DLLs it serves from
    # lib/wine (the build already puts it on winemetalgl.dll)
    for dll in $out/*-windows/opengl32.dll; do
      printf 'Wine builtin DLL\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0' | dd of=$dll bs=1 seek=64 conv=notrunc status=none
    done
    runHook postInstall
  '';

  meta = {
    description = "OpenGL 1.0-4.6 on Metal for ARM64 Wine";
    homepage = "https://github.com/metalsharp/WineMetalGL";
    license = with lib.licenses; [
      lgpl3Plus
      lgpl21Plus
    ];
    platforms = [ "aarch64-darwin" ];
  };
})
