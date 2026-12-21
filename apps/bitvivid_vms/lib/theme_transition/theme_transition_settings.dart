import 'ink_constants.dart';

enum ThemeTransitionEffect {
  liquidInk,
  fade,
  directionalWipe,
  circularReveal,
  frostGlass,
  gradientSweep,
  layeredSurface,
  none,
}

enum ThemeEasing { linear, ease, easeIn, easeOut, easeInOut, spring }

enum ThemeOriginMode { control, centre, topLeft, topRight, bottomLeft, bottomRight }

enum ThemeWipeDirection {
  leftToRight,
  rightToLeft,
  topToBottom,
  bottomToTop,
  diagonalDown,
  diagonalUp,
}

enum ThemeGradientMode { themeAccents, custom }

enum ThemeLayerOrder { backToFront, frontToBack }

const int kWipeMinDurationMs = 200;
const int kWipeMaxDurationMs = 2000;
const int kWipeDefaultDurationMs = 600;
const int kCircleMinDurationMs = 200;
const int kCircleMaxDurationMs = 2000;
const int kCircleDefaultDurationMs = 700;
const int kFrostMinDurationMs = 300;
const int kFrostMaxDurationMs = 2000;
const int kFrostDefaultDurationMs = 650;
const int kSweepMinDurationMs = 300;
const int kSweepMaxDurationMs = 3000;
const int kSweepDefaultDurationMs = 900;
const int kLayeredMinDurationMs = 400;
const int kLayeredMaxDurationMs = 2500;
const int kLayeredDefaultDurationMs = 900;
const int kWipeDefaultSoftness = 20;
const int kCircleDefaultSoftness = 10;
const int kFrostDefaultBlurPx = 20;
const int kFrostMaxBlurPx = 40;
const int kSweepDefaultBandPct = 30;
const int kLayeredDefaultStaggerMs = 90;

extension ThemeTransitionEffectCodec on ThemeTransitionEffect {
  String get id => switch (this) {
        ThemeTransitionEffect.liquidInk => 'liquidInk',
        ThemeTransitionEffect.fade => 'fade',
        ThemeTransitionEffect.directionalWipe => 'directionalWipe',
        ThemeTransitionEffect.circularReveal => 'circularReveal',
        ThemeTransitionEffect.frostGlass => 'frostGlass',
        ThemeTransitionEffect.gradientSweep => 'gradientSweep',
        ThemeTransitionEffect.layeredSurface => 'layeredSurface',
        ThemeTransitionEffect.none => 'none',
      };

  String get label => switch (this) {
        ThemeTransitionEffect.liquidInk => 'Liquid Ink Reveal',
        ThemeTransitionEffect.fade => 'Smooth Fade',
        ThemeTransitionEffect.directionalWipe => 'Directional Wipe',
        ThemeTransitionEffect.circularReveal => 'Circular Reveal',
        ThemeTransitionEffect.frostGlass => 'Frosted Glass Reveal',
        ThemeTransitionEffect.gradientSweep => 'Gradient Sweep',
        ThemeTransitionEffect.layeredSurface => 'Layered Surface Transition',
        ThemeTransitionEffect.none => 'None',
      };

  String get description => switch (this) {
        ThemeTransitionEffect.liquidInk => 'The new theme spreads like ink from where you clicked.',
        ThemeTransitionEffect.fade => 'Colours cross-fade smoothly.',
        ThemeTransitionEffect.directionalWipe => 'A soft edge sweeps across the window.',
        ThemeTransitionEffect.circularReveal => 'A circle grows from where you clicked.',
        ThemeTransitionEffect.frostGlass => 'The old theme frosts over and melts away.',
        ThemeTransitionEffect.gradientSweep => 'A coloured band sweeps the new theme in.',
        ThemeTransitionEffect.layeredSurface => 'Background, navigation, header and cards change one after another.',
        ThemeTransitionEffect.none => 'Instant theme switching without animation.',
      };

  bool get usesEasing => this != ThemeTransitionEffect.liquidInk && this != ThemeTransitionEffect.none;

  bool get usesOrigin =>
      this == ThemeTransitionEffect.circularReveal || this == ThemeTransitionEffect.liquidInk;

