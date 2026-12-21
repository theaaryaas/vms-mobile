#![recursion_limit = "256"]

use anyhow::Result;
use chrono::{Local, TimeZone, Utc};
use slint::{ModelRc, VecModel};
use std::collections::HashMap;
use std::sync::{Arc, Mutex};
use std::time::Duration;
use vms_api::{Camera, VmsClient};
use vms_auth::{ensure_fresh, login_password, refresh, SiteSession};
use vms_layout::{all_presets, auto_fit, custom_grid, find_preset, source_for_tile, LayoutPreset};
use vms_player::{grab_frame, PlayRequest, StreamKind};
use vms_sites::{load_password, load_tokens, save_password, save_tokens, SiteConfig, SiteStore};

slint::include_modules!();

#[derive(Clone)]
struct Connected {
    site: SiteConfig,
    session: SiteSession,
    cameras: Vec<Camera>,
}

#[derive(Clone)]
struct TileState {
    camera_id: Option<i64>,
    site_id: Option<String>,
    source: String,
    mode: String,
}

struct AppInner {
    http: reqwest::Client,
    store: SiteStore,
    connected: HashMap<String, Connected>,
    tiles: Vec<TileState>,
    layout: LayoutPreset,
    selected_tile: usize,
    saved_views: Vec<vms_api::CameraView>,
    tree_rows: Vec<TreeRow>,
    tree_page: usize,
    view_page: usize,
}

