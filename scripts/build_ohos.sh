#!/usr/bin/env bash
# Run in a disposable checkout with the HarmonyOS Flutter and DevEco SDKs.
set -euo pipefail
# The pinned WebView forks have LFS resources only in example projects.
# They are not used by Anx Reader and the GitCode LFS endpoint needs auth.
export GIT_LFS_SKIP_SMUDGE=1
cd "$(dirname "${BASH_SOURCE[0]}")/.."
ruby scripts/prepare_ohos.rb
if [[ -f ohos/pubspec.lock ]]; then
  cp ohos/pubspec.lock pubspec.lock
  flutter pub get --enforce-lockfile
else
  flutter pub get
fi
flutter gen-l10n
dart run build_runner build --delete-conflicting-outputs
flutter analyze lib --no-fatal-infos --no-fatal-warnings
# Both packages are explicitly unsigned. Do not load developer signing configs.
flutter build hap --release --no-pub --no-codesign --target-platform=ohos-arm64 \
  --dart-define=isOhosStore=true
flutter build app --release --no-pub --no-codesign --target-platform=ohos-arm64 \
  --dart-define=isOhosStore=true

# Flutter writes canonical packages to build/ohos/hap and build/ohos/app.
# Verify those rather than collecting duplicate intermediate Hvigor outputs.
python3 scripts/collect_ohos_artifacts.py
