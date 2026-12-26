#!/usr/bin/env bash
# Linux CI only: run signing commands with no external network and no root.
set -euo pipefail
[[ "${CI:-}" == true && "${GITHUB_ACTIONS:-}" == true && "${GITHUB_REPOSITORY:-}" == Anxcye/anx-reader ]]
[[ "$(uname -s)" == Linux && -n "${RUNNER_TEMP:-}" && -n "${GITHUB_WORKSPACE:-}" ]]
# Explicitly pass only the toolchain environment. Signing material, when
# needed, travels through stdin and is not an argument or environment value.
exec sudo -n unshare --net --fork --kill-child /bin/bash -c '
  set -euo pipefail
  /usr/sbin/ip link set lo up
  uid=$1; gid=$2; shift 2
  exec /usr/bin/setpriv --reuid="$uid" --regid="$gid" --init-groups --no-new-privs /usr/bin/env -i "$@"
' anx-ohos-offline "$(id -u)" "$(id -g)" \
  HOME="$HOME" USER="$(id -un)" LOGNAME="$(id -un)" SHELL=/bin/bash \
  PATH="$PATH" TMPDIR="$RUNNER_TEMP" \
  CI=true GITHUB_ACTIONS=true GITHUB_REPOSITORY="$GITHUB_REPOSITORY" \
  GITHUB_EVENT_NAME="$GITHUB_EVENT_NAME" GITHUB_REF="$GITHUB_REF" GITHUB_REF_NAME="$GITHUB_REF_NAME" \
  GITHUB_ACTOR="$GITHUB_ACTOR" GITHUB_TRIGGERING_ACTOR="$GITHUB_TRIGGERING_ACTOR" \
  GITHUB_WORKSPACE="$GITHUB_WORKSPACE" RUNNER_TEMP="$RUNNER_TEMP" \
  FLUTTER_ROOT="$FLUTTER_ROOT" JAVA_HOME="$JAVA_HOME" \
  DEVECO_SDK_HOME="$DEVECO_SDK_HOME" HOS_SDK_HOME="$HOS_SDK_HOME" \
  PUB_CACHE="${PUB_CACHE:-$HOME/.pub-cache}" GIT_LFS_SKIP_SMUDGE=1 \
  "$@"
