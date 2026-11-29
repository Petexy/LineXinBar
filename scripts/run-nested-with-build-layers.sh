#!/usr/bin/env bash
#
# Build LineXinBar for release using the whole machine, then run it nested in
# the current session.
#
# The build is faster than a plain `cargo build --release` for two reasons:
#
#   * every core is used, and the biggest crate is allowed to build in parallel
#     with itself (codegen-units), instead of on a single core;
#   * sccache remembers every crate it has built, so a rebuild compiles only
#     the crates you changed — the rest come straight from its cache.
#
# mold is used as the linker, which is much quicker than the default one.
#
# Usage:
#   scripts/run-nested-with-build-layers.sh        # one window
#   scripts/run-nested-with-build-layers.sh 3      # three windows
#
# This script is meant to be portable: it only needs tools that every
# distribution packages, and it says what to install when one is missing.

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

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

# The same settings as a local `.cargo/config.toml` would carry, but set here
# so the script works on its own, on any machine.
export RUSTC_WRAPPER=sccache
export CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16
export CARGO_PROFILE_RELEASE_LTO=false
export RUSTFLAGS="${RUSTFLAGS:-} -C linker=clang -C link-arg=-fuse-ld=mold"

cargo build --release --locked -j "$(nproc)"
exec ./scripts/run-nested.sh "$@"
