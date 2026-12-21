/// Live-wall geometry. Slot count is [WallPreset.cells].length, not always cols×rows.
class WallCell {
  const WallCell({
    required this.col,
    required this.row,
    this.colSpan = 1,
    this.rowSpan = 1,
  });

  final int col;
  final int row;
  final int colSpan;
  final int rowSpan;

  bool get isLarge => colSpan > 1 || rowSpan > 1;
}

class WallPreset {
  const WallPreset({
    required this.id,
    required this.label,
    required this.category,
    required this.columns,
    required this.rows,
    required this.cells,
  });

  final String id;
  final String label;
  final String category;
  final int columns;
  final int rows;
  final List<WallCell> cells;

  int get slotCount => cells.length;
  bool get enabled => slotCount >= 1 && slotCount <= 100;

  static const catSplit = 'Single & Split';
  static const catOneLarge = 'One Large';
  static const catMulti = 'Multiple Large';
  static const catCentre = 'Centre Focus';
  static const catGrids = 'Standard Grids';
  static const catCustom = 'Custom Grid';
}

WallPreset uniformGrid(String id, String label, String category, int cols, int rows) {
  final cells = <WallCell>[
    for (var row = 0; row < rows; row++)
      for (var col = 0; col < cols; col++) WallCell(col: col, row: row),
  ];
  return WallPreset(id: id, label: label, category: category, columns: cols, rows: rows, cells: cells);
}

WallPreset _largeLeft(String id, String label, int smallCols, int smallRows) {
  final columns = 1 + smallCols;
  final rows = smallRows < 2 ? 2 : smallRows;
  return WallPreset(
    id: id,
    label: label,
    category: WallPreset.catOneLarge,
    columns: columns,
    rows: rows,
    cells: [
      WallCell(col: 0, row: 0, colSpan: 1, rowSpan: rows),
      for (var row = 0; row < smallRows; row++)
        for (var col = 0; col < smallCols; col++) WallCell(col: 1 + col, row: row),
    ],
  );
}

WallPreset _largeTop(String id, String label, int n) {
  final cols = n < 1 ? 1 : n;
  return WallPreset(
    id: id,
    label: label,
    category: WallPreset.catOneLarge,
    columns: cols,
    rows: 2,
    cells: [
      WallCell(col: 0, row: 0, colSpan: cols, rowSpan: 1),
      for (var col = 0; col < cols; col++) WallCell(col: col, row: 1),
    ],
  );
}

/// 4×4 with a 3×3 large tile (1 + 7).
WallPreset _onePlusSeven() {
  return WallPreset(
    id: '1+7',
    label: '1 + 7',
    category: WallPreset.catOneLarge,
    columns: 4,
    rows: 4,
    cells: [
      const WallCell(col: 0, row: 0, colSpan: 3, rowSpan: 3),
      for (var row = 0; row < 3; row++) WallCell(col: 3, row: row),
      for (var col = 0; col < 4; col++) WallCell(col: col, row: 3),
    ],
  );
}

WallPreset _twoPlusThree() {
  return const WallPreset(
    id: '2+3',
    label: '2 + 3',
    category: WallPreset.catMulti,
    columns: 3,
    rows: 2,
    cells: [
      WallCell(col: 0, row: 0, colSpan: 2, rowSpan: 1),
      WallCell(col: 2, row: 0),
      WallCell(col: 0, row: 1),
      WallCell(col: 1, row: 1),
      WallCell(col: 2, row: 1),
    ],
  );
}

WallPreset _twoPlusFour() {
  return const WallPreset(
    id: '2+4',
    label: '2 + 4',
    category: WallPreset.catMulti,
    columns: 4,
    rows: 3,
    cells: [
      WallCell(col: 0, row: 0, colSpan: 2, rowSpan: 2),
      WallCell(col: 2, row: 0, colSpan: 2, rowSpan: 2),
      WallCell(col: 0, row: 2),
      WallCell(col: 1, row: 2),
      WallCell(col: 2, row: 2),
      WallCell(col: 3, row: 2),
    ],
  );
}