pub fn run() -> Result<()> {
    let ui = AppWindow::new()?;
    let rt = tokio::runtime::Runtime::new()?;
    let inner = Arc::new(Mutex::new(AppInner {
        http: vms_api::http_client(),
        store: SiteStore::load().unwrap_or_default(),
        connected: HashMap::new(),
        tiles: vec![TileState::empty(), TileState::empty(), TileState::empty(), TileState::empty()],
        layout: custom_grid(2, 2),
        selected_tile: 0,
        saved_views: vec![],
        tree_rows: vec![],
        tree_page: 0,
        view_page: 0,
    }));

    populate_layouts(&ui);
    refresh_sites_model(&ui, &inner);
    prefill_wizard(&ui, &inner);
    ui.window().set_size(slint::LogicalSize::new(1600., 920.));
    ui.set_is_mobile(cfg!(target_os = "android") || cfg!(target_os = "ios"));
    push_tiles(&ui, &inner);
    ui.set_show_wizard(true);
    ui.set_status_text("Sign in, or wait while saved sites reconnect…".into());
    {
        let inner_r = inner.clone();
        let ui_r = ui.as_weak();
        let rt_h = rt.handle().clone();
        slint::Timer::single_shot(Duration::from_millis(80), move || {
            rt_h.spawn(async move {
                restore_sessions(&inner_r).await;
                let connected = inner_r.lock().unwrap().connected.len();
                if connected == 0 {
                    let _ = slint::invoke_from_event_loop(move || {
                        if let Some(ui) = ui_r.upgrade() {
                            ui.set_show_wizard(true);
                            ui.set_status_text("Sign in to load cameras. Probe config first if Keycloak is empty.".into());
                        }
                    });
                } else {
                    let _ = slint::invoke_from_event_loop({
                        let ui_r = ui_r.clone();
                        move || {
                            if let Some(ui) = ui_r.upgrade() {
                                ui.set_show_wizard(false);
                                ui.set_status_text("Reconnected. Loading cameras…".into());
                            }
                        }
                    });
                    let _ = load_trees(inner_r, ui_r).await;
                }
            });
        });
    }

    {
        let ui_h = ui.as_weak();
        let inner = inner.clone();
        let rt_h = rt.handle().clone();
        ui.on_probe_api(move || {
            let ui_weak = ui_h.clone();
            let ui = ui_weak.unwrap();
            let api = ui.get_wizard_api().to_string();
            let http = inner.lock().unwrap().http.clone();
            ui.set_status_text("Probing /api/config/ …".into());
            rt_h.spawn(async move {
                let ui_h = ui_weak;
                match VmsClient::bootstrap(&http, &api).await {
                    Ok(cfg) => {
                        let _ = slint::invoke_from_event_loop(move || {
                            let ui = ui_h.unwrap();
                            if let Some(v) = cfg.keycloak_base_url {
                                ui.set_wizard_keycloak(v.into());
                            }
                            if let Some(v) = cfg.keycloak_realm {
                                ui.set_wizard_realm(v.into());
                            }
                            if let Some(v) = cfg.fe_client_id {
                                ui.set_wizard_client(v.into());
                            }
                            ui.set_status_text("Keycloak fields filled. You can still edit them.".into());
                        });
                    }
                    Err(e) => {
                        let msg = format!("Could not probe API: {e}");
                        let _ = slint::invoke_from_event_loop(move || {
                            ui_h.unwrap().set_status_text(msg.into());
                        });
                    }
                }
            });
        });
    }

    {
        let ui_h = ui.as_weak();
        let inner = inner.clone();
        let rt_h = rt.handle().clone();
        ui.on_login(move || {
            let ui = ui_h.unwrap();
            let site = SiteConfig {
                id: String::new(),
                name: ui.get_wizard_name().to_string(),
                api_base: ui.get_wizard_api().to_string(),
                keycloak_url: ui.get_wizard_keycloak().to_string(),
                realm: ui.get_wizard_realm().to_string(),
                client_id: ui.get_wizard_client().to_string(),
                client_secret: {
                    let s = ui.get_wizard_secret().to_string();
                    if s.is_empty() {
                        None
                    } else {
                        Some(s)
                    }
                },
                last_username: Some(ui.get_wizard_user().to_string()),
            };
            let user = ui.get_wizard_user().to_string();
            let pass = ui.get_wizard_pass().to_string();
            ui.set_status_text("Signing in…".into());
            let inner = inner.clone();
            let ui_h = ui_h.clone();
            rt_h.spawn(async move {
                let http = inner.lock().unwrap().http.clone();
                let mut site = site;
                if site.keycloak_url.trim().is_empty() {
                    if let Ok(cfg) = VmsClient::bootstrap(&http, &site.api_base).await {
                        if let Some(v) = cfg.keycloak_base_url {
                            site.keycloak_url = v;
                        }
                        if let Some(v) = cfg.keycloak_realm {
                            site.realm = v;
                        }
                        if site.client_id.trim().is_empty() {
                            if let Some(v) = cfg.fe_client_id {
                                site.client_id = v;
                            }
                        }
                    }
                }
                if site.client_id == "vmsfe" {
                    site.client_secret = None;
                }
                match login_password(&http, &site, &user, &pass).await {
                    Ok(session) => {
                        if let Ok(mut g) = inner.lock() {
                            site = g.store.upsert(site);
                            if let Some(ref tok) = session.refresh_token {
                                let _ = save_tokens(&site.id, tok);
                            }
                            let _ = save_password(&site.id, &user, &pass);
                            g.connected.insert(
                                site.id.clone(),
                                Connected {
                                    site: site.clone(),
                                    session: session.clone(),
                                    cameras: vec![],
                                },
                            );
                            let _ = g.store.save();
                        }
                        let _ = slint::invoke_from_event_loop({
                            let ui_h = ui_h.clone();
                            let name = user.clone();
                            move || {
                                let ui = ui_h.unwrap();
                                ui.set_show_wizard(false);
                                ui.set_user_name(name.into());
                                ui.set_status_text("Signed in.".into());
                            }
                        });
                        let _ = load_trees(inner.clone(), ui_h.clone()).await;
                    }
                    Err(e) => {
                        tracing::error!("login failed: {e}");
                        let msg = format!("Sign-in failed: {e}");
                        let _ = slint::invoke_from_event_loop(move || {
                            ui_h.unwrap().set_status_text(msg.into());
                        });
                    }
                }
            });
        });
    }

    {
        let ui_h = ui.as_weak();
        let inner = inner.clone();
        ui.on_logout_all(move || {
            if let Ok(mut g) = inner.lock() {
                g.connected.clear();
            }
            let ui = ui_h.unwrap();
            ui.set_show_wizard(true);
            ui.set_cameras(ModelRc::new(VecModel::from(vec![])));
            ui.set_alerts(ModelRc::new(VecModel::from(vec![])));
            ui.set_status_text("Signed out.".into());
        });
    }

    {
        let ui_h = ui.as_weak();
        let inner = inner.clone();
        let rt_h = rt.handle().clone();
        ui.on_refresh_tree(move || {
            let inner = inner.clone();
            let ui_h = ui_h.clone();
            rt_h.spawn(async move {
                let _ = load_trees(inner, ui_h).await;
            });
        });
    }

    {
        let ui_h = ui.as_weak();
        let inner = inner.clone();
        ui.on_assign_camera(move |tile, camera_id| {
            drop_or_grow(&inner, tile, camera_id as i64);
            let ui = ui_h.unwrap();
            push_tiles(&ui, &inner);
            let g = inner.lock().unwrap();
            if let Some(c) = selected_camera(&g) {
                ui.set_selected_camera(c.camera_name.clone().into());
                ui.set_selected_camera_id(c.id as i32);
                ui.set_selected_group_id(c.group.unwrap_or(0) as i32);
                ui.set_selected_is_ptz(c.isptz.unwrap_or(false));
            }
        });
    }

    {
        let ui_h = ui.as_weak();
        let inner = inner.clone();
        ui.on_clear_grid(move || {
            if let Ok(mut g) = inner.lock() {
                for t in &mut g.tiles {
                    *t = TileState::empty();
                }
            }
            push_tiles(&ui_h.unwrap(), &inner);
        });
    }

    {
        let ui_h = ui.as_weak();
        let inner = inner.clone();
        ui.on_all_live(move || {
            fill_all_live(&inner);
            push_tiles(&ui_h.unwrap(), &inner);
        });
    }

    {
        let ui_h = ui.as_weak();
        let inner = inner.clone();
        ui.on_set_layout(move |id| {
            apply_layout(&inner, &id);
            let ui = ui_h.unwrap();
            ui.set_layout_id(id.clone());
            ui.set_layout_label(inner.lock().unwrap().layout.label.into());
            push_tiles(&ui, &inner);
        });
    }

    {
        let ui_h = ui.as_weak();
        let inner = inner.clone();
        ui.on_apply_custom_grid(move || {
            let ui = ui_h.unwrap();
            let cols = ui.get_custom_cols().max(1).min(10) as u16;
            let rows = ui.get_custom_rows().max(1).min(10) as u16;
            if let Ok(mut g) = inner.lock() {
                g.layout = custom_grid(cols, rows);
                resize_tiles(&mut g);
            }
            ui.set_layout_label(format!("{cols}x{rows}").into());
            push_tiles(&ui, &inner);
        });
    }

    {
        let ui_h = ui.as_weak();
        let inner = inner.clone();
        ui.on_select_tile(move |idx| {
            if let Ok(mut g) = inner.lock() {
                g.selected_tile = idx.max(0) as usize;
                let cam = selected_camera(&g);
                drop(g);
                let ui = ui_h.unwrap();
                if let Some(c) = cam {
                    ui.set_selected_camera(c.camera_name.clone().into());
                    ui.set_selected_camera_id(c.id as i32);
                    ui.set_selected_group_id(c.group.unwrap_or(0) as i32);
                    ui.set_selected_is_ptz(c.isptz.unwrap_or(false));
                }
            }
        });
    }

    {
        let inner = inner.clone();
        let rt_h = rt.handle().clone();
        let ui_h = ui.as_weak();
        ui.on_ptz(move |action| {
            let (site_id, cam_id, http) = {
                let g = inner.lock().unwrap();
                let cam = selected_camera(&g);
                let Some(c) = cam else { return };
                let site_id = g
                    .tiles
                    .get(g.selected_tile)
                    .and_then(|t| t.site_id.clone())
                    .or_else(|| g.connected.keys().next().cloned());
                (site_id, c.id, g.http.clone())
            };
            let Some(site_id) = site_id else { return };
            let inner = inner.clone();
            let action = action.to_string();
            let ui_h = ui_h.clone();
            rt_h.spawn(async move {
                let (client, mut session, site) = {
                    let mut g = inner.lock().unwrap();
                    let Some(conn) = g.connected.get_mut(&site_id) else { return };
                    (
                        VmsClient::new(http.clone(), conn.site.clone()),
                        conn.session.clone(),
                        conn.site.clone(),
                    )
                };
                let _ = ensure_fresh(&http, &site, &mut session).await;
                if let Ok(mut g) = inner.lock() {
                    if let Some(c) = g.connected.get_mut(&site_id) {
                        c.session = session.clone();
                    }
                }
                let res = client.ptz(&session, cam_id, &action, 0.4).await;
                let msg = match res {
                    Ok(()) => format!("PTZ {action}"),
                    Err(e) => format!("PTZ failed: {e}"),
                };
                let _ = slint::invoke_from_event_loop(move || {
                    ui_h.unwrap().set_status_text(msg.into());
                });
            });
        });
    }

    {
        let inner = inner.clone();
        let rt_h = rt.handle().clone();
        let ui_h = ui.as_weak();
        ui.on_save_view(move || {
            let ui = ui_h.unwrap();
            let name = ui.get_save_view_name().to_string();
            let username = ui.get_user_name().to_string();
            let (http, site, session, cameras) = {
                let g = inner.lock().unwrap();
                let Some((_, conn)) = g.connected.iter().next() else { return };
                let cams: Vec<_> = g
                    .tiles
                    .iter()
                    .filter_map(|t| t.camera_id)
                    .collect();
                (
                    g.http.clone(),
                    conn.site.clone(),
                    conn.session.clone(),
                    cams,
                )
            };
            let inner = inner.clone();
            let ui_h = ui_h.clone();
            rt_h.spawn(async move {
                let client = VmsClient::new(http.clone(), site.clone());
                let mut session = session;
                let _ = ensure_fresh(&http, &site, &mut session).await;
                let body = serde_json::json!(cameras);
                let res = client.save_view(&session, &name, body, &username).await;
                let msg = match res {
                    Ok(()) => "View saved.".to_string(),
                    Err(e) => format!("Save view failed: {e}"),
                };
                let ui_status = ui_h.clone();
                let _ = slint::invoke_from_event_loop(move || {
                    ui_status.unwrap().set_status_text(msg.into());
                });
                let _ = load_trees(inner, ui_h).await;
            });
        });
    }

    {
        let ui_h = ui.as_weak();
        let inner = inner.clone();
        ui.on_load_view(move |id| {
            apply_saved_view(&inner, id as i64);
            let ui = ui_h.unwrap();
            push_tiles(&ui, &inner);
            push_sidebar(&ui, &inner);
        });
    }

    {
        let inner = inner.clone();
        ui.on_set_source(move |idx, source| {
            if let Ok(mut g) = inner.lock() {
                if let Some(t) = g.tiles.get_mut(idx as usize) {
                    t.source = source.to_string();
                }
            }
        });
    }

    {
        let ui_h = ui.as_weak();
        ui.on_open_playback(move |name, _id, _gid| {
            let ui = ui_h.unwrap();
            ui.set_playback_camera(name);
            ui.set_page(1);
        });
    }

    {
        let inner = inner.clone();
        let rt_h = rt.handle().clone();
        let ui_h = ui.as_weak();
        ui.on_load_playback(move || {
            let ui = ui_h.unwrap();
            let cam = ui.get_playback_camera().to_string();
            let day = ui.get_playback_day().to_string();
            let inner = inner.clone();
            let ui_h = ui_h.clone();
            rt_h.spawn(async move {
                let msg = match playback_url(&inner, &cam, &day) {
                    Some(url) => format!("Playback URL ready (mpv/ffmpeg): {url}"),
                    None => "Select a live camera first, then open playback.".into(),
                };
                let _ = slint::invoke_from_event_loop(move || {
                    ui_h.unwrap().set_status_text(msg.into());
                });
            });
        });
    }

    {
        let inner = inner.clone();
        let rt_h = rt.handle().clone();
        let ui_h = ui.as_weak();
        ui.on_mark_alerts_read(move || {
            let inner = inner.clone();
            let ui_h = ui_h.clone();
            rt_h.spawn(async move {
                let jobs: Vec<_> = {
                    let g = inner.lock().unwrap();
                    g.connected
                        .values()
                        .map(|c| (g.http.clone(), c.site.clone(), c.session.clone()))
                        .collect()
                };
                for (http, site, mut session) in jobs {
                    let _ = ensure_fresh(&http, &site, &mut session).await;
                    let client = VmsClient::new(http, site);
                    let _ = client.mark_all_read(&session).await;
                }
                let _ = load_trees(inner, ui_h).await;
            });
        });
    }

    {
        let inner = inner.clone();
        let rt_h = rt.handle().clone();
        let ui_h = ui.as_weak();
        ui.on_refresh_alerts(move || {
            let inner = inner.clone();
            let ui_h = ui_h.clone();
            rt_h.spawn(async move {
                let _ = load_trees(inner, ui_h).await;
            });
        });
    }

    {
        let ui_h = ui.as_weak();
        ui.on_focus_site(move |id| {
            ui_h.unwrap().set_selected_site_id(id);
        });
    }

    {
        let inner = inner.clone();
        let ui_h = ui.as_weak();
        ui.on_auto_layout(move || {
            let n = {
                let g = inner.lock().unwrap();
                g.tiles.iter().filter(|t| t.camera_id.is_some()).count().max(1)
            };
            if let Ok(mut g) = inner.lock() {
                g.layout = auto_fit(n);
                resize_tiles(&mut g);
            }
            push_tiles(&ui_h.unwrap(), &inner);
        });
    }

    {
        let inner = inner.clone();
        let ui_h = ui.as_weak();
        ui.on_set_tile_mode(move |idx, mode| {
            if let Ok(mut g) = inner.lock() {
                if let Some(t) = g.tiles.get_mut(idx as usize) {
                    t.mode = mode.to_string();
                }
            }
            push_tiles(&ui_h.unwrap(), &inner);
        });
    }

    {
        let inner = inner.clone();
        let ui_h = ui.as_weak();
        ui.on_tree_page_delta(move |d| {
            if let Ok(mut g) = inner.lock() {
                let pages = (g.tree_rows.len() / 16).saturating_add(1);
                let next = g.tree_page as i32 + d;
                g.tree_page = next.clamp(0, pages.saturating_sub(1) as i32) as usize;
            }
            push_sidebar(&ui_h.unwrap(), &inner);
        });
    }

    {
        let inner = inner.clone();
        let ui_h = ui.as_weak();
        ui.on_views_page_delta(move |d| {
            if let Ok(mut g) = inner.lock() {
                let pages = (g.saved_views.len() / 6).saturating_add(1);
                let next = g.view_page as i32 + d;
                g.view_page = next.clamp(0, pages.saturating_sub(1) as i32) as usize;
            }
            push_sidebar(&ui_h.unwrap(), &inner);
        });
    }

    {
        let inner = inner.clone();
        let rt_h = rt.handle().clone();
        ui.on_snapshot(move |idx| {
            let req = play_request_for(&inner, idx as usize);
            let http = inner.lock().unwrap().http.clone();
            rt_h.spawn(async move {
                if let Some(req) = req {
                    let _ = grab_frame(&http, &req).await;
                }
            });
        });
    }

    let poll_inner = inner.clone();
    let poll_ui = ui.as_weak();
    let poll_rt = rt.handle().clone();
    std::thread::spawn(move || loop {
        std::thread::sleep(Duration::from_secs(90));
        let inner = poll_inner.clone();
        let ui_h = poll_ui.clone();
        poll_rt.spawn(async move {
            let _ = load_trees(inner, ui_h).await;
        });
    });

    ui.run()?;
    Ok(())
}

