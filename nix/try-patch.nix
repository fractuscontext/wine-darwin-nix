# SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
#
# SPDX-License-Identifier: MIT

# The shell function `tryPatch NAME FILE...`: applies every file, or none of them when any
# hunk of any file doesn't fit, so a new Wine release still builds when upstream changed
# (or already fixed) the code under a patch. The build log says what was applied or skipped,
# and each applied NAME is appended to $NIX_BUILD_TOP/applied-patches.
# Used by the recipes' own patches (prePatch) and by tryPatches (nix/wine-passthru.nix).
''
  touch "$NIX_BUILD_TOP/applied-patches"
  tryPatch() {
    local name=$1 f done=()
    shift
    for f in "$@"; do
      if patch -p1 --dry-run -s < "$f" > /dev/null 2>&1; then
        patch -p1 -s --no-backup-if-mismatch < "$f"
        done+=("$f")
      else
        for ((i = ''${#done[@]} - 1; i >= 0; i--)); do patch -p1 -R -s --no-backup-if-mismatch < "''${done[i]}"; done
        echo "tryPatch: skipping $name, which doesn't apply to Wine $version"
        return 0
      fi
    done
    echo "tryPatch: applied $name"
    echo "$name" >> "$NIX_BUILD_TOP/applied-patches"
  }
''
