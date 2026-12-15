# Complete Mantis art checkpoint

This archive contains all 355 files in the local art workspace at the December 15, 2026 checkpoint, including review boards, original references, source, fitted data and approvals. The source also lives directly in docs/art/mantis/source at commit beaf6b5242a7dd0f1bdb18c603665c63e41d69db.

The archive is split into 19 contiguous binary parts for transport. Concatenate part01 through part19 in order to recover the ZIP. Expected size: 8,533,709 bytes. SHA-256: d5cbad00456cf4051ca253315200872148f7490e620eb6a6656ceac8d7b8c0a3.

Python restore (run in this checkpoints directory):

```python
from pathlib import Path
import hashlib, zipfile
parts = sorted(Path('.').glob('mantis_complete_checkpoint.zip.part*'))
assert len(parts) == 19
b = b''.join(p.read_bytes() for p in parts)
assert hashlib.sha256(b).hexdigest() == 'd5cbad00456cf4051ca253315200872148f7490e620eb6a6656ceac8d7b8c0a3'
Path('mantis_complete_checkpoint.zip').write_bytes(b)
with zipfile.ZipFile('mantis_complete_checkpoint.zip') as z:
    assert z.testzip() is None
    z.extractall('restored_checkpoint')
```

Art-only checkpoint. No gameplay modifications or new runtime integration. Latest accepted scythes: Sawtooth, Long Sickle, Heavy Cleaver. Other review candidates are preserved without implying approval.

## Final session checkpoint — 2026-12-15 (supersedes earlier review status)

The four binary parts `mantis_final_delta.zip.part01` through `part04` contain the 39 new or changed files since the full 355-file checkpoint. Together, the two archives reproduce the latest procedural workspace, including final antenna geometry, Twin Blade changes, review renders, fitted data, celebration renders, the final handoff, and the SHA-256 manifest. No diffusion output is included. Read [the latest handoff](../MANTIS_HANDOFF_2026-12-15.md) before proceeding.

The delta archive is 777,447 bytes; SHA-256 `856650ebc9ad0aec412fd4daff3e0c33601934e1f57da7d62d3ea022377533fe`. The original full archive is unchanged. Run `python restore_latest.py` from this directory to reconstruct and verify all files. The restored layout is that of the final portable checkpoint, with source in `mantis_work/source/`.