impl TileState {
    fn empty() -> Self {
        Self {
            camera_id: None,
            site_id: None,
            source: "main".into(),
            mode: "live".into(),
        }
    }
}

fn populate_layouts(ui: &AppWindow) {
    let mobile = cfg!(target_os = "android") || cfg!(target_os = "ios");
    let rows: Vec<LayoutRow> = all_presets()
        .into_iter()
        .filter(|p| !mobile || !p.desktop_only)
        .map(|p| LayoutRow {
            id: p.id.into(),
            label: p.label.into(),
            category: p.category.into(),
        })
        .collect();
    ui.set_layouts(ModelRc::new(VecModel::from(rows)));
}

fn refresh_sites_model(ui: &AppWindow, inner: &Arc<Mutex<AppInner>>) {
    let g = inner.lock().unwrap();
    let rows: Vec<SiteRow> = g
        .store
        .sites
        .iter()
        .map(|s| SiteRow {
            id: s.id.clone().into(),
            name: s.name.clone().into(),
            api_url: s.api_base.clone().into(),
            connected: g.connected.contains_key(&s.id),
            username: s.last_username.clone().unwrap_or_default().into(),
        })
        .collect();
    ui.set_sites(ModelRc::new(VecModel::from(rows)));
}

fn resize_tiles(g: &mut AppInner) {
    let n = g.layout.cells.len();
    g.tiles.resize(n, TileState::empty());
}

