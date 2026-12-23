"""The Tortoise capture, pointed at the ape's copy of the marcher (which adds fur)."""
import ctypes as ct, hashlib, os, subprocess, tempfile

from tortoise import engine as T
from tortoise.shell import CShell

_lib = None


def lib():
    global _lib
    if _lib is None:
        src = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'core', 'raymarch.c')
        tag = hashlib.sha1(open(src, 'rb').read()).hexdigest()[:12]
        so = os.path.join(tempfile.gettempdir(), f'ape_raymarch_{tag}.so')
        if not os.path.exists(so):
            tmp = f'{so}.{os.getpid()}'
            subprocess.run(['gcc', '-O3', '-fno-math-errno', '-ffp-contract=off', '-shared', '-fPIC', '-fopenmp', src, '-o', tmp, '-lm'], check=True)
            os.replace(tmp, so)
        _lib = ct.CDLL(so)
    return _lib


def capture(prims, yaw, size, pivot, scale, pitch=None):
    saved, T._lib = T._lib, lib()
    try:
        return T.capture(dict(prims=prims, shell=CShell()), yaw, pivot=pivot, size=size, scale=scale, shell=False,
                         pitch=T.PITCH if pitch is None else pitch)
    finally:
        T._lib = saved
