use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq)]
pub struct Cell {
    pub col: u16,
    pub row: u16,
    pub col_span: u16,
    pub row_span: u16,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LayoutPreset {
    pub id: &'static str,
    pub label: &'static str,
    pub category: &'static str,
    pub columns: u16,
    pub rows: u16,
    pub cells: Vec<Cell>,
    pub desktop_only: bool,
}

pub fn mobile_preset_ids() -> &'static [&'static str] {
    &["1x1", "1|1", "2x2"]
}

pub fn all_presets() -> Vec<LayoutPreset> {
    let mut out = Vec::new();
    out.push(grid("1x1", "1x1", "Single & split", 1, 1, false));
    out.push(cols("1|1", "1 | 1", "Single & split", 2, false));
    out.push(rows("1/1", "1 / 1", "Single & split", 2, false));
    out.push(cols("3x1", "3x1", "Single & split", 3, true));
    out.push(grid("3+3", "3 + 3", "Single & split", 3, 2, true));

    out.push(large_left("1+2L", "1 + 2", "One large", 1, 2, true));
    out.push(large_top("1+2T", "1 + 2", "One large", 2, true));
    out.push(large_left("1+3L", "1 + 3", "One large", 1, 3, true));
    out.push(large_top("1+3T", "1 + 3", "One large", 3, true));
    out.push(large_left("1+4L", "1 Left + 4 Right", "One large", 2, 2, true));
    out.push(large_top("1+4T", "1 + 4", "One large", 4, true));
    out.push(large_left("1+5", "1 + 5", "One large", 1, 5, true));
    out.push(surround("1+7", "1 + 7", "One large", 4, 4, true));
    out.push(large_left("1+9", "1 + 9", "One large", 3, 3, true));

    out.push(two_plus("2+3", "2 + 3", "Multiple large", 3, true));
    out.push(two_plus("2+4", "2 + 4", "Multiple large", 4, true));
    out.push(grid("2+8", "2 + 8", "Multiple large", 4, 3, true));
    out.push(two_plus("2+5", "2 + 5", "Multiple large", 5, true));
    out.push(grid("3+4", "3 + 4", "Multiple large", 4, 2, true));

    out.push(center("1+4c", "1 + 4", "Centre focus", 3, 3, true));
    out.push(center("1+6c", "1 + 6", "Centre focus", 4, 3, true));
    out.push(center("1+8c", "1 + 8", "Centre focus", 4, 4, true));
    out.push(center("1+12c", "1 + 12", "Centre focus", 5, 5, true));
    out.push(center("1+16c", "1 + 16", "Centre focus", 5, 5, true));

    for (c, r) in [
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
    ] {
        let desktop_only = c * r > 4;
        out.push(grid(
            Box::leak(format!("{c}x{r}").into_boxed_str()),
            Box::leak(format!("{c}x{r}").into_boxed_str()),
            "Grids",
            c,
            r,
            desktop_only,
        ));
    }
    out
}

pub fn custom_grid(cols: u16, rows: u16) -> LayoutPreset {
    grid("custom", "Custom", "Custom", cols.max(1).min(10), rows.max(1).min(10), true)
}

pub fn find_preset(id: &str) -> Option<LayoutPreset> {
    all_presets().into_iter().find(|p| p.id == id)
}

/// Smallest regular grid that fits `n` tiles (native wall auto-layout).
pub fn auto_fit(n: usize) -> LayoutPreset {
    let n = n.max(1);
    for (c, r) in [
        (1, 1),
        (2, 1),
        (2, 2),
        (3, 2),
        (3, 3),
        (4, 3),
        (4, 4),
        (5, 4),
        (5, 5),
        (6, 4),
        (6, 6),
        (8, 6),
        (8, 8),
        (10, 8),
        (10, 10),
    ] {
        if (c as usize) * (r as usize) >= n {
            return custom_grid(c, r);
        }
    }
    custom_grid(10, 10)
}