WallPreset _twoPlusFive() {
  return const WallPreset(
    id: '2+5',
    label: '2 + 5',
    category: WallPreset.catMulti,
    columns: 5,
    rows: 3,
    cells: [
      WallCell(col: 0, row: 0, colSpan: 2, rowSpan: 2),
      WallCell(col: 3, row: 0, colSpan: 2, rowSpan: 2),
      WallCell(col: 0, row: 2),
      WallCell(col: 1, row: 2),
      WallCell(col: 2, row: 2),
      WallCell(col: 3, row: 2),
      WallCell(col: 4, row: 2),
    ],
  );
}

WallPreset _twoPlusEight() {
  return WallPreset(
    id: '2+8',
    label: '2 + 8',
    category: WallPreset.catMulti,
    columns: 4,
    rows: 3,
    cells: [
      const WallCell(col: 0, row: 0, colSpan: 2, rowSpan: 1),
      const WallCell(col: 2, row: 0, colSpan: 2, rowSpan: 1),
      for (var row = 1; row < 3; row++)
        for (var col = 0; col < 4; col++) WallCell(col: col, row: row),
    ],
  );
}

WallPreset _threePlusFour() {
  return const WallPreset(
    id: '3+4',
    label: '3 + 4',
    category: WallPreset.catMulti,
    columns: 4,
    rows: 2,
    cells: [
      WallCell(col: 0, row: 0, colSpan: 2, rowSpan: 1),
      WallCell(col: 2, row: 0),
      WallCell(col: 3, row: 0),
      WallCell(col: 0, row: 1),
      WallCell(col: 1, row: 1),
      WallCell(col: 2, row: 1),
      WallCell(col: 3, row: 1),
    ],
  );
}

/// Inner large tile; 1×1 on the border. [keepCorners] false drops the four outer corners.
WallPreset _centre(String id, String label, int cols, int rows, {required bool keepCorners}) {
  final innerW = (cols - 2).clamp(1, cols);
  final innerH = (rows - 2).clamp(1, rows);
  final cells = <WallCell>[
    WallCell(col: 1, row: 1, colSpan: innerW, rowSpan: innerH),
  ];
  for (var row = 0; row < rows; row++) {
    for (var col = 0; col < cols; col++) {
      final onBorder = row == 0 || row == rows - 1 || col == 0 || col == cols - 1;
      if (!onBorder) continue;
      final corner = (row == 0 || row == rows - 1) && (col == 0 || col == cols - 1);
      if (!keepCorners && corner) continue;
      cells.add(WallCell(col: col, row: row));
    }
  }
  return WallPreset(
    id: id,
    label: label,
    category: WallPreset.catCentre,
    columns: cols,
    rows: rows,
    cells: cells,
  );
}

List<WallPreset>? _catalog;

List<WallPreset> wallPresetCatalog() {
  return _catalog ??= [
    uniformGrid('1x1', '1×1', WallPreset.catSplit, 1, 1),
    uniformGrid('1|1', '1 | 1', WallPreset.catSplit, 2, 1),
    uniformGrid('1/1', '1 / 1', WallPreset.catSplit, 1, 2),
    uniformGrid('3x1', '3×1', WallPreset.catSplit, 3, 1),
    uniformGrid('3+3', '3 + 3', WallPreset.catSplit, 3, 2),
    _largeLeft('1+2L', '1 + 2', 1, 2),
    _largeTop('1+2T', '1 + 2', 2),
    _largeLeft('1+3L', '1 + 3', 1, 3),
    _largeTop('1+3T', '1 + 3', 3),
    _largeLeft('1+4L', '1 Left + 4 Right', 2, 2),
    _largeTop('1+4T', '1 + 4', 4),
    _largeLeft('1+5', '1 + 5', 1, 5),
    _onePlusSeven(),
    _largeLeft('1+9', '1 + 9', 3, 3),
    _twoPlusThree(),
    _twoPlusFour(),
    _twoPlusEight(),
    _twoPlusFive(),
    _threePlusFour(),
    _centre('1+4c', '1 + 4', 3, 3, keepCorners: false),
    _centre('1+6c', '1 + 6', 4, 3, keepCorners: false),
    _centre('1+8c', '1 + 8', 4, 4, keepCorners: false),
    _centre('1+12c', '1 + 12', 5, 5, keepCorners: false),
    _centre('1+16c', '1 + 16', 5, 5, keepCorners: true),
    for (final e in const [
      (2, 2),
      (3, 3),
      (4, 3),
      (5, 3),
      (4, 4),
      (5, 4),
      (6, 4),
      (5, 5),
      (6, 6),
      (7, 7),
      (8, 8),
      (9, 9),
      (10, 10),
    ])
      uniformGrid('${e.$1}x${e.$2}', '${e.$1}×${e.$2}', WallPreset.catGrids, e.$1, e.$2),
  ];
}

