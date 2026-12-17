"""Recover the exact accepted user archive without overwriting older files."""
from pathlib import Path
import hashlib
import zipfile

here = Path(__file__).resolve().parent
parts = [here / f"Mantis_Restored_Checkpoint.zip.part{i:02d}" for i in range(1, 14)]
dest = here / "recovered"
dest.mkdir(exist_ok=False)
zip_path = dest / "Mantis_Restored_Checkpoint.zip"
with zip_path.open("xb") as out:
    for part in parts:
        out.write(part.read_bytes())
expected = "e6d36eade8b9d2b82ce4bf7e05265eaa69469d4d9b11476d0dcfbbfc92fbfef1"
assert zip_path.stat().st_size == 25491171
assert hashlib.sha256(zip_path.read_bytes()).hexdigest() == expected, "Archive hash mismatch"
with zipfile.ZipFile(zip_path) as z:
    assert z.testzip() is None
    assert sum(not i.is_dir() for i in z.infolist()) == 1563
    for member in z.infolist():
        target = (dest / member.filename).resolve()
        assert target.is_relative_to(dest.resolve()), "Unsafe archive path"
    z.extractall(dest)
print("Verified and recovered:", dest / "mantis_restored")
