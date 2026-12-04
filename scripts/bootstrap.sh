#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# The Linux half of the installer. install.ps1 runs it inside NixOS, as root:
#
#   bootstrap.sh state-version                       prints the release this image was built as
#   bootstrap.sh install <src> <host> <repo> <ref>   puts the configuration in /etc/nixos and
#                                                    builds it for the next start
#   bootstrap.sh update  <src> <host> <repo> <ref>   brings local.nix and the repo up to date
#                                                    and switches to it now
#
# <src> is this repository, already unpacked by Windows, with local.nix written beside it.
# Lines starting with "::" are read by install.ps1; everything else is the build's log.
set -eu
export PATH="/run/wrappers/bin:/run/current-system/sw/bin:/nix/var/nix/profiles/system/sw/bin:$PATH"
export NIX_CONFIG="experimental-features = nix-command flakes"

etc=/etc/nixos
step() { printf '::step %s\n' "$*"; }
fail() { printf '::error %s\n' "$*"; exit 1; }

case "${1:-}" in
state-version)
  v=$(sed -n 's/.*system\.stateVersion *= *"\([0-9.]*\)".*/\1/p' $etc/configuration.nix 2>/dev/null | head -n1)
  [ -n "$v" ] || v=$(nixos-version | cut -c1-5)
  echo "$v"
  exit 0
  ;;
install | update) ;;
*) fail "usage: bootstrap.sh state-version | install|update <src> <host> <repo> <ref>" ;;
esac

mode=$1 src=$2 host=$3 repo=$4 ref=$5
[ -f "$src/flake.nix" ] || fail "no flake.nix in $src"
[ -f "$src/local.nix" ] || fail "no local.nix in $src"

# Windows may have handed over CRLF files
strip_cr() { find "$1" -type f \( -name '*.nix' -o -name '*.sh' -o -name '*.lock' \) -exec sed -i 's/\r$//' {} +; }

git_setup() {
  # /etc/nixos becomes a clone of the repo, so `upgrade` can pull. Offline, it stays a plain folder.
  g=$(command -v git || true)
  [ -n "$g" ] || g=/nix/var/nix/profiles/system/sw/bin/git
  [ -x "$g" ] || return 0
  cd $etc
  if "$g" init -q -b main && "$g" remote add origin "$repo" &&
    "$g" fetch -q --depth 1 origin "$ref" 2>/dev/null && "$g" reset -q "origin/$ref"; then
    "$g" branch -q --set-upstream-to="origin/$ref" main 2>/dev/null || true
    # local.nix is ignored, but flakes only see files git knows about: mark it, never commit it
    "$g" add --intent-to-add --force local.nix
  else
    rm -rf $etc/.git
  fi
}

rebuild() {
  # exit 4: a unit failed to (re)start. On WSL that is NixOS-WSL's wsl-mnt-guard, which is harmless.
  set +e
  nixos-rebuild "$1" --flake "$etc#$host" -L 2>&1
  rc=$?
  set -e
  [ $rc = 0 ] || [ $rc = 4 ] || fail "nixos-rebuild $1 failed (exit $rc)"
}

if [ "$mode" = update ] && [ -d $etc/.git ]; then
  step "Updating /etc/nixos"
  install -m 644 "$src/local.nix" $etc/local.nix
  strip_cr $etc
  owner=$(stat -c %U $etc)
  # git cannot stash an intent-to-add file: unmark local.nix for the pull, then mark it again
  su -s /bin/sh "$owner" -c "git -C $etc rm --cached -q --ignore-unmatch local.nix; git -C $etc pull -q --autostash" 2>&1 ||
    echo "git pull failed; building what is there"
  su -s /bin/sh "$owner" -c "git -C $etc add --intent-to-add --force local.nix" 2>/dev/null || true
  step "Building NixOS"
  rebuild switch
  echo "::done"
  exit 0
fi

step "Placing the configuration in /etc/nixos"
if [ -e $etc ]; then
  keep="$etc.before-$(date +%Y%m%d-%H%M%S)"
  mv $etc "$keep"
  echo "kept the old /etc/nixos as $keep"
fi
mkdir -p $etc
cp -R "$src"/. $etc/
rm -rf $etc/.git
strip_cr $etc
chmod -R u+rwX,go+rX $etc

step "Building NixOS"
if [ "$mode" = install ]; then rebuild boot; else rebuild switch; fi

step "Linking /etc/nixos to the repository"
git_setup

echo "::done"
