#!/usr/bin/env bash
set -euo pipefail

scripts_dir="$(cd "$(dirname "$0")" && pwd)"
expected="$(cat "$scripts_dir/../../.github/flutter-version")"
guard="$scripts_dir/check-flutter.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"
ln -s "$(command -v jq)" "$tmp/bin/jq"
cat > "$tmp/bin/flutter" <<'MOCK'
#!/bin/bash
if [ "${MOCK_FAIL:-}" = 1 ]; then exit 42; fi
printf '%s\n' "${MOCK_JSON:-invalid}"
MOCK
chmod +x "$tmp/bin/flutter"
PATH="$tmp/bin" MOCK_JSON="{\"frameworkVersion\":\"$expected\"}" /bin/bash "$guard" "$expected"
if PATH="$tmp/bin" MOCK_JSON='{"frameworkVersion":"0.0.0"}' /bin/bash "$guard" "$expected"; then exit 1; fi
if PATH="$tmp/bin" MOCK_JSON='invalid' /bin/bash "$guard" "$expected"; then exit 1; fi
if PATH="$tmp/bin" MOCK_FAIL=1 /bin/bash "$guard" "$expected"; then exit 1; fi
rm "$tmp/bin/flutter"
if PATH="$tmp/bin" /bin/bash "$guard" "$expected"; then exit 1; fi
echo "Flutter SDK version guard: 5 checks passed."
