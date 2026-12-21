import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channelName = 'bitvivid.theme_transition';

class WindowsA11ySnapshot {
  const WindowsA11ySnapshot({
    this.animationsEnabled = true,
    this.highContrast = false,
    this.remoteSession = false,
  });

  final bool animationsEnabled;
  final bool highContrast;
  final bool remoteSession;
}

class WindowsThemeBridge {
  static const _ch = MethodChannel(_channelName);

  /// Tests set this false so missing platform channels do not hang.
  static bool nativeHooks = true;

  static bool get _supported => nativeHooks && !kIsWeb && Platform.isWindows;

  static Future<void> setImmersiveDarkMode(bool dark) async {
    if (!_supported) return;
    try {
      await _ch.invokeMethod<void>('setImmersiveDarkMode', dark)
          .timeout(const Duration(milliseconds: 300));
    } catch (_) {}
  }

  static Future<WindowsA11ySnapshot> queryAccessibility() async {
    if (!_supported) return const WindowsA11ySnapshot();
    try {
      final raw = await _ch.invokeMapMethod<String, dynamic>('queryAccessibility')
          .timeout(const Duration(milliseconds: 300));
      if (raw == null) return const WindowsA11ySnapshot();
      return WindowsA11ySnapshot(
        animationsEnabled: raw['animationsEnabled'] != false,
        highContrast: raw['highContrast'] == true,
        remoteSession: raw['remoteSession'] == true,
      );
    } catch (_) {
      return const WindowsA11ySnapshot();
    }
  }

  static Future<ui.Image?> captureWindow() async {
    if (!_supported) return null;
    try {
      final raw = await _ch.invokeMapMethod<String, dynamic>('captureWindow')
          .timeout(const Duration(milliseconds: 400));
      if (raw == null) return null;
      final w = (raw['width'] as num?)?.toInt() ?? 0;
      final h = (raw['height'] as num?)?.toInt() ?? 0;
      final bytes = raw['rgba'];
      if (w <= 0 || h <= 0 || bytes is! Uint8List) return null;
      if (bytes.length < w * h * 4) return null;
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        bytes,
        w,
        h,
        ui.PixelFormat.rgba8888,
        done.complete,
      );
      return await done.future;
    } catch (_) {
      return null;
    }
  }
}
