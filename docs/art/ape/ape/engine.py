"""The Tortoise capture, pointed at the ape's copy of the marcher (which adds fur)."""
import ctypes as ct, hashlib, importlib.util, os, subprocess, sys, tempfile

from tortoise import engine as T
from tortoise.shell import CShell

_lib = None
_gpu = False                    # False: not looked for yet. None: no GPU. Otherwise the GPU tr().
GPU_PRIMS = 512                 # what the shader's per-ray mask holds


def gpu_tr():
    """The Tortoise engine's GPU marcher (tortoise/gpu), whose shader also has the fur pattern."""
    global _gpu
    if _gpu is False:
        _gpu = None
        try:
            path = os.path.join(os.path.dirname(os.path.abspath(T.__file__)), 'gpu', '__init__.py')
            spec = importlib.util.spec_from_file_location('tortoise_gpu_for_ape', path)
            mod = importlib.util.module_from_spec(spec)
            sys.modules[spec.name] = mod            # so the Builder's benchmark can time it
            spec.loader.exec_module(mod)
            _gpu = mod.renderer(T.DT)
        except Exception as e:
            print('Ape GPU renderer unavailable:', e, file=sys.stderr, flush=True)
    return _gpu


class _GpuLib:
    """The CPU library with its marcher swapped for the GPU one. A frame the GPU cannot take is
    marched on the CPU."""

    def __getattr__(self, k):
        return getattr(lib(), k)

    def merged(self, *args):
        """The rays made into pixels on the card, or None: then tr() and NumPy do it."""
        if _gpu and args[1] <= GPU_PRIMS:
            return getattr(_gpu, 'merged', lambda *a: None)(*args)
        return None

    def tr(self, *args):
        global _gpu
        if _gpu and args[1] <= GPU_PRIMS:
            try:
                return _gpu(*args)
            except Exception as e:
                print('Ape GPU renderer failed (%s); using the CPU' % e, file=sys.stderr, flush=True)
                _gpu = None
        return lib().tr(*args)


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
    saved, T._lib = T._lib, _GpuLib() if gpu_tr() else lib()
    try:
        return T.capture(dict(prims=prims, shell=CShell()), yaw, pivot=pivot, size=size, scale=scale, shell=False,
                         pitch=T.PITCH if pitch is None else pitch)
    finally:
        T._lib = saved
