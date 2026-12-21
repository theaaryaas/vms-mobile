use std::process::Stdio;
use tokio::io::AsyncReadExt;
use tokio::process::Command;

#[derive(Debug, thiserror::Error)]
pub enum PlayerError {
    #[error("http: {0}")]
    Http(#[from] reqwest::Error),
    #[error("io: {0}")]
    Io(#[from] std::io::Error),
    #[error("decode: {0}")]
    Decode(String),
}

#[derive(Debug, Clone)]
pub enum StreamKind {
    SourceMain,
    SourceSub,
    Restream,
    Vod,
}

#[derive(Debug, Clone)]
pub struct PlayRequest {
    pub rtsp_main: Option<String>,
    pub rtsp_sub: Option<String>,
    pub restream_url: Option<String>,
    pub jpeg_url: Option<String>,
    pub vod_url: Option<String>,
    pub bearer: Option<String>,
    pub kind: StreamKind,
}

/// Platform video backend. Desktop prefers source RTSP (ffmpeg today; bundle libmpv
/// next to the binary for continuous decode). Mobile uses go2rtc HLS/fMP4 / JPEG.
#[async_trait::async_trait]
pub trait PlayerEngine: Send + Sync {
    async fn still(&self, req: &PlayRequest) -> Result<Vec<u8>, PlayerError>;
}

pub struct FfmpegEngine {
    pub http: reqwest::Client,
}

#[async_trait::async_trait]
impl PlayerEngine for FfmpegEngine {
    async fn still(&self, req: &PlayRequest) -> Result<Vec<u8>, PlayerError> {
        grab_frame(&self.http, req).await
    }
}

pub struct RestreamEngine {
    pub http: reqwest::Client,
}

#[async_trait::async_trait]
impl PlayerEngine for RestreamEngine {
    async fn still(&self, req: &PlayRequest) -> Result<Vec<u8>, PlayerError> {
        let mut rest = req.clone();
        rest.kind = StreamKind::Restream;
        grab_frame(&self.http, &rest).await
    }
}

pub fn selected_url(req: &PlayRequest) -> Option<String> {
    match req.kind {
        StreamKind::SourceMain => req.rtsp_main.clone().or(req.rtsp_sub.clone()),
        StreamKind::SourceSub => req.rtsp_sub.clone().or(req.rtsp_main.clone()),
        StreamKind::Restream => req.restream_url.clone().or(req.jpeg_url.clone()),
        StreamKind::Vod => req.vod_url.clone().or(req.restream_url.clone()),
    }
}

/// Grab a still frame. Prefers JPEG restream (mobile-friendly), then ffmpeg RTSP.
pub async fn grab_frame(http: &reqwest::Client, req: &PlayRequest) -> Result<Vec<u8>, PlayerError> {
    if let Some(jpeg) = &req.jpeg_url {
        let mut builder = http.get(jpeg);
        if let Some(b) = &req.bearer {
            builder = builder.header("Authorization", format!("Bearer {b}"));
        }
        let bytes = builder.send().await?.bytes().await?;
        if !bytes.is_empty() {
            return Ok(bytes.to_vec());
        }
    }
    if let Some(vod) = &req.vod_url {
        return ffmpeg_frame(vod, req.bearer.as_deref()).await;
    }
    if let Some(url) = selected_url(req) {
        return ffmpeg_frame(&url, req.bearer.as_deref()).await;
    }
    Err(PlayerError::Decode("no stream url".into()))
}

async fn ffmpeg_frame(url: &str, bearer: Option<&str>) -> Result<Vec<u8>, PlayerError> {
    let mut args = vec![
        "-hide_banner".into(),
        "-loglevel".into(),
        "error".into(),
        "-tls_verify".into(),
        "0".into(),
        "-rtsp_transport".into(),
        "tcp".into(),
        "-i".into(),
        url.to_string(),
        "-frames:v".into(),
        "1".into(),
        "-f".into(),
        "image2pipe".into(),
        "-vcodec".into(),
        "mjpeg".into(),
        "pipe:1".into(),
    ];
    if url.starts_with("http") {
        args.retain(|a| a != "-rtsp_transport" && a != "tcp");
        if let Some(token) = bearer {
            args.insert(0, format!("Authorization: Bearer {token}"));
            args.insert(0, "-headers".into());
        }
    }
    let mut child = Command::new("ffmpeg")
        .args(&args)
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()?;
    let mut stdout = child.stdout.take().ok_or_else(|| PlayerError::Decode("no stdout".into()))?;
    let mut buf = Vec::new();
    stdout.read_to_end(&mut buf).await?;
    let _ = child.wait().await;
    if buf.is_empty() {
        return Err(PlayerError::Decode("empty ffmpeg frame".into()));
    }
    Ok(buf)
}

pub fn rgba_from_jpeg(jpeg: &[u8]) -> Result<(u32, u32, Vec<u8>), PlayerError> {
    let img = image::load_from_memory(jpeg).map_err(|e| PlayerError::Decode(e.to_string()))?;
    let rgba = img.to_rgba8();
    Ok((rgba.width(), rgba.height(), rgba.into_raw()))
}
