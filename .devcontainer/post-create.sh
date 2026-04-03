#!/usr/bin/env bash
set -euo pipefail

echo "[devcontainer] Verifying toolchain..."
node --version
npm --version
az version 1>/dev/null
azd version

echo "[devcontainer] Installing/refreshing Bicep CLI..."
az bicep install 1>/dev/null

echo "[devcontainer] Installing demo npm dependencies..."
npm --prefix demo install

echo "[devcontainer] Setup complete. Next steps:"
echo "  1) azd auth login"
echo "  2) azd up"
echo "  3) npm --prefix demo run dev"
