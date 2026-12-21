import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'windows_bridge.dart';

Future<ui.Image?> captureRepaintBoundary(GlobalKey key, {required double pixelRatio}) async {
  final ctx = key.currentContext;
  if (ctx == null) return null;
  final ro = ctx.findRenderObject();
  if (ro is! RenderRepaintBoundary) return null;
  try {
    return await ro.toImage(pixelRatio: pixelRatio.clamp(1.0, 4.0));
  } catch (_) {
    return null;
  }
}

List<Rect> collectTextureRects(RenderObject root) {
  final out = <Rect>[];
  void visit(RenderObject node) {
    if (node is TextureBox && node.hasSize) {
      try {
        final transform = node.getTransformTo(root);
        out.add(MatrixUtils.transformRect(transform, Offset.zero & node.size));
      } catch (_) {}
    }
    node.visitChildren(visit);
  }

  visit(root);
  return out;
}

Future<ui.Image> punchHoles(ui.Image src, List<Rect> logicalRects, double pixelRatio) async {
  if (logicalRects.isEmpty) return src;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawImage(src, Offset.zero, Paint());
  final clear = Paint()..blendMode = BlendMode.clear;
  for (final r in logicalRects) {
    canvas.drawRect(
      Rect.fromLTWH(
        r.left * pixelRatio,
        r.top * pixelRatio,
        r.width * pixelRatio,
        r.height * pixelRatio,
      ),
      clear,
    );
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(src.width, src.height);
  } finally {
    picture.dispose();
  }
}

Future<ui.Image?> captureThemeSnapshot(GlobalKey boundaryKey, {required double pixelRatio}) async {
  final flutterShot = await captureRepaintBoundary(boundaryKey, pixelRatio: pixelRatio);
  if (flutterShot != null) {
    final ro = boundaryKey.currentContext?.findRenderObject();
    if (ro != null) {
      final holes = collectTextureRects(ro);
      if (holes.isNotEmpty) {
        final punched = await punchHoles(flutterShot, holes, pixelRatio);
        if (!identical(punched, flutterShot)) flutterShot.dispose();
        return punched;
      }
    }
    return flutterShot;
  }
  return WindowsThemeBridge.captureWindow();
}
