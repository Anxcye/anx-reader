#!/usr/bin/env bash
# Before the protected environment is accessed, validate the owner, exact
# event/ref, checked-out commit and ancestry. Run the same check again in the
# signing runner after approval.
set -euo pipefail
test "$GITHUB_REPOSITORY" = Anxcye/anx-reader
test "$GITHUB_ACTOR" = Anxcye
test "$GITHUB_TRIGGERING_ACTOR" = Anxcye
test "$(git rev-parse HEAD)" = "$GITHUB_SHA"
git merge-base --is-ancestor HEAD refs/remotes/origin/develop || {
  echo "::error::Signing source must be reachable from develop"
  exit 1
}
if [[ "$GITHUB_EVENT_NAME" == workflow_dispatch && "$GITHUB_REF" == refs/heads/develop ]]; then
  echo "Trusted owner manual signing verification"
elif [[ "$GITHUB_EVENT_NAME" == push && "$GITHUB_REF" == "refs/tags/$GITHUB_REF_NAME" && "$GITHUB_REF_NAME" =~ ^v([0-9]+\.[0-9]+\.[0-9]+)-(alpha|beta)\.[0-9]+$ ]]; then
  version="${BASH_REMATCH[1]}"
  grep -Eq "^version:[[:space:]]+${version//./\\.}\\+[0-9]+[[:space:]]*$" pubspec.yaml || {
    echo "::error::Prerelease tag and package version do not match"
    exit 1
  }
  echo "Trusted owner prerelease tag and app version verified"
else
  echo "::error::Unsupported signing event or ref"
  exit 1
fi
