#!/bin/sh
# Installs bin/baton for this user. Every version keeps its own directory, because the hooks of a
# running session point at the version that started it.
# usage: scripts/install.sh [VERSION]   (default: the version in core/package.blood)
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
version=${1:-$(sed -n 's/^ *version: "\(.*\)"$/\1/p' "$root/core/package.blood")}
[ -x "$root/bin/baton" ] || { echo "There is no bin/baton yet. Run this first: make core" >&2; exit 1; }
# What a deleted app left behind goes first, because it would take this command along later.
"$root/bin/baton" shell leave || :
dir=$HOME/.local/share/baton/versions/$version
bin=$HOME/.local/bin
mkdir -p "$dir" "$bin"
cp "$root/bin/baton" "$dir/baton.new"
chmod 755 "$dir/baton.new"
mv "$dir/baton.new" "$dir/baton"
ln -s "$dir/baton" "$bin/.baton.new.$$"
mv -h "$bin/.baton.new.$$" "$bin/baton"
echo "Installed baton $version in $bin/baton"
case ":$PATH:" in *":$bin:"*) ;; *) echo "Add $bin to PATH" ;; esac
