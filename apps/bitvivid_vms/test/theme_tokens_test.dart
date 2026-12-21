import 'dart:io';

import 'package:bitvivid_vms/theme.dart';
import 'package:bitvivid_vms/theme_tokens.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every colour theme defines every token in light and dark', () {
    for (final spec in kAccentThemes) {
      for (final dark in [false, true]) {
        final t = ThemeTokens.resolve(dark: dark, themeId: spec.id);
        expect(t.themeId, spec.id);
        expect(t.dark, dark);
        expect(t.background, isNot(t.surface));
        expect(t.accent, spec.color(dark));
        expect(t.textPrimary, isNot(t.background));
        expect(t.success, isNot(t.danger));
      }
    }
  });

  test('WCAG contrast pairs pass for all 10 themes', () {
    const textMin = 4.5;
    const uiMin = 3.0;
    for (final spec in kAccentThemes) {
      for (final dark in [false, true]) {
        final t = ThemeTokens.resolve(dark: dark, themeId: spec.id);
        final tag = '${spec.name} ${dark ? 'dark' : 'light'}';
        expect(wcagContrast(t.textPrimary, t.background), greaterThanOrEqualTo(textMin), reason: '$tag TextPrimary/Background');
        expect(wcagContrast(t.textPrimary, t.surface), greaterThanOrEqualTo(textMin), reason: '$tag TextPrimary/Surface');
        expect(wcagContrast(t.textPrimary, t.surfaceAlt), greaterThanOrEqualTo(textMin), reason: '$tag TextPrimary/SurfaceAlt');
        expect(wcagContrast(t.textSecondary, t.surface), greaterThanOrEqualTo(textMin), reason: '$tag TextSecondary/Surface');
        expect(wcagContrast(t.onAccent, t.accent), greaterThanOrEqualTo(textMin), reason: '$tag OnAccent/Accent');
        expect(wcagContrast(t.onSelectedFill, t.selectedFill), greaterThanOrEqualTo(textMin), reason: '$tag OnSelected/SelectedFill');
        expect(t.selectedFill, isNot(t.surfaceAlt), reason: '$tag selected fill vs surfaceAlt');
        expect(wcagContrast(t.accent, t.surface), greaterThanOrEqualTo(uiMin), reason: '$tag Accent/Surface');
        expect(wcagContrast(t.border, t.surface), greaterThanOrEqualTo(uiMin), reason: '$tag Border/Surface');
        expect(wcagContrast(t.focusRing, t.surface), greaterThanOrEqualTo(uiMin), reason: '$tag FocusRing/Surface');
        for (final status in [t.success, t.warning, t.danger, t.info, t.neutral]) {
          final fill = t.badgeFill(status);
          expect(wcagContrast(status, fill), greaterThanOrEqualTo(textMin), reason: '$tag status badge');
        }
      }
    }
  });

  test('hard-coded Color(0x…) literals stay inside token dictionaries', () {
    final root = Directory('lib');
    expect(root.existsSync(), isTrue);
    final hits = <String>[];
    for (final file in root.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final rel = file.path.replaceAll('\\', '/');
      if (rel.endsWith('theme_tokens.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.contains('Color(0x') && !line.trimLeft().startsWith('//')) {
          hits.add('$rel:${i + 1}: ${line.trim()}');
        }
      }
    }
    expect(hits, isEmpty, reason: 'Hard-coded colours:\n${hits.join('\n')}');
  });

  test('toggle layers stay distinct from the sidebar', () {
    for (final dark in [false, true]) {
      Midnight.apply(darkMode: dark, themeId: 0);
      final tag = dark ? 'dark' : 'light';
      expect(Midnight.lowest, isNot(Midnight.side), reason: '$tag lowest vs side');
      expect(Midnight.cardHigh, isNot(Midnight.side), reason: '$tag cardHigh vs side');
      expect(Midnight.cardHigh, isNot(Midnight.lowest), reason: '$tag cardHigh vs lowest');
      expect(Midnight.primaryContainer, isNot(Midnight.side), reason: '$tag selected vs side');
      expect(Midnight.primaryContainer, isNot(Midnight.lowest), reason: '$tag selected vs lowest');
      expect(Midnight.card, isNot(Midnight.side), reason: '$tag card vs side');
    }
  });
}
