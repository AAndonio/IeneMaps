#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
IENE_PREVIEW=1 "${FLUTTER:-flutter}" build apk --release --build-number=2010 --build-name=1.0.12
cp build/app/outputs/flutter-apk/app-release.apk IeneMaps-1.0.12.apk
