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

mkdir -p build/ohos-artifacts
python3 - <<'PY'
from pathlib import Path
import hashlib, shutil, zipfile
root = Path('ohos')
out = Path('build/ohos-artifacts')
for ext in ['.hap', '.app']:
    # Restrict to final unsigned package outputs, not files in SDK/plugins.
    packages = sorted(p for p in root.glob(f'**/build/**/outputs/**/*{ext}')
                      if p.is_file() and p.stat().st_size > 0
                      and not any(part in ('oh_modules', 'node_modules') for part in p.parts)
                      and not p.name.endswith('-signed'+ext))
    if not packages:
        raise SystemExit(f'No unsigned {ext} output')
    for p in packages:
        with zipfile.ZipFile(p) as archive:
            names = archive.namelist()
            if not names:
                raise SystemExit(f'Empty archive: {p}')
            if ext == '.hap' and not any(name.endswith('/libapp.so') or name == 'libapp.so' for name in names):
                raise SystemExit(f'HAP missing the Flutter application: {p}')
        dest = out / ('-'.join(p.relative_to(root).parts[:-1]) + '-' + p.name)
        shutil.copy2(p, dest)
        digest = hashlib.sha256()
        with dest.open("rb") as source:
            for block in iter(lambda: source.read(1024 * 1024), b""):
                digest.update(block)
        print(f'{dest}: {dest.stat().st_size} bytes sha256={digest.hexdigest()}')
PY
