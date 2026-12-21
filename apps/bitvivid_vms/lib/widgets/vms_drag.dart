import 'dart:convert';
import 'dart:io';

import 'package:screen_retriever/screen_retriever.dart';

import '../api/models.dart';

Directory liteTempDir() {
  final dir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}bitvivid_vms');
  dir.createSync(recursive: true);
  return dir;
}

File liteDropFile() => File('${liteTempDir().path}${Platform.pathSeparator}lite_drop.json');

Future<void> dropCamerasOnLiteWindows(List<Camera> cameras) async {
  final live = cameras.where((c) => !c.isOff).toList();
  if (live.isEmpty) return;
  try {
    final pt = await screenRetriever.getCursorScreenPoint();
    final payload = {
      'ts': DateTime.now().millisecondsSinceEpoch,
      'x': pt.dx,
      'y': pt.dy,
      'cameras': [for (final c in live) c.toJson()],
    };
    await liteDropFile().writeAsString(jsonEncode(payload), flush: true);
  } catch (_) {}
}