fn apply_layout(inner: &Arc<Mutex<AppInner>>, id: &str) {
    if let Ok(mut g) = inner.lock() {
        if let Some(p) = find_preset(id) {
            g.layout = p;
            resize_tiles(&mut g);
        }
    }
}

fn assign(inner: &Arc<Mutex<AppInner>>, tile: i32, camera_id: i64) {
    let mut g = inner.lock().unwrap();
    let idx = if tile < 0 {
        g.selected_tile
    } else {
        tile as usize
    };
    let idx = if idx >= g.tiles.len() { 0 } else { idx };
    let found = g.connected.iter().find_map(|(sid, c)| {
        c.cameras.iter().find(|cam| cam.id == camera_id).map(|_| sid.clone())
    });
    if let Some(site_id) = found {
        let n_cells = g.layout.cells.len();
        if let Some(t) = g.tiles.get_mut(idx) {
            t.camera_id = Some(camera_id);
            t.site_id = Some(site_id);
            t.source = source_for_tile(n_cells, true).into();
            if t.mode.is_empty() {
                t.mode = "live".into();
            }
        }
        g.selected_tile = idx;
    }
}

fn drop_or_grow(inner: &Arc<Mutex<AppInner>>, tile: i32, camera_id: i64) {
    {
        let g = inner.lock().unwrap();
        let occupied = g.tiles.iter().filter(|t| t.camera_id.is_some()).count();
        let empty = g.tiles.iter().any(|t| t.camera_id.is_none());
        drop(g);
        if tile < 0 && !empty {
            if let Ok(mut g) = inner.lock() {
                g.layout = auto_fit(occupied + 1);
                resize_tiles(&mut g);
            }
        }
    }
    assign(inner, tile, camera_id);
}