  bool get usesDirection =>
      this == ThemeTransitionEffect.directionalWipe || this == ThemeTransitionEffect.gradientSweep;

  bool get usesSoftness =>
      this == ThemeTransitionEffect.directionalWipe || this == ThemeTransitionEffect.circularReveal;

  bool get usesSnapshot => switch (this) {
        ThemeTransitionEffect.none || ThemeTransitionEffect.layeredSurface => false,
        _ => true,
      };

  static ThemeTransitionEffect fromId(String? id) {
    return switch (id) {
      'fade' => ThemeTransitionEffect.fade,
      'directionalWipe' => ThemeTransitionEffect.directionalWipe,
      'circularReveal' => ThemeTransitionEffect.circularReveal,
      'frostGlass' => ThemeTransitionEffect.frostGlass,
      'gradientSweep' => ThemeTransitionEffect.gradientSweep,
      'layeredSurface' => ThemeTransitionEffect.layeredSurface,
      'none' => ThemeTransitionEffect.none,
      _ => ThemeTransitionEffect.liquidInk,
    };
  }
}

extension ThemeEasingCodec on ThemeEasing {
  String get id => name;
  String get label => switch (this) {
        ThemeEasing.linear => 'Linear',
        ThemeEasing.ease => 'Ease',
        ThemeEasing.easeIn => 'Ease In',
        ThemeEasing.easeOut => 'Ease Out',
        ThemeEasing.easeInOut => 'Ease In-Out',
        ThemeEasing.spring => 'Spring',
      };

  static ThemeEasing fromId(String? id, ThemeEasing fallback) {
    for (final v in ThemeEasing.values) {
      if (v.id == id) return v;
    }
    return fallback;
  }
}

extension ThemeOriginModeCodec on ThemeOriginMode {
  String get id => name;
  String get label => switch (this) {
        ThemeOriginMode.control => 'From the control',
        ThemeOriginMode.centre => 'Centre',
        ThemeOriginMode.topLeft => 'Top left',
        ThemeOriginMode.topRight => 'Top right',
        ThemeOriginMode.bottomLeft => 'Bottom left',
        ThemeOriginMode.bottomRight => 'Bottom right',
      };

  static ThemeOriginMode fromId(String? id) {
    for (final v in ThemeOriginMode.values) {
      if (v.id == id) return v;
    }
    return ThemeOriginMode.control;
  }
}

extension ThemeWipeDirectionCodec on ThemeWipeDirection {
  String get id => name;
  String get label => switch (this) {
        ThemeWipeDirection.leftToRight => 'Left → right',
        ThemeWipeDirection.rightToLeft => 'Right → left',
        ThemeWipeDirection.topToBottom => 'Top → bottom',
        ThemeWipeDirection.bottomToTop => 'Bottom → top',
        ThemeWipeDirection.diagonalDown => 'Diagonal ↘',
        ThemeWipeDirection.diagonalUp => 'Diagonal ↖',
      };

  static ThemeWipeDirection fromId(String? id) {
    for (final v in ThemeWipeDirection.values) {
      if (v.id == id) return v;
    }
    return ThemeWipeDirection.leftToRight;
  }
}

extension ThemeGradientModeCodec on ThemeGradientMode {
  String get id => name;
  String get label => switch (this) {
        ThemeGradientMode.themeAccents => 'Theme accents',
        ThemeGradientMode.custom => 'Custom colours',
      };

  static ThemeGradientMode fromId(String? id) {
    return id == 'custom' ? ThemeGradientMode.custom : ThemeGradientMode.themeAccents;
  }
}

extension ThemeLayerOrderCodec on ThemeLayerOrder {
  String get id => name;
  String get label => switch (this) {
        ThemeLayerOrder.backToFront => 'Back to front',
        ThemeLayerOrder.frontToBack => 'Front to back',
      };

  static ThemeLayerOrder fromId(String? id) {
    return id == 'frontToBack' ? ThemeLayerOrder.frontToBack : ThemeLayerOrder.backToFront;
  }
}

