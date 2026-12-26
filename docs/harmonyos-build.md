# HarmonyOS builds from the shared source tree

The standard Flutter SDK version is `.github/flutter-version`. HarmonyOS uses
the pinned `.github/flutter-ohos-version` and `.github/flutter-ohos-revision`.
The existing HarmonyOS checkout and its local commits are not modified.

## Standard Flutter

Install Flutter 3.47.9 and follow the usual `flutter pub get`,
`flutter gen-l10n`, `dart run build_runner build --delete-conflicting-outputs`,
and `flutter run` steps. No HarmonyOS tools or plugins are needed. Business
code imports `anx_platform_plugins`, whose default implementation is under
`packages/`.

## HarmonyOS

Use a **disposable checkout**, separate from your normal checkout and book data.
Install the [CPF-Flutter OH SDK](https://gitcode.com/CPF-Flutter/flutter_flutter)
pinned above and Huawei's official DevEco Command Line Tools. The local Mac's
SDK 21 accepts the OH Flutter setup but is too old to compile Flutter
3.47.9's native embedding: its auto-fill, window-mode and competition
strategy APIs are absent. Huawei documents [requestAutoFill as API 26.0.0](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-app-ability-autofillmanager/). Use official DevEco Command Line Tools 26.0.0
Release (API 26, [e.g. build 26.0.0.865](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/deveco-studio-new-features-2600/)). Preserve the previously configured
minimum runtime 6.0.0(20), update the build-time target to API 26, and verify
native compatibility before a release.

Put the OH Flutter and DevEco tools on `PATH` and
`DEVECO_SDK_HOME`/`HOS_SDK_HOME` on the SDK root, then run:

```sh
flutter --version
flutter doctor -v
bash scripts/build_ohos.sh
```

The preparation script generates an ignored `pubspec_overrides.yaml` merging
main overrides with `ohos/dependency_overrides.yaml` and switches the
`anx_platform_plugins` path to the OH implementation. It does not modify
Dart business sources or overwrite a developer's existing local build profile.
The unsigned JSON5 templates contain no credentials.
Mongol is kept at the standard-build version 9.3.0: the preparation
script fetches its exact pub.dev archive, verifies the pinned SHA-256 and
applies a narrow tracked patch for the OHOS TargetPlatform enum. Older
Anxcye OH math and native plugin forks are locked by commit. The pinned
WebView Git repositories only reference Git LFS for their standalone
examples' ICU file; the build disables LFS smudging for fetching OH
dependencies (not for the Anx Reader checkout), because fetching these
unused examples otherwise requires GitCode credentials. The build uses
`isOhosStore=true` to preserve the store-specific feature restrictions.
Use `ohos/pubspec.lock` for the independently resolved OH package versions
after they are verified. Never commit temporary generated overrides or
signing material.

## GitHub Actions

Run the **Build HarmonyOS (unsigned)** workflow manually from develop. It
installs the pinned OH Flutter SDK, resolves dependencies and analyzes common
business code, and compiles a real ARM64 release AOT binary. Select `aot` to exercise
that build on a clean runner without DevEco credentials. It first precaches the
universal Flutter engine artifacts (including `sky_engine`) and the OH engine.
The AOT stage runs
`dart pub get --enforce-lockfile` with `FLUTTER_ROOT` set to the pinned OH
Flutter SDK, because `flutter pub get` also tries to regenerate native Hvigor
files and requires DevEco. The AOT target generates the Dart plugin registrant;
full packaging still regenerates the native files using DevEco. Transient network
errors in the locked dependency fetch are retried up to three attempts. This is a compile
diagnostic only, **not** a HAP or installable package. Select `package`
(default) to continue with Huawei's official Linux x64 Command Line Tools.

Set `DEVECO_COMMAND_LINE_TOOLS_URL` as a repository Actions **secret** and
`DEVECO_COMMAND_LINE_TOOLS_SHA256` as an Actions variable, using the signed
download URL and SHA-256 supplied by Huawei's
[official download page](https://developer.huawei.com/consumer/cn/download/command-line-tools-for-hmos).
The URL may expire; renew it before triggering a fresh build. No third-party
SDK mirrors or signing keys are used. A missing or invalid download
configuration fails the build rather than publishing an empty artifact.

The workflow also runs independently on release tags from this repository. Stable
tags must point into main; alpha/beta tags into develop. The companion build is
not a dependency of the standard Build & Release workflow, so its failures do not
block other platforms, and its artifacts are not included in the standard Alpha
bundle or GitHub Release. Fork PRs and arbitrary refs cannot run this workflow
with access to the repository toolchain secret. Manual runs remain available on
develop. Release-tag execution has not yet been exercised (no version was
published for this test).

The workflow downloads the tool archive, verifies its SHA-256, builds unsigned
ARM64 HAP and APP packages, verifies their CRC and standalone/nested ARM64 ELF,
and uploads the two canonical packages and
build logs as separate Actions artifacts. No Play/AppGallery upload or automatic
release is triggered. Signed release distribution still requires native-device
smoke checks, separate
authorization and secure configuration.

## Verification status

The standard Flutter application and UI component suites pass on 3.47.9.
The OH dependency graph resolves with its dedicated lock file; application
localizations and generated providers build, and the OH Flutter AOT release
compiler produces a real ARM64 ELF library. A clean GitHub Actions runner also
completed the real HAP and APP build
using the official API 26 DevEco archive and verified its SHA-256,
then uploaded unsigned packages containing the ARM64 application. The older
local Mac DevEco API 21 cannot compile the new Flutter embedding. Native-device
execution remains unverified.
No signing or store upload is configured. The old OHOS store onboarding
consent and AI restriction are preserved; the expired historical trial-page
marketing text is not republished. Review all store policy and product plans
before distribution.

## Dedicated HarmonyOS prerelease signing and manual verification

The maintainer can manually run **HarmonyOS signed prerelease & signing verification** on develop. It uses the dedicated `harmonyos-signing` Actions
Environment restricted to develop and Alpha/Beta release tags. The owner must be both the dispatch and
rerun actor; exact Alpha/Beta tag, version and develop ancestry are validated before
accessing that Environment. Signing starts automatically without a second
manual approval. The public unsigned companion workflow never receives release
signing material. A manual develop test does not publish artifacts. On a trusted Alpha/Beta tag
only, the independently verified signed HAP is uploaded as an Actions artifact
for testing. No GitHub Release or AppGallery rollout is created by this workflow.

The environment's signing bundle transports only the existing release
keystore, release certificate, AppGallery provisioning profile, DevEco
encrypted signing configuration, and matching `material` directory.
It is not committed, cached, or logged. The test verifies the pinned API26
DevEco archive, prepares and builds unsigned first without the signing Secret,
then demonstrates that the cached build works offline. The signing step runs
unprivileged in an isolated network namespace, restores signing inputs in a
restricted temporary directory, and invokes DevEco through the Flutter OH
build commands. It validates both signed HAP and signed APP using the official
`hap-sign-tool.jar verify-app`, including the expected prior-release
certificate fingerprint, provisioning profile checksum, app bundle/build
identity, and ARM64 library. Only non-sensitive verification results and
package hashes are printed. A manual test discards both signed packages; an
Alpha/Beta tag retains only the verified HAP for a separate signed prerelease artifact. Stable tags are not authorized for signing. For a Beta, the maintainer can download that HAP, independently verify it against the release certificate/profile and attach it to the existing GitHub prerelease without modifying other release assets. No APP is published.
The signed APP, signing material and raw signing logs are always discarded.
Physical HarmonyOS installation has not yet been verified. A failed verification does not change the unsigned build or
standard release workflows.

Keep the current release identity; do not replace keys automatically or add
a signing secret to the repository-wide scope. If the certificate/profile
is renewed, separately verify the current AppGallery settings and update the
pinned public metadata. Stable/Beta signing, AppGallery submission and device installation remain
separate follow-up steps.
