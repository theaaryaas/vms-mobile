import 'package:bitvivid_vms/layout/wall_presets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every catalog preset has unique in-bounds occupancy', () {
    final ids = <String>{};
    for (final p in wallPresetCatalog()) {
      expect(ids.add(p.id), isTrue, reason: 'duplicate id ${p.id}');
      expect(wallPresetOccupancyOk(p), isTrue, reason: 'overlap or OOB ${p.id}');
      expect(p.slotCount, p.cells.length);
      expect(p.enabled, isTrue);
    }
  });

  test('custom grid large tile does not overlap', () {
    for (final large in ['none', '2x2', '2x3', '3x2', '3x3']) {
      for (final pos in ['topLeft', 'centre', 'topRight']) {
        final p = customGrid(4, 4, large: large, position: pos);
        expect(wallPresetOccupancyOk(p), isTrue, reason: '$large $pos');
      }
    }
  });

  test('centre 1+4 has five slots', () {
    final p = findWallPreset('1+4c')!;
    expect(p.slotCount, 5);
  });

  test('1+7 is 8 slots on a 4×4 board', () {
    final p = findWallPreset('1+7')!;
    expect(p.slotCount, 8);
    expect(p.columns, 4);
    expect(p.rows, 4);
  });
}
