"""Reassemble and verify exact historical review archive (standard library only)."""
from pathlib import Path
import hashlib, json, tarfile
p = Path(__file__).resolve().parent
m = json.loads((p / "manifest.json").read_text())
out = p / m["archive"]
with out.open("wb") as f:
    for item in m["parts"]:
        b = (p / item["name"]).read_bytes()
        assert len(b) == item["bytes"], item["name"]
        assert hashlib.sha1(f"blob {len(b)}\0".encode() + b).hexdigest() == item["sha"], item["name"]
        f.write(b)
assert out.stat().st_size == m["bytes"]
assert hashlib.sha256(out.read_bytes()).hexdigest() == m["sha256"]
with tarfile.open(out, "r:xz") as t:
    print("Verified archive:", len(t.getmembers()), "entries")
print(out)