class ThemeTransitionPrefs {
  const ThemeTransitionPrefs({
    this.effect = ThemeTransitionEffect.liquidInk,
    this.inkDurationMs = kInkRefDurationMs,
    this.fadeDurationMs = kInkFadeMs,
    this.delayMs = kInkDefaultDelayMs,
    this.wipeDurationMs = kWipeDefaultDurationMs,
    this.circleDurationMs = kCircleDefaultDurationMs,
    this.frostDurationMs = kFrostDefaultDurationMs,
    this.sweepDurationMs = kSweepDefaultDurationMs,
    this.layeredDurationMs = kLayeredDefaultDurationMs,
    this.fadeEasing = ThemeEasing.linear,
    this.wipeEasing = ThemeEasing.easeInOut,
    this.circleEasing = ThemeEasing.easeInOut,
    this.frostEasing = ThemeEasing.easeOut,
    this.sweepEasing = ThemeEasing.easeInOut,
    this.layeredEasing = ThemeEasing.easeOut,
    this.originMode = ThemeOriginMode.control,
    this.direction = ThemeWipeDirection.leftToRight,
    this.wipeSoftnessPct = kWipeDefaultSoftness,
    this.circleSoftnessPct = kCircleDefaultSoftness,
    this.blurPx = kFrostDefaultBlurPx,
    this.gradientMode = ThemeGradientMode.themeAccents,
    this.customColorA = '#3F51D8',
    this.customColorB = '#8C9BFF',
    this.customColorC = '',
    this.bandWidthPct = kSweepDefaultBandPct,
    this.layerStaggerMs = kLayeredDefaultStaggerMs,
    this.layerOrder = ThemeLayerOrder.backToFront,
  });

  final ThemeTransitionEffect effect;
  final int inkDurationMs;
  final int fadeDurationMs;
  final int delayMs;
  final int wipeDurationMs;
  final int circleDurationMs;
  final int frostDurationMs;
  final int sweepDurationMs;
  final int layeredDurationMs;
  final ThemeEasing fadeEasing;
  final ThemeEasing wipeEasing;
  final ThemeEasing circleEasing;
  final ThemeEasing frostEasing;
  final ThemeEasing sweepEasing;
  final ThemeEasing layeredEasing;
  final ThemeOriginMode originMode;
  final ThemeWipeDirection direction;
  final int wipeSoftnessPct;
  final int circleSoftnessPct;
  final int blurPx;
  final ThemeGradientMode gradientMode;
  final String customColorA;
  final String customColorB;
  final String customColorC;
  final int bandWidthPct;
  final int layerStaggerMs;
  final ThemeLayerOrder layerOrder;

  bool get animationEnabled => effect != ThemeTransitionEffect.none;

  ThemeEasing get easing => switch (effect) {
        ThemeTransitionEffect.fade => fadeEasing,
        ThemeTransitionEffect.directionalWipe => wipeEasing,
        ThemeTransitionEffect.circularReveal => circleEasing,
        ThemeTransitionEffect.frostGlass => frostEasing,
        ThemeTransitionEffect.gradientSweep => sweepEasing,
        ThemeTransitionEffect.layeredSurface => layeredEasing,
        _ => ThemeEasing.linear,
      };

  int get durationMs => switch (effect) {
        ThemeTransitionEffect.fade => fadeDurationMs,
        ThemeTransitionEffect.liquidInk => inkDurationMs,
        ThemeTransitionEffect.directionalWipe => wipeDurationMs,
        ThemeTransitionEffect.circularReveal => circleDurationMs,
        ThemeTransitionEffect.frostGlass => frostDurationMs,
        ThemeTransitionEffect.gradientSweep => sweepDurationMs,
        ThemeTransitionEffect.layeredSurface => layeredDurationMs,
        ThemeTransitionEffect.none => 0,
      };

  int get durationMin => switch (effect) {
        ThemeTransitionEffect.fade => kFadeMinDurationMs,
        ThemeTransitionEffect.directionalWipe => kWipeMinDurationMs,
        ThemeTransitionEffect.circularReveal => kCircleMinDurationMs,
        ThemeTransitionEffect.frostGlass => kFrostMinDurationMs,
        ThemeTransitionEffect.gradientSweep => kSweepMinDurationMs,
        ThemeTransitionEffect.layeredSurface => kLayeredMinDurationMs,
        ThemeTransitionEffect.none => 0,
        ThemeTransitionEffect.liquidInk => kInkMinDurationMs,
      };

