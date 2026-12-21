import 'package:flutter/foundation.dart';

/// Debug counters for the theme-transition lifecycle.
/// Logs only in debug/profile when [enabled] is true; never logs secrets.
class ThemeTransitionTrace {
  ThemeTransitionTrace._();

  static bool enabled = kDebugMode;
  static int requests = 0;
  static int starts = 0;
  static int completions = 0;
  static int cancellations = 0;
  static int duplicates = 0;
  static int lastId = 0;
  static String lastSource = '';
  static String lastFrom = '';
  static String lastTo = '';
  static String lastEffect = '';

  static void reset() {
    requests = 0;
    starts = 0;
    completions = 0;
    cancellations = 0;
    duplicates = 0;
    lastId = 0;
    lastSource = '';
    lastFrom = '';
    lastTo = '';
    lastEffect = '';
  }

  static void request({
    required int id,
    required String source,
    required String from,
    required String to,
    required String effect,
  }) {
    requests++;
    lastId = id;
    lastSource = source;
    lastFrom = from;
    lastTo = to;
    lastEffect = effect;
    _log('request', 'id=$id source=$source from=$from to=$to effect=$effect');
  }

  static void duplicate(int id, String reason) {
    duplicates++;
    _log('duplicate', 'id=$id reason=$reason');
  }

  static void start(int id) {
    starts++;
    _log('start', 'id=$id starts=$starts');
  }

  static void complete(int id) {
    completions++;
    _log('complete', 'id=$id completions=$completions');
  }

  static void cancel(int id, String reason) {
    cancellations++;
    _log('cancel', 'id=$id reason=$reason cancellations=$cancellations');
  }

  static void _log(String event, String detail) {
    if (!enabled) return;
    debugPrint('theme_tx $event $detail');
  }
}
