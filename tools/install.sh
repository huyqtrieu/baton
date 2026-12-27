#!/bin/sh
# Installs bin/baton for this user. Every version keeps its own directory, because the hooks of a
# running session point at the version that started it.
# usage: tools/install.sh [VERSION]   (default: the version in package.blood)
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
version=${1:-$(sed -n 's/^ *version: "\(.*\)"$/\1/p' "$root/package.blood")}
[ -x "$root/bin/baton" ] || { echo "Chưa có bin/baton. Chạy trước: blood build -o bin/baton" >&2; exit 1; }
dir=$HOME/.local/share/baton/versions/$version
bin=$HOME/.local/bin
mkdir -p "$dir" "$bin"
cp "$root/bin/baton" "$dir/baton.new"
chmod 755 "$dir/baton.new"
mv "$dir/baton.new" "$dir/baton"
ln -s "$dir/baton" "$bin/.baton.new.$$"
mv -h "$bin/.baton.new.$$" "$bin/baton"
echo "Đã cài baton $version vào $bin/baton"
case ":$PATH:" in *":$bin:"*) ;; *) echo "Hãy thêm $bin vào PATH" ;; esac