fn fill_all_live(inner: &Arc<Mutex<AppInner>>) {
    let mut g = inner.lock().unwrap();
    let cams: Vec<(String, i64)> = g
        .connected
        .iter()
        .flat_map(|(sid, c)| c.cameras.iter().map(|cam| (sid.clone(), cam.id)))
        .collect();
    for (i, t) in g.tiles.iter_mut().enumerate() {
        if let Some((sid, id)) = cams.get(i) {
            t.site_id = Some(sid.clone());
            t.camera_id = Some(*id);
            t.source = source_for_tile(cams.len().max(1), i < 9).into();
            t.mode = "live".into();
        }
    }
}

fn selected_camera(g: &AppInner) -> Option<Camera> {
    let t = g.tiles.get(g.selected_tile)?;
    let sid = t.site_id.as_ref()?;
    let id = t.camera_id?;
    g.connected
        .get(sid)
        .and_then(|c| c.cameras.iter().find(|cam| cam.id == id))
        .cloned()
}

fn find_camera<'a>(g: &'a AppInner, site: &str, id: i64) -> Option<&'a Camera> {
    g.connected.get(site)?.cameras.iter().find(|c| c.id == id)
}

fn push_tiles(ui: &AppWindow, inner: &Arc<Mutex<AppInner>>) {
    refresh_sites_model(ui, inner);
    let g = inner.lock().unwrap();
    let rows: Vec<TileRow> = g
        .tiles
        .iter()
        .enumerate()
        .map(|(i, t)| {
            let cell = g.layout.cells.get(i);
            let cam = t
                .site_id
                .as_ref()
                .and_then(|s| t.camera_id.and_then(|id| find_camera(&g, s, id)));
            TileRow {
                index: i as i32,
                camera_name: cam.map(|c| c.camera_name.clone()).unwrap_or_default().into(),
                site_id: t.site_id.clone().unwrap_or_default().into(),
                camera_id: t.camera_id.unwrap_or(0) as i32,
                group_id: cam.and_then(|c| c.group).unwrap_or(0) as i32,
                source: t.source.clone().into(),
                mode: t.mode.clone().into(),
                alert: false,
                status: cam
                    .and_then(|c| c.status.clone())
                    .unwrap_or_else(|| "idle".into())
                    .into(),
                col: cell.map(|c| c.col as i32).unwrap_or(i as i32),
                row: cell.map(|c| c.row as i32).unwrap_or(0),
                col_span: cell.map(|c| c.col_span as i32).unwrap_or(1),
                row_span: cell.map(|c| c.row_span as i32).unwrap_or(1),
                is_ptz: cam.map(|c| c.isptz.unwrap_or(false)).unwrap_or(false),
            }
        })
        .collect();
    ui.set_tiles(ModelRc::new(VecModel::from(rows)));
    ui.set_layout_label(g.layout.label.into());
    ui.set_layout_cols(g.layout.columns.max(1) as i32);
    ui.set_layout_rows(g.layout.rows.max(1) as i32);
    let live = g.tiles.iter().filter(|t| t.camera_id.is_some() && t.mode != "vod").count() as i32;
    let vod = g.tiles.iter().filter(|t| t.camera_id.is_some() && t.mode == "vod").count() as i32;
    ui.set_live_count(live);
    ui.set_vod_count(vod);
}