  int get durationMax => switch (effect) {
        ThemeTransitionEffect.fade => kFadeMaxDurationMs,
        ThemeTransitionEffect.directionalWipe => kWipeMaxDurationMs,
        ThemeTransitionEffect.circularReveal => kCircleMaxDurationMs,
        ThemeTransitionEffect.frostGlass => kFrostMaxDurationMs,
        ThemeTransitionEffect.gradientSweep => kSweepMaxDurationMs,
        ThemeTransitionEffect.layeredSurface => kLayeredMaxDurationMs,
        ThemeTransitionEffect.none => 0,
        ThemeTransitionEffect.liquidInk => kInkMaxDurationMs,
      };

  int get durationStep => effect == ThemeTransitionEffect.fade ? 10 : 100;

  int get softnessPct =>
      effect == ThemeTransitionEffect.circularReveal ? circleSoftnessPct : wipeSoftnessPct;

  List<String> get customColors {
    final out = <String>[
      if (isHexColor(customColorA)) customColorA,
      if (isHexColor(customColorB)) customColorB,
      if (isHexColor(customColorC)) customColorC,
    ];
    if (out.length < 2) return const ['#3F51D8', '#8C9BFF'];
    return out;
  }

  ThemeTransitionPrefs copyWith({
    ThemeTransitionEffect? effect,
    int? inkDurationMs,
    int? fadeDurationMs,
    int? delayMs,
    int? wipeDurationMs,
    int? circleDurationMs,
    int? frostDurationMs,
    int? sweepDurationMs,
    int? layeredDurationMs,
    int? durationMs,
    bool? animationEnabled,
    ThemeEasing? fadeEasing,
    ThemeEasing? wipeEasing,
    ThemeEasing? circleEasing,
    ThemeEasing? frostEasing,
    ThemeEasing? sweepEasing,
    ThemeEasing? layeredEasing,
    ThemeEasing? easing,
    ThemeOriginMode? originMode,
    ThemeWipeDirection? direction,
    int? wipeSoftnessPct,
    int? circleSoftnessPct,
    int? blurPx,
    ThemeGradientMode? gradientMode,
    String? customColorA,
    String? customColorB,
    String? customColorC,
    int? bandWidthPct,
    int? layerStaggerMs,
    ThemeLayerOrder? layerOrder,
  }) {
    var nextEffect = effect ?? this.effect;
    if (animationEnabled != null) {
      if (!animationEnabled) {
        nextEffect = ThemeTransitionEffect.none;
      } else if (nextEffect == ThemeTransitionEffect.none) {
        nextEffect = ThemeTransitionEffect.liquidInk;
      }
    }
    var ink = (inkDurationMs ?? this.inkDurationMs).clamp(kInkMinDurationMs, kInkMaxDurationMs);
    var fade = (fadeDurationMs ?? this.fadeDurationMs).clamp(kFadeMinDurationMs, kFadeMaxDurationMs);
    var wipe = (wipeDurationMs ?? this.wipeDurationMs).clamp(kWipeMinDurationMs, kWipeMaxDurationMs);
    var circle = (circleDurationMs ?? this.circleDurationMs).clamp(kCircleMinDurationMs, kCircleMaxDurationMs);
    var frost = (frostDurationMs ?? this.frostDurationMs).clamp(kFrostMinDurationMs, kFrostMaxDurationMs);
    var sweep = (sweepDurationMs ?? this.sweepDurationMs).clamp(kSweepMinDurationMs, kSweepMaxDurationMs);
    var layered = (layeredDurationMs ?? this.layeredDurationMs).clamp(kLayeredMinDurationMs, kLayeredMaxDurationMs);
    if (durationMs != null && nextEffect != ThemeTransitionEffect.none) {
      switch (nextEffect) {
        case ThemeTransitionEffect.fade:
          fade = durationMs.clamp(kFadeMinDurationMs, kFadeMaxDurationMs);
        case ThemeTransitionEffect.liquidInk:
          ink = durationMs.clamp(kInkMinDurationMs, kInkMaxDurationMs);
        case ThemeTransitionEffect.directionalWipe:
          wipe = durationMs.clamp(kWipeMinDurationMs, kWipeMaxDurationMs);
        case ThemeTransitionEffect.circularReveal:
          circle = durationMs.clamp(kCircleMinDurationMs, kCircleMaxDurationMs);
        case ThemeTransitionEffect.frostGlass:
          frost = durationMs.clamp(kFrostMinDurationMs, kFrostMaxDurationMs);
        case ThemeTransitionEffect.gradientSweep:
          sweep = durationMs.clamp(kSweepMinDurationMs, kSweepMaxDurationMs);
        case ThemeTransitionEffect.layeredSurface:
          layered = durationMs.clamp(kLayeredMinDurationMs, kLayeredMaxDurationMs);
        case ThemeTransitionEffect.none:
          break;
      }
    }
    ThemeEasing fadeE = fadeEasing ?? this.fadeEasing;
    ThemeEasing wipeE = wipeEasing ?? this.wipeEasing;
    ThemeEasing circleE = circleEasing ?? this.circleEasing;
    ThemeEasing frostE = frostEasing ?? this.frostEasing;
    ThemeEasing sweepE = sweepEasing ?? this.sweepEasing;
    ThemeEasing layeredE = layeredEasing ?? this.layeredEasing;
    if (easing != null) {
      switch (nextEffect) {
        case ThemeTransitionEffect.fade:
          fadeE = easing;
        case ThemeTransitionEffect.directionalWipe:
          wipeE = easing;
        case ThemeTransitionEffect.circularReveal:
          circleE = easing;
        case ThemeTransitionEffect.frostGlass:
          frostE = easing;
        case ThemeTransitionEffect.gradientSweep:
          sweepE = easing;
        case ThemeTransitionEffect.layeredSurface:
          layeredE = easing;
        default:
          break;
      }
    }
    return ThemeTransitionPrefs(
      effect: nextEffect,
      inkDurationMs: ink,
      fadeDurationMs: fade,
      delayMs: (delayMs ?? this.delayMs).clamp(kInkMinDelayMs, kInkMaxDelayMs),
      wipeDurationMs: wipe,
      circleDurationMs: circle,
      frostDurationMs: frost,
      sweepDurationMs: sweep,
      layeredDurationMs: layered,
      fadeEasing: fadeE,
      wipeEasing: wipeE,
      circleEasing: circleE,
      frostEasing: frostE,
      sweepEasing: sweepE,
      layeredEasing: layeredE,
      originMode: originMode ?? this.originMode,
      direction: direction ?? this.direction,
      wipeSoftnessPct: (wipeSoftnessPct ?? this.wipeSoftnessPct).clamp(0, 100),
      circleSoftnessPct: (circleSoftnessPct ?? this.circleSoftnessPct).clamp(0, 100),
      blurPx: (blurPx ?? this.blurPx).clamp(0, kFrostMaxBlurPx),
      gradientMode: gradientMode ?? this.gradientMode,
      customColorA: normalizeHex(customColorA ?? this.customColorA) ?? this.customColorA,
      customColorB: normalizeHex(customColorB ?? this.customColorB) ?? this.customColorB,
      customColorC: customColorC == null
          ? this.customColorC
          : (customColorC.isEmpty ? '' : (normalizeHex(customColorC) ?? '')),
      bandWidthPct: (bandWidthPct ?? this.bandWidthPct).clamp(10, 60),
      layerStaggerMs: (layerStaggerMs ?? this.layerStaggerMs).clamp(0, 300),
      layerOrder: layerOrder ?? this.layerOrder,
    );
  }

