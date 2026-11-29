#!/usr/bin/env bash
#
# Build and install LineXinBar from source on the machine this is run on.
#
# It does only what somebody would otherwise do by hand: work out which
# distribution this is, install the build dependencies that distribution needs,
# run the packaging build, and install what was built.
#
# The build is faster than a plain one because it uses sccache (every crate it
# has built before is taken from its cache, so a rebuild compiles only what you
# changed), mold (a quicker linker) and every core. Turn that off with
# --no-layers for a plain `cargo build`.
#
# Usage:
#   scripts/install.sh                # build with layers, then install
#   scripts/install.sh --build        # build only, do not install
#   scripts/install.sh --no-layers    # plain build (no sccache, no mold)
#
# Supported families: Debian and its derivatives (Ubuntu, Zorin, Mint, …),
# Fedora and its derivatives (RHEL, …), Arch and its derivatives (Manjaro,
# EndeavourOS, …), and NixOS (which installs through the flake, not a package).
# Anything else is refused with a clear message.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

build_only=false
layers=true
for arg in "$@"; do
    case "$arg" in
        --build) build_only=true ;;
        --no-layers) layers=false ;;
        -h|--help)
            sed -n '3,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *) echo "unknown option: $arg" >&2; exit 2 ;;
    esac
done

die() { echo "error: $*" >&2; exit 1; }
note() { echo "==> $*"; }

# --- which distribution is this? ------------------------------------------
id=""
like=""
if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    id="$(. /etc/os-release; echo "${ID:-}")"
    like="$(. /etc/os-release; echo "${ID_LIKE:-}")"
fi

family=""
case " $id $like " in
    *" debian "*|*" ubuntu "*) family=debian ;;
    *" fedora "*|*" rhel "*)    family=fedora ;;
    *" arch "*)                 family=arch ;;
    *" nixos "*)                family=nixos ;;
    *) die "unknown distribution (ID=\"$id\", ID_LIKE=\"$like\"). I support Debian/Ubuntu, Fedora/RHEL, Arch and NixOS." ;;
esac

note "distribution: $family"

if [[ "$(id -u)" -ne 0 ]]; then
    command -v sudo >/dev/null 2>&1 || die "I need sudo (or run as root) to install the dependencies"
    SUDO=sudo
else
    SUDO=
fi

# --- install what the build needs -----------------------------------------
case "$family" in
debian)
    $SUDO apt-get update
    $SUDO apt-get install -y \
        build-essential git pkg-config clang curl \
        libasound2-dev libgbm-dev libavcodec-dev libavformat-dev libavutil-dev \
        libinput-dev libpipewire-0.3-dev libseat-dev libswscale-dev \
        libsystemd-dev libudev-dev libxkbcommon-dev
    # libsystemd-dev is what makes the libseat check pass on Ubuntu 22.04,
    # which Linux Mint 21 is built on: its libseat.pc lists libsystemd under
    # Requires.private, and pkg-config resolves that for --exists there.
    # rustup and sccache are the build's own tools, and a distribution does not
    # always package them: Ubuntu 22.04, which Linux Mint 21 is built on, has
    # neither. Fall back to the official installer and to Cargo, and take mold
    # only where it is packaged.
    if ! $SUDO apt-get install -y rustup; then
        curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
            | sh -s -- -y --no-modify-path
    fi
    export PATH="$HOME/.cargo/bin:$PATH"
    if ! $SUDO apt-get install -y sccache; then
        cargo install sccache --locked
    fi
    $SUDO apt-get install -y mold || true
    ;;
fedora)
    # The spec's BuildRequires is the list to meet, and `dnf builddep` reads it
    # from the spec itself. sccache and mold are the fast build's own.
    $SUDO dnf install -y rpm-build dnf5-plugins git-core clang sccache mold
    $SUDO dnf builddep -y "$root/packaging/fedora/lxb-desktop.spec"
    ;;
arch)
    # base-devel carries makepkg; `rust` is Arch's cargo+rustc, which the
    # wrapper checks for before makepkg runs. The package's own dependencies
    # are pulled in by `makepkg --syncdeps` below. sccache and mold are the
    # fast build's own.
    $SUDO pacman -S --needed --noconfirm base-devel git rust clang sccache mold
    ;;
nixos)
    # NixOS builds from the flake; there is nothing to install with a package
    # manager, only Nix itself.
    command -v nix >/dev/null 2>&1 || die "I need Nix; install it from https://nixos.org/download/"
    ;;
esac

