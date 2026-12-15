"""Restore the final Mantis procedural checkpoint and verify the manifest."""
from pathlib import Path
import hashlib, io, zipfile, shutil

HERE=Path(__file__).resolve().parent
OUT=HERE/'restored_latest'
def read_parts(stem,count,sha):
    parts=[HERE/f'{stem}.part{i:02d}' for i in range(1,count+1)]
    data=b''.join(p.read_bytes() for p in parts)
    assert hashlib.sha256(data).hexdigest()==sha,stem
    z=zipfile.ZipFile(io.BytesIO(data))
    assert z.testzip() is None,stem
    return z

base=read_parts('mantis_complete_checkpoint.zip',19,'d5cbad00456cf4051ca253315200872148f7490e620eb6a6656ceac8d7b8c0a3')
delta=read_parts('mantis_final_delta.zip',4,'856650ebc9ad0aec412fd4daff3e0c33601934e1f57da7d62d3ea022377533fe')
latest={}
for n in base.namelist():
    if not n.endswith('/'):
        latest[n.removeprefix('docs/art/mantis/')]=base.read(n)
for n in delta.namelist():
    if not n.endswith('/'):latest[n]=delta.read(n)
for n,data in latest.items():
    path=OUT/(n if n.startswith(('celebration/','final_reviews/')) or n in ('MANTIS_HANDOFF_2026-12-15.md','SHA256SUMS.txt') else 'mantis_work/'+n)
    assert path.resolve().is_relative_to(OUT.resolve())
    path.parent.mkdir(parents=True,exist_ok=True)
    path.write_bytes(data)
for line in (OUT/'SHA256SUMS.txt').read_text().splitlines():
    if not line.strip():continue
    expected,name=line.split(maxsplit=1)
    name=name.strip().lstrip('*')
    assert hashlib.sha256((OUT/name).read_bytes()).hexdigest()==expected,name
print('Restored and verified',len(latest),'files in',OUT)