const kCustomLargeOptions = <(String id, String label, int w, int h)>[
  ('none', 'None', 0, 0),
  ('2x2', '2×2', 2, 2),
  ('2x3', '2×3', 2, 3),
  ('3x2', '3×2', 3, 2),
  ('3x3', '3×3', 3, 3),
];

const kCustomPositions = <(String id, String label)>[
  ('topLeft', 'Top Left'),
  ('centre', 'Centre'),
  ('topRight', 'Top Right'),
];

bool largeFits(int cols, int rows, int w, int h) => w >= 1 && h >= 1 && w <= cols && h <= rows && w * h < cols * rows;

WallPreset customGrid(
  int cols,
  int rows, {
  String large = 'none',
  String position = 'topLeft',
}) {
  cols = cols.clamp(1, 10);
  rows = rows.clamp(1, 10);
  var lw = 0;
  var lh = 0;
  for (final o in kCustomLargeOptions) {
    if (o.$1 == large) {
      lw = o.$3;
      lh = o.$4;
    }
  }
  if (!largeFits(cols, rows, lw, lh)) {
    return uniformGrid('custom', '$cols×$rows', WallPreset.catCustom, cols, rows);
  }
  var lc = 0;
  var lr = 0;
  switch (position) {
    case 'topRight':
      lc = cols - lw;
      lr = 0;
    case 'centre':
      lc = ((cols - lw) / 2).floor();
      lr = ((rows - lh) / 2).floor();
    default:
      lc = 0;
      lr = 0;
  }
  final occupied = <String>{};
  for (var r = 0; r < lh; r++) {
    for (var c = 0; c < lw; c++) {
      occupied.add('${lc + c},${lr + r}');
    }
  }
  final cells = <WallCell>[
    WallCell(col: lc, row: lr, colSpan: lw, rowSpan: lh),
    for (var row = 0; row < rows; row++)
      for (var col = 0; col < cols; col++)
        if (!occupied.contains('$col,$row')) WallCell(col: col, row: row),
  ];
  return WallPreset(
    id: 'custom',
    label: '$cols×$rows',
    category: WallPreset.catCustom,
    columns: cols,
    rows: rows,
    cells: cells,
  );
}

WallPreset? findWallPreset(String id) {
  for (final p in wallPresetCatalog()) {
    if (p.id == id) return p;
  }
  return null;
}

WallPreset defaultWallPreset() => findWallPreset('2x2')!;

/// True when every unit square is covered by at most one cell and stays in-bounds.
bool wallPresetOccupancyOk(WallPreset p) {
  final used = <String>{};
  for (final cell in p.cells) {
    if (cell.colSpan < 1 || cell.rowSpan < 1) return false;
    for (var r = 0; r < cell.rowSpan; r++) {
      for (var c = 0; c < cell.colSpan; c++) {
        final col = cell.col + c;
        final row = cell.row + r;
        if (col < 0 || row < 0 || col >= p.columns || row >= p.rows) return false;
        final key = '$col,$row';
        if (!used.add(key)) return false;
      }
    }
  }
  return p.cells.length == p.slotCount;
}
