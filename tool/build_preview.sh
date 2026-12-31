#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
IENE_PREVIEW=1 "${FLUTTER:-flutter}" build apk --release --build-number=2004 --build-name=1.0.6
cp build/app/outputs/flutter-apk/app-release.apk le-iene-maps-m4.1-zoom-preview.apk