fn prefill_wizard(ui: &AppWindow, inner: &Arc<Mutex<AppInner>>) {
    let g = inner.lock().unwrap();
    if let Some(s) = g.store.sites.first() {
        ui.set_wizard_name(s.name.clone().into());
        ui.set_wizard_api(s.api_base.clone().into());
        ui.set_wizard_keycloak(s.keycloak_url.clone().into());
        ui.set_wizard_realm(s.realm.clone().into());
        ui.set_wizard_client(s.client_id.clone().into());
        if let Some(u) = &s.last_username {
            ui.set_wizard_user(u.clone().into());
            ui.set_user_name(u.clone().into());
        }
    }
}

async fn restore_sessions(inner: &Arc<Mutex<AppInner>>) {
    let (http, sites) = {
        let g = inner.lock().unwrap();
        (g.http.clone(), g.store.sites.clone())
    };
    for site in sites {
        let user = site.last_username.clone().unwrap_or_default();
        let mut session = None;
        if let Ok(Some(tok)) = load_tokens(&site.id) {
            if let Ok(s) = refresh(&http, &site, &user, &tok).await {
                session = Some(s);
            }
        }
        if session.is_none() {
            if let Ok(Some(pass)) = load_password(&site.id, &user) {
                if let Ok(s) = login_password(&http, &site, &user, &pass).await {
                    session = Some(s);
                }
            }
        }
        if let Some(session) = session {
            if let Some(ref tok) = session.refresh_token {
                let _ = save_tokens(&site.id, tok);
            }
            if let Ok(mut g) = inner.lock() {
                g.connected.insert(
                    site.id.clone(),
                    Connected {
                        site,
                        session,
                        cameras: vec![],
                    },
                );
            }
        }
    }
}

async fn load_trees(inner: Arc<Mutex<AppInner>>, ui: slint::Weak<AppWindow>) -> Result<()> {
    let snapshot: Vec<(reqwest::Client, SiteConfig, SiteSession)> = {
        let g = inner.lock().unwrap();
        g.connected
            .values()
            .map(|c| (g.http.clone(), c.site.clone(), c.session.clone()))
            .collect()
    };
    if snapshot.is_empty() {
        let _ = slint::invoke_from_event_loop(move || {
            if let Some(ui) = ui.upgrade() {
                ui.set_status_text("Not signed in — add credentials in the wizard.".into());
                ui.set_show_wizard(true);
            }
        });
        return Ok(());
    }
    let mut all_cams = Vec::new();
    let mut tree_acc: Vec<TreeRow> = Vec::new();
    let mut all_alerts: Vec<vms_api::Notification> = Vec::new();
    let mut views: Vec<vms_api::CameraView> = Vec::new();
    let mut unread_total = 0i64;
    let mut last_err = String::new();
    for (http, site, mut session) in snapshot {
        if let Err(e) = ensure_fresh(&http, &site, &mut session).await {
            last_err = format!("{}: {e}", site.name);
        }
        let client = VmsClient::new(http, site.clone());
        let mut groups = client.all_groups(&session).await.unwrap_or_default();
        let cams = match client.cameras(&session).await {
            Ok(c) => c,
            Err(e) => {
                last_err = format!("GET /api/camera/?limit=5000: {e}");
                Vec::new()
            }
        };
        if groups.is_empty() {
            groups = buckets_from_cameras(&cams);
        } else {
            attach_loose_cameras(&mut groups, &cams);
        }
        unread_total += client.unread_count(&session).await.unwrap_or(0);
        if let Ok(v) = client.camera_views(&session).await {
            views.extend(v);
        }
        tree_acc.extend(flatten_tree(&site, &groups, &cams));
        if let Ok(mut g) = inner.lock() {
            if let Some(conn) = g.connected.get_mut(&site.id) {
                conn.session = session;
                conn.cameras = cams.clone();
            }
        }
        for cam in cams {
            all_cams.push((site.clone(), cam));
        }
    }

    let cam_rows: Vec<CameraRow> = all_cams
        .iter()
        .map(|(site, c)| CameraRow {
            site_id: site.id.clone().into(),
            camera_id: c.id as i32,
            name: c.camera_name.clone().into(),
            group_name: c
                .group_detail
                .as_ref()
                .and_then(|g| g.group.clone())
                .unwrap_or_default()
                .into(),
            location: c
                .group_detail
                .as_ref()
                .and_then(|g| g.location.clone())
                .unwrap_or_default()
                .into(),
            site_name: site.name.clone().into(),
            status: c.status.clone().unwrap_or_else(|| "off".into()).into(),
            is_ptz: c.isptz.unwrap_or(false),
            group_id: c.group.unwrap_or(0) as i32,
        })
        .collect();

    let mut critical = 0;
    let mut warning = 0;
    let mut info = 0;
    let mut recovered = 0;
    let alert_rows: Vec<AlertRow> = all_alerts
        .iter()
        .map(|a| {
            let sev = a.severity.clone().unwrap_or_else(|| "Info".into());
            match sev.to_lowercase().as_str() {
                "critical" => critical += 1,
                "warning" => warning += 1,
                "recovered" => recovered += 1,
                _ => info += 1,
            }
            AlertRow {
                id: a.id as i32,
                title: a.title.clone().into(),
                message: a.message.clone().into(),
                severity: sev.into(),
                camera: a.camera_name.clone().unwrap_or_default().into(),
                time: a.created_at.clone().unwrap_or_default().into(),
                is_read: a.is_read.unwrap_or(false),
            }
        })
        .collect();

    let n = cam_rows.len();
    let inner2 = inner.clone();
    {
        if let Ok(mut g) = inner.lock() {
            g.saved_views = views.clone();
            g.tree_rows = tree_acc;
        }
    }
    slint::invoke_from_event_loop(move || {
        if let Some(ui) = ui.upgrade() {
            ui.set_cameras(ModelRc::new(VecModel::from(cam_rows)));
            ui.set_alerts(ModelRc::new(VecModel::from(alert_rows)));
            ui.set_unread(unread_total as i32);
            ui.set_critical_count(critical);
            ui.set_warning_count(warning);
            ui.set_info_count(info);
            ui.set_recovered_count(recovered);
            let msg = if n == 0 && !last_err.is_empty() {
                last_err
            } else if n == 0 {
                "Signed in but no cameras returned. Check API URL and token.".into()
            } else {
                format!("{n} cameras across connected sites")
            };
            ui.set_status_text(msg.into());
            let empty = inner2
                .lock()
                .map(|g| g.tiles.iter().all(|t| t.camera_id.is_none()))
                .unwrap_or(true);
            if empty {
                fill_all_live(&inner2);
            }
            push_tiles(&ui, &inner2);
            push_sidebar(&ui, &inner2);
            refresh_sites_model(&ui, &inner2);
        }
    })
    .ok();
    Ok(())
}

