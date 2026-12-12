#!/bin/bash
# Redesenha o ícone do app e grava Resources/AppIcon.icns.
# Uso: Scripts/make-icon.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

swift "$ROOT/Scripts/make-icon.swift" "$WORK/AppIcon.iconset"
iconutil --convert icns --output "$ROOT/Resources/AppIcon.icns" "$WORK/AppIcon.iconset"
echo "$ROOT/Resources/AppIcon.icns"
