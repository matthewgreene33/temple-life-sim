#!/usr/bin/env python3
"""Reassemble the four byte-exact preservation archives from their tracked parts.
Run from any working directory: python docs/art/mantis/restore_dec16_archives.py
No changes to the approved generator. Output goes to recovered-2026-12-16.
"""
import hashlib, json
from pathlib import Path
base = Path(__file__).resolve().parent
manifest = json.loads((base / "CHECKPOINT_2026-12-16.json").read_text())
out = base / "recovered-2026-12-16"
for item in manifest:
    p = base / item["path"]
    raw = b"".join(Path(str(p) + f".part{i:02d}").read_bytes() for i in range(1, item["parts"] + 1))
    if len(raw) != item["size"] or hashlib.sha256(raw).hexdigest() != item["sha256"]:
        raise RuntimeError(f"Archive integrity failed: {p}")
    dest = out / item["path"]
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(raw)
    print(f"Verified {dest}")