# --- the versions the build needs -----------------------------------------
# A crate can need a different library version than a distribution ships, and a
# compiler error deep inside a dependency is a poor way to be told. Each call is
# a pkg-config module, the package that provides it, the oldest version that
# builds, and the newest (empty where there is no ceiling). A machine outside
# the range is told so here, after the package manager above has already
# offered the newest it has.
#
# The PipeWire floor is the one that bites: libspa 0.10 needs 0.3.62, so Ubuntu
# 22.04 and Linux Mint 21, which ship 0.3.48, cannot build this and are told so
# instead of failing in the middle of a dependency.
need_version() {
    local module="$1" package="$2" floor="$3" ceiling="${4:-}" have
    have="$(pkg-config --modversion "$module" 2>/dev/null || true)"
    [[ -n "$have" ]] || return 0
    if [[ -n "$floor" ]] && ! printf '%s\n%s\n' "$floor" "$have" | sort -V -C; then
        die "$package is $have, older than the $floor the build needs; please upgrade it."
    fi
    if [[ -n "$ceiling" ]] && ! printf '%s\n%s\n' "$have" "$ceiling" | sort -V -C; then
        die "$package is $have, newer than the $ceiling the build supports; please install an older one."
    fi
}

need_version libpipewire-0.3 libpipewire-0.3-dev 0.3.62

# --- build ----------------------------------------------------------------
# rustup has to be told which toolchain to use the first time, and it puts its
# proxies in ~/.cargo/bin, which a non-login shell may not have on PATH.
if command -v rustup >/dev/null 2>&1; then
    rustup default stable >/dev/null 2>&1 || true
fi
export PATH="$HOME/.cargo/bin:$PATH"

# The packaging step builds a source archive from what Git lists, and a tree
# mounted into a container is often owned by a different uid — which Git refuses
# to read without being told it is safe.
command -v git >/dev/null 2>&1 && git config --global --add safe.directory "$root" 2>/dev/null || true

if $layers; then
    note "building with layers (sccache + mold, every core)"
    if command -v sccache >/dev/null 2>&1; then
        export RUSTC_WRAPPER=sccache
    else
        note "sccache is not available, so there is no crate cache"
    fi
    export CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16
    export CARGO_PROFILE_RELEASE_LTO=false
    if command -v mold >/dev/null 2>&1; then
        export RUSTFLAGS="${RUSTFLAGS:-} -C linker=clang -C link-arg=-fuse-ld=mold"
    else
        note "mold is not available, so the default linker is used"
    fi
else
    note "building without layers"
fi

if [[ "$family" == arch ]]; then
    # Let makepkg pull in the package's own dependencies from the official
    # repositories (never the AUR). Its check() runs the test suite, a handful
    # of whose tests need a fuller environment than a build sandbox gives; the
    # package itself is already built by then, so skip them.
    "$root/packaging/build.sh" arch -- --syncdeps --nocheck
elif [[ "$family" == fedora ]]; then
    # The spec's %check runs the test suite, a handful of whose tests need
    # loopback sockets a build sandbox does not always grant. The package
    # itself is already built by then, so skip them.
    "$root/packaging/build.sh" fedora --no-check
elif [[ "$family" == nixos ]]; then
    # NixOS takes the flake's package, not a distro package format. Flakes and
    # the `nix` command are still experimental features, so ask for them
    # explicitly rather than depend on the machine's nix.conf. Its check phase
    # runs the test suite, a handful of whose tests do not pass in a bare build
    # environment; the package itself is already built by then, so build it with
    # checks off, as the Fedora and Arch packages do. `nix build` has no
    # --no-check, so the derivation is overridden instead.
    nix --extra-experimental-features 'nix-command flakes' build --impure --no-link \
        --expr "let f = builtins.getFlake \"path:$root\"; in f.packages.\${builtins.currentSystem}.linexinbar.overrideAttrs (_: { doCheck = false; })"
else
    "$root/packaging/build.sh" "$family"
fi

$build_only && { note "done (built, not installed)"; exit 0; }

# --- install what was built -----------------------------------------------
note "installing"
case "$family" in
debian)
    $SUDO apt-get install -y "$root"/packaging/out/debian/*.deb
    ;;
fedora)
    # Binary packages only: the glob also catches the .src.rpm the build leaves
    # beside them, and a source package is not something to install on a machine.
    shopt -s nullglob
    fedora_bins=()
    for rpm in "$root"/packaging/out/fedora/*.rpm; do
        [[ "$rpm" == *.src.rpm ]] && continue
        fedora_bins+=("$rpm")
    done
    $SUDO dnf install -y "${fedora_bins[@]}"
    ;;
arch)
    # Binary packages only: the glob also catches the debug package the build
    # leaves beside them, which is not something to install on a machine.
    shopt -s nullglob
    arch_bins=()
    for pkg in "$root"/packaging/out/arch/*.pkg.tar.*; do
        [[ "$pkg" == *-debug-* ]] && continue
        arch_bins+=("$pkg")
    done
    $SUDO pacman -U --noconfirm "${arch_bins[@]}"
    ;;
nixos)
    cat >&2 <<'MSG'

On NixOS, LineXinBar is enabled through the module. Add this to your
configuration:

    imports = [ inputs.linexinbar.nixosModules.default ];
    programs.linexinbar.enable = true;

and rebuild the system:

    sudo nixos-rebuild switch
MSG
    ;;
esac

note "done"