  /// Reset options for the currently selected effect only.
  ThemeTransitionPrefs resetSelected() {
    switch (effect) {
      case ThemeTransitionEffect.liquidInk:
        return copyWith(inkDurationMs: kInkRefDurationMs, originMode: ThemeOriginMode.control);
      case ThemeTransitionEffect.fade:
        return copyWith(fadeDurationMs: kInkFadeMs, fadeEasing: ThemeEasing.linear);
      case ThemeTransitionEffect.directionalWipe:
        return copyWith(
          wipeDurationMs: kWipeDefaultDurationMs,
          wipeEasing: ThemeEasing.easeInOut,
          direction: ThemeWipeDirection.leftToRight,
          wipeSoftnessPct: kWipeDefaultSoftness,
        );
      case ThemeTransitionEffect.circularReveal:
        return copyWith(
          circleDurationMs: kCircleDefaultDurationMs,
          circleEasing: ThemeEasing.easeInOut,
          originMode: ThemeOriginMode.control,
          circleSoftnessPct: kCircleDefaultSoftness,
        );
      case ThemeTransitionEffect.frostGlass:
        return copyWith(frostDurationMs: kFrostDefaultDurationMs, frostEasing: ThemeEasing.easeOut, blurPx: kFrostDefaultBlurPx);
      case ThemeTransitionEffect.gradientSweep:
        return copyWith(
          sweepDurationMs: kSweepDefaultDurationMs,
          sweepEasing: ThemeEasing.easeInOut,
          direction: ThemeWipeDirection.leftToRight,
          gradientMode: ThemeGradientMode.themeAccents,
          bandWidthPct: kSweepDefaultBandPct,
        );
      case ThemeTransitionEffect.layeredSurface:
        return copyWith(
          layeredDurationMs: kLayeredDefaultDurationMs,
          layeredEasing: ThemeEasing.easeOut,
          layerStaggerMs: kLayeredDefaultStaggerMs,
          layerOrder: ThemeLayerOrder.backToFront,
        );
      case ThemeTransitionEffect.none:
        return this;
    }
  }

