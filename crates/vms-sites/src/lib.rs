use directories::ProjectDirs;
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::PathBuf;
use uuid::Uuid;

#[derive(Debug, thiserror::Error)]
pub enum SiteError {
    #[error("io: {0}")]
    Io(#[from] std::io::Error),
    #[error("json: {0}")]
    Json(#[from] serde_json::Error),
    #[error("keyring: {0}")]
    Keyring(String),
    #[error("unknown site {0}")]
    UnknownSite(String),
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SiteConfig {
    pub id: String,
    pub name: String,
    pub api_base: String,
    pub keycloak_url: String,
    pub realm: String,
    pub client_id: String,
    #[serde(default)]
    pub client_secret: Option<String>,
    #[serde(default)]
    pub last_username: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct SiteStore {
    pub sites: Vec<SiteConfig>,
    #[serde(default)]
    pub focused_site_id: Option<String>,
}

impl SiteStore {
    pub fn path() -> PathBuf {
        if let Some(dirs) = ProjectDirs::from("com", "BitVivid", "VMS Client") {
            dirs.config_dir().join("sites.json")
        } else {
            PathBuf::from("sites.json")
        }
    }

    pub fn load() -> Result<Self, SiteError> {
        let path = Self::path();
        if !path.exists() {
            return Ok(Self::default());
        }
        let data = fs::read_to_string(path)?;
        Ok(serde_json::from_str(&data)?)
    }

    pub fn save(&self) -> Result<(), SiteError> {
        let path = Self::path();
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent)?;
        }
        fs::write(path, serde_json::to_string_pretty(self)?)?;
        Ok(())
    }

    pub fn upsert(&mut self, mut site: SiteConfig) -> SiteConfig {
        if site.id.is_empty() {
            if let Some(existing) = self.sites.iter().find(|s| {
                s.api_base.trim_end_matches('/') == site.api_base.trim_end_matches('/')
                    && s.last_username == site.last_username
            }) {
                site.id = existing.id.clone();
            } else {
                site.id = Uuid::new_v4().to_string();
            }
        }
        if let Some(existing) = self.sites.iter_mut().find(|s| s.id == site.id) {
            *existing = site.clone();
        } else {
            self.sites.push(site.clone());
        }
        if self.focused_site_id.is_none() {
            self.focused_site_id = Some(site.id.clone());
        }
        site
    }

    pub fn get(&self, id: &str) -> Option<&SiteConfig> {
        self.sites.iter().find(|s| s.id == id)
    }
}

const SERVICE: &str = "com.bitvivid.vms-client";

pub fn save_tokens(site_id: &str, refresh_token: &str) -> Result<(), SiteError> {
    let entry = keyring::Entry::new(SERVICE, site_id).map_err(|e| SiteError::Keyring(e.to_string()))?;
    entry
        .set_password(refresh_token)
        .map_err(|e| SiteError::Keyring(e.to_string()))
}

pub fn load_tokens(site_id: &str) -> Result<Option<String>, SiteError> {
    let entry = keyring::Entry::new(SERVICE, site_id).map_err(|e| SiteError::Keyring(e.to_string()))?;
    match entry.get_password() {
        Ok(p) => Ok(Some(p)),
        Err(keyring::Error::NoEntry) => Ok(None),
        Err(e) => Err(SiteError::Keyring(e.to_string())),
    }
}

pub fn delete_tokens(site_id: &str) -> Result<(), SiteError> {
    let entry = keyring::Entry::new(SERVICE, site_id).map_err(|e| SiteError::Keyring(e.to_string()))?;
    match entry.delete_credential() {
        Ok(()) => Ok(()),
        Err(keyring::Error::NoEntry) => Ok(()),
        Err(e) => Err(SiteError::Keyring(e.to_string())),
    }
}

pub fn save_password(site_id: &str, username: &str, password: &str) -> Result<(), SiteError> {
    let entry = keyring::Entry::new(SERVICE, &format!("{site_id}:{username}"))
        .map_err(|e| SiteError::Keyring(e.to_string()))?;
    entry
        .set_password(password)
        .map_err(|e| SiteError::Keyring(e.to_string()))
}

pub fn load_password(site_id: &str, username: &str) -> Result<Option<String>, SiteError> {
    let entry = keyring::Entry::new(SERVICE, &format!("{site_id}:{username}"))
        .map_err(|e| SiteError::Keyring(e.to_string()))?;
    match entry.get_password() {
        Ok(p) => Ok(Some(p)),
        Err(keyring::Error::NoEntry) => Ok(None),
        Err(e) => Err(SiteError::Keyring(e.to_string())),
    }
}
