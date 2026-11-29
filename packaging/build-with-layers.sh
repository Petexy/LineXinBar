#!/usr/bin/env bash
#
# Build the installable packages — the very same ones packaging/build.sh
# builds — but with the build layers on: sccache, mold and every core.
#
# This is only that build made faster, so it takes the same targets and the
# same options and passes them straight through:
#
#   packaging/build-with-layers.sh debian
#   packaging/build-with-layers.sh fedora --no-check
#   packaging/build-with-layers.sh arch -- --syncdeps
#   packaging/build-with-layers.sh nix
#
# The build is faster for the reasons the sibling scripts give: every core is
# used, the largest crate is allowed to build in parallel with itself
# (codegen-units), sccache returns every crate it has built before, and mold
# links far quicker than the default linker.
#
# It is portable: it needs only tools every distribution packages, and it says
# what to install when one is missing.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

missing=()
for tool in cargo sccache mold clang; do
    command -v "$tool" >/dev/null 2>&1 || missing+=("$tool")
done

if ((${#missing[@]})); then
    cat >&2 <<MSG
Cannot build — missing tools: ${missing[*]}

Install them:

  * cargo (Rust):  https://rustup.rs

  * sccache, mold, clang — from your distribution's package manager:

      Debian / Ubuntu:  sudo apt install sccache mold clang
      Fedora:           sudo dnf install sccache mold clang
      Arch:             sudo pacman -S sccache mold clang
      openSUSE:         sudo zypper install sccache mold clang
      Alpine:           sudo apk add sccache mold clang
      macOS:            brew install sccache mold llvm

  If your distribution has no sccache package, cargo install sccache is enough.

Then run this script again.
MSG
    exit 1
fi

# The same settings a local `.cargo/config.toml` would carry, set here so the
# script works on its own, on any machine. The packaging scripts append to
# RUSTFLAGS rather than replace it, so mold and sccache reach the real build;
# CARGO_BUILD_JOBS gives Cargo every core (Fedora's own -j, capped to the
# memory the machine has, still wins on the command line).
export RUSTC_WRAPPER=sccache
export CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16
export CARGO_PROFILE_RELEASE_LTO=false
export RUSTFLAGS="${RUSTFLAGS:-} -C linker=clang -C link-arg=-fuse-ld=mold"
export CARGO_BUILD_JOBS="$(nproc)"

exec "$root/packaging/build.sh" "$@"
