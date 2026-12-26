#!/usr/bin/env bash
# Compile the Dart application for OHOS without native DevEco packaging.
# Run prepare_ohos, pub get and code generation in a disposable checkout first.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
mkdir -p build/ohos-aot
flutter precache --ohos
flutter assemble --no-version-check \
  --depfile build/ohos-aot/flutter_build.d \
  --output build/ohos-aot \
  -dTargetFile=lib/main.dart -dTargetPlatform=ohos -dBuildMode=release \
  -dTrackWidgetCreation=true -dTreeShakeIcons=true \
  --DartDefines="$(printf 'isOhosStore=true' | base64 | tr -d '\r\n')" -dOhosArchs=ohos-arm64 \
  ohos_aot_bundle_release_ohos-arm64
test -s build/ohos-aot/arm64-v8a/app.so
file build/ohos-aot/arm64-v8a/app.so
shasum -a 256 build/ohos-aot/arm64-v8a/app.so