fn playback_url(inner: &Arc<Mutex<AppInner>>, camera: &str, day: &str) -> Option<String> {
    let g = inner.lock().ok()?;
    let (site, cam) = g.connected.iter().find_map(|(_, c)| {
        c.cameras
            .iter()
            .find(|cam| cam.camera_name == camera)
            .map(|cam| (c, cam))
    })?;
    let group = cam.group?;
    let start = NaiveDay(day).start()?;
    let end = start + 86400;
    Some(VmsClient::new(g.http.clone(), site.site.clone()).vod_url(group, camera, start, end))
}

struct NaiveDay<'a>(&'a str);
impl NaiveDay<'_> {
    fn start(&self) -> Option<i64> {
        let dt = chrono::NaiveDate::parse_from_str(self.0, "%Y-%m-%d").ok()?;
        let ndt = dt.and_hms_opt(0, 0, 0)?;
        Some(Local.from_local_datetime(&ndt).single()?.timestamp())
    }
}

fn play_request_for(inner: &Arc<Mutex<AppInner>>, idx: usize) -> Option<PlayRequest> {
    let g = inner.lock().ok()?;
    let t = g.tiles.get(idx)?;
    let sid = t.site_id.as_ref()?;
    let cam = find_camera(&g, sid, t.camera_id?)?;
    let conn = g.connected.get(sid)?;
    let client = VmsClient::new(g.http.clone(), conn.site.clone());
    let group = cam.group.unwrap_or(0);
    let kind = if t.mode == "vod" {
        StreamKind::Vod
    } else {
        match t.source.as_str() {
            "sub" => StreamKind::SourceSub,
            "restream" => StreamKind::Restream,
            _ => StreamKind::SourceMain,
        }
    };
    let vod_url = if t.mode == "vod" {
        let start = Local::now().date_naive().and_hms_opt(0, 0, 0)?;
        let ts = Local.from_local_datetime(&start).single()?.timestamp();
        Some(client.vod_url(group, &cam.camera_name, ts, ts + 86400))
    } else {
        None
    };
    Some(PlayRequest {
        rtsp_main: cam.rtspurlmain.clone(),
        rtsp_sub: cam.rtspurlsub1.clone(),
        restream_url: Some(client.restream_url(group, &cam.camera_name, "sub")),
        jpeg_url: Some(client.jpeg_url(group, &cam.camera_name, "sub")),
        vod_url,
        bearer: Some(conn.session.access_token.clone()),
        kind,
    })
}

fn buckets_from_cameras(cams: &[vms_api::Camera]) -> Vec<vms_api::GroupNode> {
    let mut map: HashMap<i64, vms_api::GroupNode> = HashMap::new();
    for c in cams {
        let id = c.group.unwrap_or(0);
        let entry = map.entry(id).or_insert_with(|| vms_api::GroupNode {
            id,
            group: c
                .group_detail
                .as_ref()
                .and_then(|g| g.group.clone())
                .unwrap_or_else(|| "Ungrouped".into()),
            location: c.group_detail.as_ref().and_then(|g| g.location.clone()),
            cameras: vec![],
            currentstatus: None,
        });
        entry.cameras.push(c.clone());
    }
    map.into_values().collect()
}

