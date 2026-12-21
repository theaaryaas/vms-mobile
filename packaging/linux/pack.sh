#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cargo build -p vms-app --release
mkdir -p "$ROOT/dist/linux"
cp "$ROOT/target/release/bitvivid-vms" "$ROOT/dist/linux/"
cp "$ROOT/packaging/linux/bitvivid-vms.desktop" "$ROOT/dist/linux/"
echo "Linux binary: $ROOT/dist/linux/bitvivid-vms"
echo "Package as AppImage or .deb using this payload."
