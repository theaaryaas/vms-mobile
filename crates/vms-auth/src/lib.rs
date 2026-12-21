use serde::Deserialize;
use std::time::{Duration, Instant};
use vms_sites::SiteConfig;

#[derive(Debug, thiserror::Error)]
pub enum AuthError {
    #[error("http: {0}")]
    Http(#[from] reqwest::Error),
    #[error("keycloak: {0}")]
    Keycloak(String),
    #[error("missing token")]
    MissingToken,
}

#[derive(Debug, Clone)]
pub struct SiteSession {
    pub site_id: String,
    pub username: String,
    pub access_token: String,
    pub refresh_token: Option<String>,
    pub expires_at: Instant,
}

impl SiteSession {
    pub fn bearer(&self) -> String {
        format!("Bearer {}", self.access_token)
    }

    pub fn is_expired(&self) -> bool {
        Instant::now() + Duration::from_secs(30) >= self.expires_at
    }
}

#[derive(Debug, Deserialize)]
struct TokenResponse {
    access_token: Option<String>,
    refresh_token: Option<String>,
    expires_in: Option<u64>,
    error: Option<String>,
    error_description: Option<String>,
}

pub fn token_url(site: &SiteConfig) -> String {
    format!(
        "{}/realms/{}/protocol/openid-connect/token",
        site.keycloak_url.trim_end_matches('/'),
        site.realm
    )
}

pub async fn login_password(
    client: &reqwest::Client,
    site: &SiteConfig,
    username: &str,
    password: &str,
) -> Result<SiteSession, AuthError> {
    let mut form = vec![
        ("grant_type", "password"),
        ("client_id", site.client_id.as_str()),
        ("username", username),
        ("password", password),
        ("scope", "openid"),
    ];
    if let Some(secret) = site.client_secret.as_deref() {
        if !secret.is_empty() {
            form.push(("client_secret", secret));
        }
    }
    let resp = client.post(token_url(site)).form(&form).send().await?;
    parse_session(site, username, resp).await
}

pub async fn refresh(
    client: &reqwest::Client,
    site: &SiteConfig,
    username: &str,
    refresh_token: &str,
) -> Result<SiteSession, AuthError> {
    let mut form = vec![
        ("grant_type", "refresh_token"),
        ("client_id", site.client_id.as_str()),
        ("refresh_token", refresh_token),
        ("scope", "openid"),
    ];
    if let Some(secret) = site.client_secret.as_deref() {
        if !secret.is_empty() {
            form.push(("client_secret", secret));
        }
    }
    let resp = client.post(token_url(site)).form(&form).send().await?;
    parse_session(site, username, resp).await
}

async fn parse_session(
    site: &SiteConfig,
    username: &str,
    resp: reqwest::Response,
) -> Result<SiteSession, AuthError> {
    let status = resp.status();
    let body: TokenResponse = resp.json().await?;
    if let Some(err) = body.error {
        let desc = body.error_description.unwrap_or_default();
        let hint = if err == "unauthorized_client" {
            " Enable Direct access grants on the Keycloak client."
        } else {
            ""
        };
        return Err(AuthError::Keycloak(format!("{err}: {desc}.{hint}")));
    }
    if !status.is_success() {
        return Err(AuthError::Keycloak(format!("token endpoint {status}")));
    }
    let access = body.access_token.ok_or(AuthError::MissingToken)?;
    let expires = body.expires_in.unwrap_or(300);
    Ok(SiteSession {
        site_id: site.id.clone(),
        username: username.to_string(),
        access_token: access,
        refresh_token: body.refresh_token,
        expires_at: Instant::now() + Duration::from_secs(expires),
    })
}

pub async fn ensure_fresh(
    client: &reqwest::Client,
    site: &SiteConfig,
    session: &mut SiteSession,
) -> Result<(), AuthError> {
    if !session.is_expired() {
        return Ok(());
    }
    let Some(refresh_token) = session.refresh_token.clone() else {
        return Err(AuthError::MissingToken);
    };
    *session = refresh(client, site, &session.username, &refresh_token).await?;
    Ok(())
}