fn attach_loose_cameras(groups: &mut [vms_api::GroupNode], cams: &[vms_api::Camera]) {
    for g in groups.iter_mut() {
        if g.cameras.is_empty() {
            g.cameras = cams.iter().filter(|c| c.group == Some(g.id)).cloned().collect();
        }
    }
}

fn flatten_tree(site: &vms_sites::SiteConfig, groups: &[vms_api::GroupNode], cams: &[vms_api::Camera]) -> Vec<TreeRow> {
    let mut rows = Vec::new();
    let mut by_loc: HashMap<String, Vec<&vms_api::GroupNode>> = HashMap::new();
    for g in groups {
        by_loc
            .entry(g.location.clone().unwrap_or_else(|| "Site".into()))
            .or_default()
            .push(g);
    }
    let mut locs: Vec<_> = by_loc.keys().cloned().collect();
    locs.sort();
    for loc in locs {
        rows.push(TreeRow {
            kind: "location".into(),
            name: loc.clone().into(),
            camera_id: 0,
            group_id: 0,
            site_id: site.id.clone().into(),
            depth: 0,
            status: "".into(),
            is_ptz: false,
            extra: "".into(),
        });
        for g in by_loc.get(&loc).into_iter().flatten() {
            rows.push(TreeRow {
                kind: "group".into(),
                name: g.group.clone().into(),
                camera_id: 0,
                group_id: g.id as i32,
                site_id: site.id.clone().into(),
                depth: 1,
                status: if g.currentstatus.unwrap_or(false) { "ON" } else { "off" }.into(),
                is_ptz: false,
                extra: format!("{} cams", g.cameras.len()).into(),
            });
            let list = if g.cameras.is_empty() {
                cams.iter().filter(|c| c.group == Some(g.id)).cloned().collect()
            } else {
                g.cameras.clone()
            };
            for c in list {
                rows.push(TreeRow {
                    kind: "camera".into(),
                    name: c.camera_name.clone().into(),
                    camera_id: c.id as i32,
                    group_id: g.id as i32,
                    site_id: site.id.clone().into(),
                    depth: 2,
                    status: c.status.clone().unwrap_or_default().into(),
                    is_ptz: c.isptz.unwrap_or(false),
                    extra: site.name.clone().into(),
                });
            }
        }
    }
    rows
}

fn push_sidebar(ui: &AppWindow, inner: &Arc<Mutex<AppInner>>) {
    let g = inner.lock().unwrap();
    const TP: usize = 80;
    const VP: usize = 6;
    let tpages = g.tree_rows.len().div_ceil(TP).max(1);
    let page = g.tree_page.min(tpages.saturating_sub(1));
    let start = page * TP;
    let slice: Vec<TreeRow> = g.tree_rows.iter().skip(start).take(TP).cloned().collect();
    ui.set_tree_rows(ModelRc::new(VecModel::from(slice)));
    ui.set_tree_page(page as i32);
    ui.set_tree_pages(tpages as i32);

    let vpages = g.saved_views.len().div_ceil(VP).max(1);
    let vp = g.view_page.min(vpages.saturating_sub(1));
    let vstart = vp * VP;
    let views: Vec<ViewRow> = g
        .saved_views
        .iter()
        .skip(vstart)
        .take(VP)
        .map(|v| ViewRow {
            id: v.id.unwrap_or(0) as i32,
            name: v.display_name().into(),
            summary: format!("{} cameras", v.camera_slots().len()).into(),
        })
        .collect();
    ui.set_views(ModelRc::new(VecModel::from(views)));
    ui.set_views_page(vp as i32);
    ui.set_views_pages(vpages as i32);
}

fn apply_saved_view(inner: &Arc<Mutex<AppInner>>, id: i64) {
    let view = {
        let g = inner.lock().unwrap();
        g.saved_views.iter().find(|v| v.id == Some(id)).cloned()
    };
    let Some(view) = view else { return };
    let slots = view.camera_slots();
    if let Some(lid) = view.layout_id() {
        if find_preset(&lid).is_some() {
            apply_layout(inner, &lid);
        } else {
            let mut g = inner.lock().unwrap();
            g.layout = auto_fit(slots.len().max(1));
            resize_tiles(&mut g);
        }
    } else {
        let mut g = inner.lock().unwrap();
        g.layout = auto_fit(slots.len().max(1));
        resize_tiles(&mut g);
    }
    let mut g = inner.lock().unwrap();
    if g.tiles.len() < slots.len() {
        g.layout = auto_fit(slots.len());
        resize_tiles(&mut g);
    }
    for (i, (cam_id, _, _)) in slots.iter().enumerate() {
        let site = g.connected.iter().find_map(|(sid, c)| {
            c.cameras.iter().any(|cam| cam.id == *cam_id).then(|| sid.clone())
        });
        if let (Some(site), Some(t)) = (site, g.tiles.get_mut(i)) {
            t.camera_id = Some(*cam_id);
            t.site_id = Some(site);
            t.mode = "live".into();
            t.source = source_for_tile(slots.len(), i < 9).into();
        }
    }
}
