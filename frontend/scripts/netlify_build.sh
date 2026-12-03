#!/usr/bin/env bash
set -euo pipefail

# Install Flutter SDK on Netlify build containers if not already cached/installed
if ! command -v flutter >/dev/null 2>&1; then
  FLUTTER_DIR="${HOME}/.cache/flutter"
  if [ ! -d "${FLUTTER_DIR}/.git" ]; then
    echo "Installing Flutter SDK (stable) into ${FLUTTER_DIR}..."
    rm -rf "${FLUTTER_DIR}"
    git clone --depth 1 --branch stable https://github.com/flutter/flutter.git "${FLUTTER_DIR}"
  else
    echo "Using cached Flutter SDK at ${FLUTTER_DIR}"
  fi
  export PATH="${FLUTTER_DIR}/bin:${PATH}"
fi

flutter --version
flutter config --enable-web
flutter pub get

DEFINES=()
if [ -n "${ANITRACK_API_BASE_URL:-}" ]; then
  DEFINES+=("--dart-define=ANITRACK_API_BASE_URL=${ANITRACK_API_BASE_URL}")
else
  echo "WARNING: ANITRACK_API_BASE_URL is not set; defaulting to http://127.0.0.1:8000/api/v1"
fi

if [ -n "${ANITRACK_WS_BASE_URL:-}" ]; then
  DEFINES+=("--dart-define=ANITRACK_WS_BASE_URL=${ANITRACK_WS_BASE_URL}")
fi

flutter build web --release --no-wasm-dry-run "${DEFINES[@]}"
