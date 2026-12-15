#!/bin/bash
# Rebuilds dist/saucer-panic.pck (run on a desktop after changing art, tables or scripts).
# usage: tools/build_pack.sh /path/to/godot
set -e
cd "$(dirname "$0")/.."
G="${1:-godot}"
mkdir -p dist
"$G" --headless --path . --import
"$G" --headless --path . --export-pack pack dist/saucer-panic.pck
ls -la dist/saucer-panic.pck
