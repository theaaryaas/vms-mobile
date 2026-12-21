import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme_tokens.dart';
import 'ink_engine.dart';
import 'theme_transition_settings.dart';

enum ThemeTransitionKind {
  idle,
  ink,
  fade,
  wipe,
  circular,
  frost,
  sweep,
  layered,
}

class ThemeEffectParams {
  ThemeEffectParams({
    required this.easing,
    required this.origin,
    required this.size,
    required this.direction,
    required this.softnessPct,
    required this.blurPx,
    required this.bandWidthPct,
    required this.bandColors,
    required this.fromTokens,
    required this.toTokens,
    required this.layerStaggerMs,
    required this.layerOrder,
    required this.frostDarkTint,
  });

  final ThemeEasing easing;
  final Offset origin;
  final Size size;
  final ThemeWipeDirection direction;
  final double softnessPct;
  double blurPx;
  final double bandWidthPct;
  final List<Color> bandColors;
  final ThemeTokens fromTokens;
  final ThemeTokens toTokens;
  final int layerStaggerMs;
  final ThemeLayerOrder layerOrder;
  final bool frostDarkTint;
}

class ThemeTransitionController extends ChangeNotifier {
  ui.Image? snapshot;
  InkGrid? grid;
  List<InkLoop> loops = const [];
  ThemeTransitionKind kind = ThemeTransitionKind.idle;
  ThemeEffectParams? params;
  double t = 0;
  int durationMs = 0;
  bool busy = false;
  bool playing = false;
  bool previewing = false;
  String? announcement;
  Completer<void>? playback;
  int frostSlowFrames = 0;
  bool frostFellBack = false;
  int runId = 0;
  int beginCount = 0;
  int finishCount = 0;

  void setAnnouncement(String? value) {
    if (announcement == value) return;
    announcement = value;
    notifyListeners();
  }

  void begin({
    ui.Image? image,
    required ThemeTransitionKind kind,
    required int durationMs,
    InkGrid? grid,
    ThemeEffectParams? params,
  }) {
    snapshot?.dispose();
    snapshot = image;
    this.grid = grid;
    loops = const [];
    this.kind = kind;
    this.params = params;
    this.durationMs = durationMs;
    t = 0;
    busy = true;
    playing = false;
    frostSlowFrames = 0;
    frostFellBack = false;
    runId++;
    beginCount++;
    playback = Completer<void>();
    notifyListeners();
  }

  void play() {
    playing = true;
    notifyListeners();
  }

  void completePlayback() {
    playing = false;
    final p = playback;
    if (p != null && !p.isCompleted) p.complete();
  }

  void setProgress({required double t, List<InkLoop> loops = const []}) {
    this.t = t;
    this.loops = loops;
    notifyListeners();
  }

  void demoteFrost({required bool toFade}) {
    if (toFade) {
      kind = ThemeTransitionKind.fade;
      frostFellBack = true;
    } else if (params != null && params!.blurPx > 8) {
      params!.blurPx = 8;
    }
    notifyListeners();
  }

  void finish() {
    completePlayback();
    if (kind == ThemeTransitionKind.idle && snapshot == null && !busy) return;
    snapshot?.dispose();
    snapshot = null;
    grid = null;
    loops = const [];
    kind = ThemeTransitionKind.idle;
    params = null;
    t = 0;
    durationMs = 0;
    busy = false;
    playing = false;
    playback = null;
    frostSlowFrames = 0;
    finishCount++;
    notifyListeners();
  }
}
