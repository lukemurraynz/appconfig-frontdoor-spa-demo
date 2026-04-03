#!/usr/bin/env bash
set -euo pipefail

echo "[devcontainer] Verifying toolchain..."
node --version
npm --version
az version 1>/dev/null
azd version

echo "[devcontainer] Installing/refreshing Bicep CLI..."
az bicep install 1>/dev/null

PROJECT_DIR=""
if [ -f "demo/package.json" ]; then
	PROJECT_DIR="demo"
elif [ -f "package.json" ]; then
	PROJECT_DIR="."
else
	echo "[devcontainer] Could not find package.json in ./demo or workspace root." >&2
	echo "[devcontainer] Skipping npm install."
fi

if [ -n "$PROJECT_DIR" ]; then
	echo "[devcontainer] Installing npm dependencies in '$PROJECT_DIR'..."
	set +e
	if [ "$PROJECT_DIR" = "." ]; then
		if [ -f "package-lock.json" ]; then
			npm ci
		else
			npm install
		fi
		NPM_EXIT=$?
	else
		if [ -f "$PROJECT_DIR/package-lock.json" ]; then
			npm --prefix "$PROJECT_DIR" ci
		else
			npm --prefix "$PROJECT_DIR" install
		fi
		NPM_EXIT=$?
	fi
	set -e

	if [ "$NPM_EXIT" -ne 0 ]; then
		echo "[devcontainer] Warning: npm install failed (exit code $NPM_EXIT)." >&2
		echo "[devcontainer] Continuing setup so the container is usable." >&2
	fi
fi

echo "[devcontainer] Setup complete. Next steps:"
echo "  1) azd auth login"
echo "  2) azd up"
if [ "$PROJECT_DIR" = "." ]; then
	echo "  3) npm run dev"
elif [ "$PROJECT_DIR" = "demo" ]; then
	echo "  3) npm --prefix demo run dev"
else
	echo "  3) run npm install and npm run dev in your app folder"
fi
