#!/bin/bash
# Compila o pacote e monta build/Lente.app (com Info.plist e assinatura).
# Uso: Scripts/build-app.sh [release|debug]
# Assinatura: usa CODESIGN_IDENTITY se definida; senão a primeira identidade
# de desenvolvimento do chaveiro; senão assinatura ad-hoc ("-").
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${1:-release}"
APP="$ROOT/build/Lente.app"

cd "$ROOT"
swift build -c "$CONFIG"
BIN="$(swift build -c "$CONFIG" --show-bin-path)/Lente"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Lente"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
# Ícone: para redesenhar, rode Scripts/make-icon.sh.
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

IDENTITY="${CODESIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ]; then
    IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk '/^ *1\)/ {print $2; exit}')"
fi
if [ -n "$IDENTITY" ] && codesign --force --sign "$IDENTITY" "$APP" 2>/dev/null; then
    echo "Assinado com a identidade $IDENTITY"
else
    codesign --force --sign - "$APP"
    echo "Assinado ad-hoc (a permissão de câmera será pedida de novo a cada build)"
fi

echo "$APP"
