#!/usr/bin/env bash
# The flake supplies Linux dependencies, not a mismatched nixpkgs Flutter.
set -euo pipefail

expected="${1:?Expected Flutter frameworkVersion required}"
if ! command -v flutter >/dev/null 2>&1; then
  echo "Anx Reader requires official Flutter $expected. Set ANX_FLUTTER_SDK to that SDK checkout." >&2
  exit 1
fi
if ! actual="$(flutter --no-version-check --version --machine | jq -er '.frameworkVersion')"; then
  echo "Unable to determine the Flutter SDK version; expected $expected." >&2
  exit 1
fi
if [ "$actual" != "$expected" ]; then
  echo "Anx Reader requires Flutter $expected (found $actual)." >&2
  exit 1
fi
echo "Anx Reader Linux dev shell: Flutter $actual"
