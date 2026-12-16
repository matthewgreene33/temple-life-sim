from pathlib import Path
import hashlib

root = Path(__file__).resolve().parent
name = "Great_Tortoise_Material_System.zip"
data = b"".join((root / f"{name}.part{i:02}").read_bytes() for i in range(10))
assert len(data) == 1285855, "Archive size mismatch"
assert hashlib.sha256(data).hexdigest() == "c3f44484100ea855b0ec8328a4e1a87280dfe5c0bdc88144c4bb14f68200b4c7", "Archive SHA-256 mismatch"
(root / name).write_bytes(data)
print(f"Verified and reconstructed {name}")