  static ThemeTransitionPrefs defaults() => const ThemeTransitionPrefs();

  Map<String, Object> toStore() => {
        'themeTransitionEffect': effect.id,
        'themeAnimationEnabled': animationEnabled,
        'themeInkDurationMs': inkDurationMs,
        'themeFadeDurationMs': fadeDurationMs,
        'themeAnimationDurationMs': durationMs,
        'themeAnimationDelayMs': delayMs,
        'themeWipeDurationMs': wipeDurationMs,
        'themeCircleDurationMs': circleDurationMs,
        'themeFrostDurationMs': frostDurationMs,
        'themeSweepDurationMs': sweepDurationMs,
        'themeLayeredDurationMs': layeredDurationMs,
        'themeFadeEasing': fadeEasing.id,
        'themeWipeEasing': wipeEasing.id,
        'themeCircleEasing': circleEasing.id,
        'themeFrostEasing': frostEasing.id,
        'themeSweepEasing': sweepEasing.id,
        'themeLayeredEasing': layeredEasing.id,
        'themeOriginMode': originMode.id,
        'themeWipeDirection': direction.id,
        'themeWipeSoftness': wipeSoftnessPct,
        'themeCircleSoftness': circleSoftnessPct,
        'themeFrostBlurPx': blurPx,
        'themeGradientMode': gradientMode.id,
        'themeCustomColorA': customColorA,
        'themeCustomColorB': customColorB,
        'themeCustomColorC': customColorC,
        'themeBandWidthPct': bandWidthPct,
        'themeLayerStaggerMs': layerStaggerMs,
        'themeLayerOrder': layerOrder.id,
      };

