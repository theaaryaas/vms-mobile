import base64
import pathlib
import re

src = pathlib.Path(
    r"C:\Users\namde\.cursor\projects\d-work-vms-native-client\agent-transcripts"
    r"\4ed68df9-6900-4b07-aade-ab8d76dc46d1\compaction\segment_002.md"
)
text = src.read_text(encoding="utf-8", errors="ignore")
match = re.search(r"data:image/png;base64,([A-Za-z0-9+/=\s]+?)\"", text)
if not match:
    raise SystemExit("logo not found")
raw = re.sub(r"\s+", "", match.group(1))
out = pathlib.Path(__file__).resolve().parents[1] / "assets" / "brand" / "bitvivid_logo.png"
out.parent.mkdir(parents=True, exist_ok=True)
out.write_bytes(base64.b64decode(raw))
print(f"wrote {out} ({out.stat().st_size} bytes)")
