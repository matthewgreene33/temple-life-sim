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
