"""Prepare an archived Great Cat review directory locally (do not alter its source)."""
from pathlib import Path
import argparse, subprocess, zipfile
A=argparse.ArgumentParser()
A.add_argument("review", type=Path)
A.add_argument("--extract-frames",action="store_true")
A.add_argument("--compile-cpu",action="store_true")
args=A.parse_args()
r=args.review.resolve()
if not (r/"great_cat.py").is_file():raise SystemExit("Not a review folder")
(r/"renders").mkdir(exist_ok=True)
if args.extract_frames:
 for archive in sorted([*r.glob("native_frames_*.zip"), *r.glob("manifest_exact.zip")]):
  with zipfile.ZipFile(archive) as z:
   if not all((n.startswith("renders/") or n=="manifest.json") and ".." not in Path(n).parts for n in z.namelist()):raise ValueError("unexpected archive path")
   z.extractall(r)
if args.compile_cpu:
 subprocess.run(["gcc","-O3","-shared","-fPIC","reference/raymarch.c","-o","reference/raymarch.so","-lm"],cwd=r,check=True)
print("Prepared",r)
