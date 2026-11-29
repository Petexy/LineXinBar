#!/usr/bin/env bash
#
# Remove an installed LineXinBar — the counterpart of scripts/install.sh.
#
# It removes the packages install.sh installed, by whichever package manager
# this distribution uses, and for NixOS says how to finish, because there the
# shell is enabled through a module rather than a package.
#
# Usage:
#   scripts/uninstall.sh            # remove the packages
#   scripts/uninstall.sh --purge    # also remove this user's settings and the
#                                   # build's leftovers (cache and output)
#
# Supported families: Debian and its derivatives (Ubuntu, Zorin, Mint, …),
# Fedora and its derivatives (RHEL, …), Arch and its derivatives (Manjaro,
# EndeavourOS, …), and NixOS. Anything else is refused with a clear message.

set -euo pipefail

purge=false
for arg in "$@"; do
    case "$arg" in
        --purge) purge=true ;;
        -h|--help)
            sed -n '3,16p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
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

if [[ "$family" == nixos ]]; then
    # Nothing to remove with a package manager: on NixOS the shell is a module.
    cat >&2 <<'MSG'

On NixOS, LineXinBar is removed from your configuration. Delete these lines
from it:

    imports = [ inputs.linexinbar.nixosModules.default ];
    programs.linexinbar.enable = true;

and rebuild the system:

    sudo nixos-rebuild switch

Then remove the flake input from your flake.nix, and run `nix flake update`.
MSG
    exit 0
fi

if [[ "$(id -u)" -ne 0 ]]; then
    command -v sudo >/dev/null 2>&1 || die "I need sudo (or run as root) to remove the packages"
    SUDO=sudo
else
    SUDO=
fi

# The packages are named the same on every distribution that has them: the
# shell and its integrations under lxb-, and the compositor's base. Ask the
# package manager what is installed rather than assume, so a partial install
# is removed just as well as a full one.
case "$family" in
debian)
    installed="$($SUDO dpkg-query -W -f='${Package}\n' 2>/dev/null | grep -E '^(lxb-|linexinbar)' || true)"
    ;;
fedora)
    installed="$($SUDO rpm -qa --qf '%{NAME}\n' 2>/dev/null | grep -E '^(lxb-|linexinbar)' || true)"
    ;;
arch)
    installed="$($SUDO pacman -Qq 2>/dev/null | grep -E '^(lxb-|linexinbar)' || true)"
    ;;
esac

if [[ -z "$installed" ]]; then
    note "no LineXinBar packages are installed"
else
    note "removing: $(echo "$installed" | tr '\n' ' ')"
    case "$family" in
    debian)
        # shellcheck disable=SC2086
        $SUDO apt-get remove -y $installed
        # What the packages pulled in and nothing else needs now. Not fatal: a
        # machine that guards its own packages (sudo refuses to be autoremoved)
        # reports an error here, and the packages are already gone by then.
        $SUDO apt-get autoremove -y || true
        ;;
    fedora)
        # shellcheck disable=SC2086
        $SUDO dnf remove -y $installed
        ;;
    arch)
        # -Rns also takes the dependencies the packages pulled in and no longer
        # needed.
        # shellcheck disable=SC2086
        $SUDO pacman -Rns --noconfirm $installed
        ;;
    esac
fi

# --- this user's settings and the build's leftovers -----------------------
# The packages carry the program. What is left after them lives outside the
# packages: the settings the shell wrote in the home directory, the crate cache
# sccache keeps there too (which would otherwise outlive a deleted repository),
# and the packages and build tree the packaging build wrote into the checkout.
if $purge; then
    note "removing this user's settings and the build's leftovers"
    rm -rf ~/.config/lxb ~/.cache/lxb ~/.local/share/lxb ~/.local/state/lxb
    rm -rf ~/.cache/sccache
    root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    rm -rf "$root/packaging/out" "$root/target"
fi

note "done"
