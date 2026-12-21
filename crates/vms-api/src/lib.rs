use serde::{Deserialize, Deserializer, Serialize};
use serde_json::Value;
use std::time::Duration;
use vms_auth::SiteSession;
use vms_sites::SiteConfig;

/// Sites often use self-signed or hostname-mismatched certs. Skip TLS verify.
pub fn http_client() -> reqwest::Client {
    reqwest::Client::builder()
        .danger_accept_invalid_certs(true)
        .danger_accept_invalid_hostnames(true)
        .timeout(Duration::from_secs(45))
        .connect_timeout(Duration::from_secs(15))
        .user_agent("Mozilla/5.0 (Windows NT 10.0; Win64; x64) BitVividVMS/0.1")
        .default_headers({
            let mut h = reqwest::header::HeaderMap::new();
            h.insert(
                reqwest::header::ACCEPT,
                reqwest::header::HeaderValue::from_static("application/json, text/plain, */*"),
            );
            h
        })
        .build()
        .expect("http")
}

#[derive(Debug, thiserror::Error)]
pub enum ApiError {
    #[error("http: {0}")]
    Http(#[from] reqwest::Error),
    #[error("api {status}: {body}")]
    Status { status: u16, body: String },
}

#[derive(Debug, Clone, Deserialize, Default)]
pub struct BootstrapConfig {
    #[serde(default, alias = "feClientId")]
    pub fe_client_id: Option<String>,
    #[serde(default, alias = "keycloakBaseUrl")]
    pub keycloak_base_url: Option<String>,
    #[serde(default, alias = "keycloakRealm")]
    pub keycloak_realm: Option<String>,
    #[serde(default, alias = "maxGridSize", deserialize_with = "de_opt_u32")]
    pub max_grid_size: Option<u32>,
    #[serde(default, alias = "logoUrl")]
    pub logo_url: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct Camera {
    #[serde(default, deserialize_with = "de_i64")]
    pub id: i64,
    #[serde(default, alias = "cameraName", alias = "name")]
    pub camera_name: String,
    #[serde(default, alias = "group_id", deserialize_with = "de_opt_i64")]
    pub group: Option<i64>,
    #[serde(default, alias = "groupDetail", alias = "group_details")]
    pub group_detail: Option<MinimalGroup>,
    #[serde(default, alias = "rtspUrlMain", alias = "rtsp_url_main")]
    pub rtspurlmain: Option<String>,
    #[serde(default, alias = "rtspUrlSub1")]
    pub rtspurlsub1: Option<String>,
    #[serde(default, alias = "rtspUrlSub2")]
    pub rtspurlsub2: Option<String>,
    #[serde(default, alias = "isPtz", alias = "is_ptz")]
    pub isptz: Option<bool>,
    #[serde(default)]
    pub status: Option<String>,
    #[serde(default, alias = "hostIp", alias = "ip")]
    pub host_ip: Option<String>,
}

fn de_i64<'de, D: Deserializer<'de>>(d: D) -> Result<i64, D::Error> {
    Ok(match Value::deserialize(d)? {
        Value::Number(n) => n.as_i64().unwrap_or(0),
        Value::String(s) => s.parse().unwrap_or(0),
        _ => 0,
    })
}

fn de_opt_i64<'de, D: Deserializer<'de>>(d: D) -> Result<Option<i64>, D::Error> {
    Ok(match Value::deserialize(d)? {
        Value::Null => None,
        Value::Number(n) => n.as_i64(),
        Value::String(s) => s.parse().ok(),
        Value::Object(map) => map.get("id").and_then(|v| v.as_i64()),
        _ => None,
    })
}

fn de_opt_u32<'de, D: Deserializer<'de>>(d: D) -> Result<Option<u32>, D::Error> {
    Ok(match Value::deserialize(d)? {
        Value::Null => None,
        Value::Number(n) => n.as_u64().map(|x| x as u32),
        Value::String(s) => s.parse().ok(),
        _ => None,
    })
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct MinimalGroup {
    pub id: Option<i64>,
    pub group: Option<String>,
    pub location: Option<String>,
    pub city: Option<String>,
    pub currentstatus: Option<bool>,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct GroupNode {
    #[serde(default, deserialize_with = "de_i64")]
    pub id: i64,
    #[serde(default)]
    pub group: String,
    #[serde(default)]
    pub location: Option<String>,
    #[serde(default)]
    pub cameras: Vec<Camera>,
    #[serde(default)]
    pub currentstatus: Option<bool>,
}

#[derive(Debug, Clone, Default)]
pub struct LocationBucket {
    pub location: String,
    pub groups: Vec<GroupNode>,
}

#[derive(Debug, Clone, Deserialize, Default)]
pub struct Notification {
    pub id: i64,
    #[serde(default)]
    pub title: String,
    #[serde(default)]
    pub message: String,
    #[serde(default)]
    pub severity: Option<String>,
    #[serde(default)]
    pub camera_name: Option<String>,
    #[serde(default)]
    pub is_read: Option<bool>,
    #[serde(default)]
    pub created_at: Option<String>,
}

#[derive(Debug, Clone, Deserialize, Default)]
pub struct CameraView {
    pub id: Option<i64>,
    #[serde(default, alias = "viewName")]
    pub view_name: Option<String>,
    #[serde(default)]
    pub view_name_alt: Option<String>,
    #[serde(default, alias = "cameraName")]
    pub camera_name: Option<Value>,
    #[serde(default)]
    pub camera_name_alt: Option<Value>,
    pub username: Option<String>,
}

impl CameraView {
    pub fn display_name(&self) -> String {
        self.view_name
            .clone()
            .or(self.view_name_alt.clone())
            .unwrap_or_else(|| "View".into())
    }

    pub fn layout_id(&self) -> Option<String> {
        self.body().get("layout").and_then(|v| v.as_str()).map(|s| s.to_string())
    }

    pub fn camera_slots(&self) -> Vec<(i64, String, i64)> {
        self.body()
            .get("cameras")
            .and_then(|v| v.as_array())
            .into_iter()
            .flatten()
            .filter_map(|c| {
                let id = c
                    .get("camera_id")
                    .or_else(|| c.get("id"))
                    .and_then(|x| x.as_i64())?;
                let name = c
                    .get("camera_name")
                    .or_else(|| c.get("cameraName"))
                    .and_then(|x| x.as_str())
                    .unwrap_or("")
                    .to_string();
                let group = c.get("group").and_then(|x| x.as_i64()).unwrap_or(0);
                Some((id, name, group))
            })
            .collect()
    }

    fn body(&self) -> &Value {
        self.camera_name
            .as_ref()
            .or(self.camera_name_alt.as_ref())
            .unwrap_or(&Value::Null)
    }
}

#[derive(Clone)]
pub struct VmsClient {
    http: reqwest::Client,
    pub site: SiteConfig,
}

impl VmsClient {
    pub fn new(http: reqwest::Client, site: SiteConfig) -> Self {
        Self { http, site }
    }

    fn url(&self, path: &str) -> String {
        format!("{}{}", self.site.api_base.trim_end_matches('/'), path)
    }

    async fn get_auth<T: for<'de> Deserialize<'de>>(
        &self,
        session: &SiteSession,
        path: &str,
    ) -> Result<T, ApiError> {
        let resp = self
            .http
            .get(self.url(path))
            .header("Authorization", session.bearer())
            .send()
            .await?;
        let status = resp.status();
        if !status.is_success() {
            let body = resp.text().await.unwrap_or_default();
            return Err(ApiError::Status {
                status: status.as_u16(),
                body: clip_body(&body),
            });
        }
        let text = resp.text().await.unwrap_or_default();
        serde_json::from_str(&text).map_err(|e| ApiError::Status {
            status: status.as_u16(),
            body: format!("json: {e} | {}", text.chars().take(180).collect::<String>()),
        })
    }

    async fn post_auth<T: Serialize>(
        &self,
        session: &SiteSession,
        path: &str,
        body: &T,
    ) -> Result<Value, ApiError> {
        let resp = self
            .http
            .post(self.url(path))
            .header("Authorization", session.bearer())
            .json(body)
            .send()
            .await?;
        let status = resp.status();
        let text = resp.text().await.unwrap_or_default();
        if !status.is_success() {
            return Err(ApiError::Status {
                status: status.as_u16(),
                body: clip_body(&text),
            });
        }
        Ok(serde_json::from_str(&text).unwrap_or(Value::Null))
    }

    pub async fn bootstrap(http: &reqwest::Client, api_base: &str) -> Result<BootstrapConfig, ApiError> {
        let url = format!("{}/api/config/", api_base.trim_end_matches('/'));
        let resp = http.get(&url).send().await?;
        let status = resp.status();
        let text = resp.text().await.unwrap_or_default();
        if !status.is_success() {
            return Err(ApiError::Status {
                status: status.as_u16(),
                body: text.chars().take(200).collect(),
            });
        }
        serde_json::from_str(&text).or_else(|_| {
            let v: Value = serde_json::from_str(&text).unwrap_or(Value::Null);
            Ok(BootstrapConfig {
                fe_client_id: str_field(&v, &["feClientId", "fe_client_id"]),
                keycloak_base_url: str_field(&v, &["keycloakBaseUrl", "keycloak_base_url"]),
                keycloak_realm: str_field(&v, &["keycloakRealm", "keycloak_realm"]),
                logo_url: str_field(&v, &["logoUrl", "logo_url"]),
                max_grid_size: v
                    .get("maxGridSize")
                    .or_else(|| v.get("max_grid_size"))
                    .and_then(|x| x.as_u64())
                    .map(|n| n as u32),
            })
        }).map_err(|e: serde_json::Error| ApiError::Status {
            status: 200,
            body: format!("config json: {e}"),
        })
    }

    pub async fn group_tree(&self, session: &SiteSession) -> Result<Vec<LocationBucket>, ApiError> {
        let value: Value = self.get_auth(session, "/api/group/tree/").await?;
        Ok(parse_tree(value))
    }

    pub async fn cameras(&self, session: &SiteSession) -> Result<Vec<Camera>, ApiError> {
        let value: Value = self.get_auth(session, "/api/camera/?limit=5000").await?;
        Ok(parse_cameras(value))
    }

    pub async fn cameras_with_groups(&self, session: &SiteSession) -> Result<Vec<Camera>, ApiError> {
        let value: Value = self.get_auth(session, "/api/camera/with-group-info/?limit=5000").await?;
        Ok(parse_cameras(value))
    }

    pub async fn all_groups(&self, session: &SiteSession) -> Result<Vec<GroupNode>, ApiError> {
        let value: Value = self.get_auth(session, "/api/group/?page=1&limit=500").await?;
        Ok(parse_groups(value))
    }

    pub async fn group_folders(&self, session: &SiteSession) -> Result<Value, ApiError> {
        self.get_auth(session, "/api/groupfolder/").await
    }

    pub async fn ptz_capabilities(&self, session: &SiteSession, camera_id: i64) -> Result<Value, ApiError> {
        self.get_auth(session, &format!("/api/camera/{camera_id}/ptz/capabilities/"))
            .await
    }

    pub async fn camera_status(&self, session: &SiteSession) -> Result<Vec<Camera>, ApiError> {
        let value: Value = self.get_auth(session, "/api/camera/status/all/").await?;
        Ok(extract_list(value))
    }

    pub async fn notifications(&self, session: &SiteSession) -> Result<Vec<Notification>, ApiError> {
        let value: Value = self.get_auth(session, "/api/notifications/?limit=50").await?;
        Ok(extract_list(value))
    }

    pub async fn unread_count(&self, session: &SiteSession) -> Result<i64, ApiError> {
        let value: Value = self.get_auth(session, "/api/notifications/unread-count/").await?;
        Ok(value
            .get("count")
            .and_then(|v| v.as_i64())
            .or_else(|| value.get("unread").and_then(|v| v.as_i64()))
            .or_else(|| value.pointer("/payload/count").and_then(|v| v.as_i64()))
            .or_else(|| value.get("payload").and_then(|p| p.as_i64()))
            .or_else(|| value.get("total_items").and_then(|v| v.as_i64()))
            .unwrap_or(0))
    }

    pub async fn mark_all_read(&self, session: &SiteSession) -> Result<(), ApiError> {
        let _: Value = self
            .post_auth(session, "/api/notifications/mark-all-read/", &serde_json::json!({}))
            .await?;
        Ok(())
    }

    pub async fn ptz(
        &self,
        session: &SiteSession,
        camera_id: i64,
        action: &str,
        sensitivity: f32,
    ) -> Result<(), ApiError> {
        let _: Value = self
            .post_auth(
                session,
                &format!("/api/camera/{camera_id}/ptz/c/"),
                &serde_json::json!({ "action": action, "sensitivity": sensitivity }),
            )
            .await?;
        Ok(())
    }

    pub async fn camera_views(&self, session: &SiteSession) -> Result<Vec<CameraView>, ApiError> {
        let value: Value = self.get_auth(session, "/api/cameraview/?limit=1000").await?;
        Ok(parse_views(value))
    }

    pub async fn save_view(
        &self,
        session: &SiteSession,
        name: &str,
        cameras: Value,
        username: &str,
    ) -> Result<(), ApiError> {
        let _: Value = self
            .post_auth(
                session,
                "/api/cameraview/",
                &serde_json::json!({
                    "viewName": name,
                    "cameraName": cameras,
                    "username": username
                }),
            )
            .await?;
        Ok(())
    }

    pub async fn bookmarks(&self, session: &SiteSession, username: &str) -> Result<Value, ApiError> {
        self.get_auth(session, &format!("/api/bookmarks/?username={username}"))
            .await
    }

    pub async fn create_bookmark(&self, session: &SiteSession, body: Value) -> Result<Value, ApiError> {
        self.post_auth(session, "/api/bookmarks/", &body).await
    }

    pub fn vod_url(&self, group_id: i64, camera: &str, start: i64, end: i64) -> String {
        self.url(&format!(
            "/api/group/{group_id}/vod/{camera}/start/{start}/end/{end}/index-v1.m3u8"
        ))
    }

    pub fn restream_url(&self, group_id: i64, camera: &str, stream: &str) -> String {
        self.url(&format!(
            "/api/go2rtc/{group_id}/api/stream.mp4?src={camera}_{stream}"
        ))
    }

    pub fn jpeg_url(&self, group_id: i64, camera: &str, stream: &str) -> String {
        self.url(&format!(
            "/api/go2rtc/{group_id}/api/frame.jpeg?src={camera}_{stream}"
        ))
    }
}

fn clip_body(body: &str) -> String {
    let trimmed = body.trim_start();
    if trimmed.starts_with("<!DOCTYPE") || trimmed.starts_with("<html") {
        "HTML error page from gateway (often 502/503). Check VMS API and token scope=openid.".into()
    } else {
        trimmed.chars().take(220).collect()
    }
}

fn str_field(v: &Value, keys: &[&str]) -> Option<String> {
    for k in keys {
        if let Some(s) = v.get(*k).and_then(|x| x.as_str()) {
            if !s.is_empty() {
                return Some(s.to_string());
            }
        }
    }
    None
}

fn parse_cameras(value: Value) -> Vec<Camera> {
    let items = list_items(&value);
    let mut out = Vec::new();
    for item in items {
        if let Ok(c) = serde_json::from_value::<Camera>(item.clone()) {
            if c.id != 0 || !c.camera_name.is_empty() {
                out.push(c);
                continue;
            }
        }
        if let Some(c) = camera_from_value(&item) {
            out.push(c);
        }
    }
    out
}

fn camera_from_value(v: &Value) -> Option<Camera> {
    let id = v
        .get("id")
        .and_then(|x| x.as_i64().or_else(|| x.as_str().and_then(|s| s.parse().ok())))
        .unwrap_or(0);
    let camera_name = ["camera_name", "cameraName", "name", "camera"]
        .iter()
        .find_map(|k| v.get(*k).and_then(|x| x.as_str()))
        .unwrap_or("")
        .to_string();
    if id == 0 && camera_name.is_empty() {
        return None;
    }
    let group = v.get("group").and_then(|g| {
        g.as_i64()
            .or_else(|| g.as_str().and_then(|s| s.parse().ok()))
            .or_else(|| g.get("id").and_then(|x| x.as_i64()))
    });
    Some(Camera {
        id,
        camera_name,
        group,
        group_detail: v
            .get("group_detail")
            .or_else(|| v.get("groupDetail"))
            .cloned()
            .and_then(|x| serde_json::from_value(x).ok()),
        rtspurlmain: str_field(v, &["rtspurlmain", "rtspUrlMain", "rtsp_url_main"]),
        rtspurlsub1: str_field(v, &["rtspurlsub1", "rtspUrlSub1"]),
        rtspurlsub2: str_field(v, &["rtspurlsub2", "rtspUrlSub2"]),
        isptz: v
            .get("isptz")
            .or_else(|| v.get("isPtz"))
            .and_then(|x| x.as_bool()),
        status: str_field(v, &["status", "currentstatus"]),
        host_ip: str_field(v, &["host_ip", "hostIp", "ip"]),
    })
}

fn list_items(value: &Value) -> Vec<Value> {
    if let Some(a) = value.as_array() {
        return a.clone();
    }
    for k in ["results", "payload", "groups", "data", "cameras"] {
        if let Some(a) = value.get(k).and_then(|v| v.as_array()) {
            return a.clone();
        }
    }
    if value.is_object() {
        vec![value.clone()]
    } else {
        Vec::new()
    }
}

fn extract_list<T: for<'de> Deserialize<'de>>(value: Value) -> Vec<T> {
    let arr = if let Some(a) = value.as_array() {
        a.clone()
    } else if let Some(a) = value.get("results").and_then(|v| v.as_array()) {
        a.clone()
    } else if let Some(a) = value.get("payload").and_then(|v| v.as_array()) {
        a.clone()
    } else if let Some(a) = value.get("groups").and_then(|v| v.as_array()) {
        a.clone()
    } else if let Some(a) = value.get("data").and_then(|v| v.as_array()) {
        a.clone()
    } else {
        vec![value]
    };
    arr.into_iter()
        .filter_map(|v| serde_json::from_value(v).ok())
        .collect()
}

fn parse_groups(value: Value) -> Vec<GroupNode> {
    let payload = value
        .pointer("/results/payload")
        .cloned()
        .or_else(|| value.get("payload").cloned())
        .or_else(|| value.pointer("/results").cloned())
        .unwrap_or(value);
    extract_list::<GroupNode>(payload)
}

fn parse_views(value: Value) -> Vec<CameraView> {
    if let Some(a) = value.get("data").and_then(|v| v.as_array()) {
        return a.iter().filter_map(|v| serde_json::from_value(v.clone()).ok()).collect();
    }
    extract_list(value)
}

fn parse_tree(value: Value) -> Vec<LocationBucket> {
    let items = if let Some(a) = value.as_array() {
        a.clone()
    } else {
        return Vec::new();
    };
    items
        .into_iter()
        .filter_map(|v| {
            let location = v
                .get("location")
                .and_then(|x| x.as_str())
                .unwrap_or("Unknown")
                .to_string();
            let groups = v
                .get("groups")
                .cloned()
                .map(extract_list::<GroupNode>)
                .unwrap_or_default();
            Some(LocationBucket { location, groups })
        })
        .collect()
}
