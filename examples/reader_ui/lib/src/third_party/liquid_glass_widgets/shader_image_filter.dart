// Copyright 2026, Sebastian Degenaar for pixel-innovations.com (liquid_glass_widgets)
//
// SPDX-License-Identifier: MIT

// ignore_for_file: public_member_api_docs

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;

bool? _supportsShaderFilterQuality;
bool? _debugShaderFilterQualityOverride;
final dynamic _shaderFilterCtor = ui.ImageFilter.shader;

/// Whether the running Flutter SDK's [ui.ImageFilter.shader] supports the
/// `filterQuality` named parameter (added in Flutter 3.50.0).
///
/// Returns `false` until [probeShaderFilterQuality] or
/// [createShaderImageFilter] has run, unless overridden in tests.
bool get supportsShaderFilterQuality =>
    _debugShaderFilterQualityOverride ??
    (_supportsShaderFilterQuality ?? false);

/// Probes once whether the running Flutter SDK supports
/// `ui.ImageFilter.shader(shader, filterQuality: ...)` and caches the result.
///
/// Uses a dynamic factory tear-off so this package remains source-compatible
/// with Flutter `>=3.41.0` while automatically enabling hardware bilinear
/// backdrop sampling (`FilterQuality.low`) on Flutter `>=3.50.0`.
bool probeShaderFilterQuality(ui.FragmentShader shader) {
  if (_debugShaderFilterQualityOverride case final override?) {
    return override;
  }
  if (_supportsShaderFilterQuality case final cached?) {
    return cached;
  }
  if (!ui.ImageFilter.isShaderFilterSupported) {
    return _supportsShaderFilterQuality = false;
  }
  try {
    // ignore: avoid_dynamic_calls
    _shaderFilterCtor(shader, filterQuality: ui.FilterQuality.low);
    return _supportsShaderFilterQuality = true;
  } on NoSuchMethodError {
    return _supportsShaderFilterQuality = false;
  } on UnsupportedError {
    return _supportsShaderFilterQuality = false;
  }
}

/// Creates a [ui.ImageFilter.shader] applying [filterQuality] when supported
/// by the running Flutter SDK (`>=3.50.0`), falling back to plain
/// `ui.ImageFilter.shader(shader)` on Flutter `3.41–3.49`.
ui.ImageFilter createShaderImageFilter(
  ui.FragmentShader shader, {
  ui.FilterQuality filterQuality = ui.FilterQuality.none,
}) {
  if (filterQuality == ui.FilterQuality.none) {
    return ui.ImageFilter.shader(shader);
  }
  if (_debugShaderFilterQualityOverride == false ||
      _supportsShaderFilterQuality == false) {
    return ui.ImageFilter.shader(shader);
  }
  try {
    // ignore: avoid_dynamic_calls
    final filter = _shaderFilterCtor(
      shader,
      filterQuality: filterQuality,
    ) as ui.ImageFilter;
    _supportsShaderFilterQuality = true;
    return filter;
  } on NoSuchMethodError {
    _supportsShaderFilterQuality = false;
    return ui.ImageFilter.shader(shader);
  } on UnsupportedError {
    _supportsShaderFilterQuality = false;
    return ui.ImageFilter.shader(shader);
  }
}

/// Overrides [supportsShaderFilterQuality] in tests so both Flutter `>=3.50.0`
/// hardware bilinear and Flutter `3.41–3.49` manual bilinear fallback paths
/// can be verified deterministically. Pass `null` to restore probing.
@visibleForTesting
void debugOverrideShaderFilterQuality(bool? override) {
  _debugShaderFilterQualityOverride = override;
}