fn grid(id: &'static str, label: &'static str, cat: &'static str, c: u16, r: u16, desktop_only: bool) -> LayoutPreset {
    let mut cells = Vec::new();
    for row in 0..r {
        for col in 0..c {
            cells.push(Cell {
                col,
                row,
                col_span: 1,
                row_span: 1,
            });
        }
    }
    LayoutPreset {
        id,
        label,
        category: cat,
        columns: c,
        rows: r,
        cells,
        desktop_only,
    }
}

fn cols(id: &'static str, label: &'static str, cat: &'static str, n: u16, desktop_only: bool) -> LayoutPreset {
    grid(id, label, cat, n, 1, desktop_only)
}

fn rows(id: &'static str, label: &'static str, cat: &'static str, n: u16, desktop_only: bool) -> LayoutPreset {
    grid(id, label, cat, 1, n, desktop_only)
}

fn large_left(
    id: &'static str,
    label: &'static str,
    cat: &'static str,
    small_cols: u16,
    small_rows: u16,
    desktop_only: bool,
) -> LayoutPreset {
    let columns = 1 + small_cols;
    let rows = small_rows.max(2);
    let mut cells = vec![Cell {
        col: 0,
        row: 0,
        col_span: 1,
        row_span: rows,
    }];
    for row in 0..small_rows {
        for col in 0..small_cols {
            cells.push(Cell {
                col: 1 + col,
                row,
                col_span: 1,
                row_span: 1,
            });
        }
    }
    LayoutPreset {
        id,
        label,
        category: cat,
        columns,
        rows,
        cells,
        desktop_only,
    }
}

fn large_top(id: &'static str, label: &'static str, cat: &'static str, n: u16, desktop_only: bool) -> LayoutPreset {
    let mut cells = vec![Cell {
        col: 0,
        row: 0,
        col_span: n.max(1),
        row_span: 1,
    }];
    for col in 0..n {
        cells.push(Cell {
            col,
            row: 1,
            col_span: 1,
            row_span: 1,
        });
    }
    LayoutPreset {
        id,
        label,
        category: cat,
        columns: n.max(1),
        rows: 2,
        cells,
        desktop_only,
    }
}

fn two_plus(id: &'static str, label: &'static str, cat: &'static str, extra: u16, desktop_only: bool) -> LayoutPreset {
    grid(id, label, cat, extra.min(4).max(2), 2, desktop_only)
}

fn surround(id: &'static str, label: &'static str, cat: &'static str, c: u16, r: u16, desktop_only: bool) -> LayoutPreset {
    grid(id, label, cat, c, r, desktop_only)
}

fn center(id: &'static str, label: &'static str, cat: &'static str, c: u16, r: u16, desktop_only: bool) -> LayoutPreset {
    let mut cells = grid(id, label, cat, c, r, desktop_only);
    if c >= 3 && r >= 3 {
        cells.cells.retain(|cell| {
            !(cell.col == 0 && cell.row == 0)
                && !(cell.col == c - 1 && cell.row == 0)
                && !(cell.col == 0 && cell.row == r - 1)
                && !(cell.col == c - 1 && cell.row == r - 1)
        });
        cells.cells.insert(
            0,
            Cell {
                col: 1,
                row: 1,
                col_span: c.saturating_sub(2).max(1),
                row_span: r.saturating_sub(2).max(1),
            },
        );
    }
    cells
}

#[derive(Debug, Clone, Copy)]
pub enum Aspect {
    Fill,
    Ratio(f32),
}

impl Aspect {
    pub fn from_id(id: &str) -> Self {
        match id {
            "16:9" => Aspect::Ratio(16.0 / 9.0),
            "4:3" => Aspect::Ratio(4.0 / 3.0),
            "1:1" => Aspect::Ratio(1.0),
            "9:16" => Aspect::Ratio(9.0 / 16.0),
            _ => Aspect::Fill,
        }
    }
}

pub fn source_for_tile(tile_count: usize, prefer_main: bool) -> &'static str {
    if prefer_main && tile_count <= 9 {
        "main"
    } else {
        "sub"
    }
}