  static ThemeTransitionPrefs fromStore({
    required String? effectId,
    required bool? animationEnabled,
    required int? inkDurationMs,
    required int? fadeDurationMs,
    required int? delayMs,
    int? wipeDurationMs,
    int? circleDurationMs,
    int? frostDurationMs,
    int? sweepDurationMs,
    int? layeredDurationMs,
    String? fadeEasing,
    String? wipeEasing,
    String? circleEasing,
    String? frostEasing,
    String? sweepEasing,
    String? layeredEasing,
    String? originMode,
    String? direction,
    int? wipeSoftnessPct,
    int? circleSoftnessPct,
    int? blurPx,
    String? gradientMode,
    String? customColorA,
    String? customColorB,
    String? customColorC,
    int? bandWidthPct,
    int? layerStaggerMs,
    String? layerOrder,
  }) {
    var effect = ThemeTransitionEffectCodec.fromId(effectId);
    if (animationEnabled == false) effect = ThemeTransitionEffect.none;
    return ThemeTransitionPrefs.validated(
      effect: effect,
      inkDurationMs: inkDurationMs,
      fadeDurationMs: fadeDurationMs,
      delayMs: delayMs,
      wipeDurationMs: wipeDurationMs,
      circleDurationMs: circleDurationMs,
      frostDurationMs: frostDurationMs,
      sweepDurationMs: sweepDurationMs,
      layeredDurationMs: layeredDurationMs,
      fadeEasing: ThemeEasingCodec.fromId(fadeEasing, ThemeEasing.linear),
      wipeEasing: ThemeEasingCodec.fromId(wipeEasing, ThemeEasing.easeInOut),
      circleEasing: ThemeEasingCodec.fromId(circleEasing, ThemeEasing.easeInOut),
      frostEasing: ThemeEasingCodec.fromId(frostEasing, ThemeEasing.easeOut),
      sweepEasing: ThemeEasingCodec.fromId(sweepEasing, ThemeEasing.easeInOut),
      layeredEasing: ThemeEasingCodec.fromId(layeredEasing, ThemeEasing.easeOut),
      originMode: ThemeOriginModeCodec.fromId(originMode),
      direction: ThemeWipeDirectionCodec.fromId(direction),
      wipeSoftnessPct: wipeSoftnessPct,
      circleSoftnessPct: circleSoftnessPct,
      blurPx: blurPx,
      gradientMode: ThemeGradientModeCodec.fromId(gradientMode),
      customColorA: customColorA,
      customColorB: customColorB,
      customColorC: customColorC,
      bandWidthPct: bandWidthPct,
      layerStaggerMs: layerStaggerMs,
      layerOrder: ThemeLayerOrderCodec.fromId(layerOrder),
    );
  }

  static ThemeTransitionPrefs validated({
    ThemeTransitionEffect? effect,
    int? inkDurationMs,
    int? fadeDurationMs,
    int? delayMs,
    int? wipeDurationMs,
    int? circleDurationMs,
    int? frostDurationMs,
    int? sweepDurationMs,
    int? layeredDurationMs,
    ThemeEasing? fadeEasing,
    ThemeEasing? wipeEasing,
    ThemeEasing? circleEasing,
    ThemeEasing? frostEasing,
    ThemeEasing? sweepEasing,
    ThemeEasing? layeredEasing,
    ThemeOriginMode? originMode,
    ThemeWipeDirection? direction,
    int? wipeSoftnessPct,
    int? circleSoftnessPct,
    int? blurPx,
    ThemeGradientMode? gradientMode,
    String? customColorA,
    String? customColorB,
    String? customColorC,
    int? bandWidthPct,
    int? layerStaggerMs,
    ThemeLayerOrder? layerOrder,
  }) {
    return const ThemeTransitionPrefs().copyWith(
      effect: effect,
      inkDurationMs: inkDurationMs,
      fadeDurationMs: fadeDurationMs,
      delayMs: delayMs,
      wipeDurationMs: wipeDurationMs,
      circleDurationMs: circleDurationMs,
      frostDurationMs: frostDurationMs,
      sweepDurationMs: sweepDurationMs,
      layeredDurationMs: layeredDurationMs,
      fadeEasing: fadeEasing,
      wipeEasing: wipeEasing,
      circleEasing: circleEasing,
      frostEasing: frostEasing,
      sweepEasing: sweepEasing,
      layeredEasing: layeredEasing,
      originMode: originMode,
      direction: direction,
      wipeSoftnessPct: wipeSoftnessPct,
      circleSoftnessPct: circleSoftnessPct,
      blurPx: blurPx,
      gradientMode: gradientMode,
      customColorA: customColorA,
      customColorB: customColorB,
      customColorC: customColorC,
      bandWidthPct: bandWidthPct,
      layerStaggerMs: layerStaggerMs,
      layerOrder: layerOrder,
    );
  }
}

final _hex = RegExp(r'^#?[0-9A-Fa-f]{6}$');

bool isHexColor(String? value) {
  if (value == null || value.trim().isEmpty) return false;
  return _hex.hasMatch(value.trim());
}

String? normalizeHex(String? value) {
  if (!isHexColor(value)) return null;
  var v = value!.trim();
  if (!v.startsWith('#')) v = '#$v';
  return v.toUpperCase();
}

int? parseHexRgb(String value) {
  final n = normalizeHex(value);
  if (n == null) return null;
  return int.parse(n.substring(1), radix: 16);
}
