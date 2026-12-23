"""GPU version of reference/raymarch.c fr() (raymarch.comp, a GLSL compute shader), run with wgpu.

Same algorithm as the C renderer, one GPU thread per sub-pixel ray, in 32-bit floats. Checked
against the C renderer on a GTX 1660 Ti and on lavapipe: 0 differing pixels in the painted frames.

    fr = gpu.renderer()   # None when there is no wgpu or no real GPU; callers keep the C one
    fr(...)               # the same arguments as the C fr (ctypes pointers), fills the same arrays

TEMPLE_GPU=0 turns it off; TEMPLE_GPU=any also accepts a software (CPU) adapter, for tests.
"""
import ctypes as ct, os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PS = 25           # floats per prim in the shader's buffer
OUT = 10          # floats per ray: hit t li nc3 nw3 id
_state = {}


def _device():
    if 'dev' in _state:
        return _state['dev']
    _state['dev'] = None
    if os.environ.get('TEMPLE_GPU', '1') == '0':
        return None
    try:
        import wgpu
        ad = wgpu.gpu.request_adapter_sync(power_preference='high-performance')
        info = ad.info if ad else {}
        if not ad or (info.get('adapter_type', '').lower() == 'cpu' and os.environ.get('TEMPLE_GPU') != 'any'):
            return None
        dev = ad.request_device_sync()
        src = open(os.path.join(HERE, 'raymarch.comp')).read()
        mod = dev.create_shader_module(label='raymarch comp', code=src)
        pipe = dev.create_compute_pipeline(layout='auto', compute={'module': mod, 'entry_point': 'main'})
        _state.update(dev=dev, pipe=pipe, name=info.get('device', '?'))
    except Exception as e:   # no wgpu, no adapter, driver trouble: the C renderer carries on
        print('GPU renderer unavailable (%s); using the CPU' % type(e).__name__, file=sys.stderr, flush=True)
        _state['dev'] = None
    return _state['dev']


def name():
    return _state.get('name') if _device() else None


def pack(src, n):
    """The C Prim array (foundations.DT) as the shader's float buffer."""
    pr = np.zeros((max(n, 1), PS), np.float32)
    pr[:n, 0] = src['kind']; pr[:n, 1:4] = src['a']; pr[:n, 4:7] = src['b']; pr[:n, 7] = src['r1']; pr[:n, 8] = src['r2']
    pr[:n, 9] = src['blend']; pr[:n, 10] = src['hasx']; pr[:n, 11:20] = src['X']; pr[:n, 20:23] = src['c']
    pr[:n, 23] = src['cut0']; pr[:n, 24] = src['ncut']
    return pr


def run(prims, w, h, pivot, scale, right, up, fwd, light, n_main=None):
    """March one frame. Returns per-ray (hit, t, li, ncam, nw, ids) like the C fr fills them."""
    import wgpu
    dev, pipe = _device(), _state['pipe']
    n = int(n_main) if n_main is not None else len(prims); rays = w * h * 4
    params = np.array([n, w, h, pivot[0], pivot[1], scale, *right, *up, *fwd, *light], np.float32)
    S = wgpu.BufferUsage
    b0 = dev.create_buffer_with_data(data=pack(prims, len(prims)).tobytes(), usage=S.STORAGE)
    b1 = dev.create_buffer_with_data(data=params.tobytes(), usage=S.STORAGE)
    b2 = dev.create_buffer(size=rays * OUT * 4, usage=S.STORAGE | S.COPY_SRC)
    rb = dev.create_buffer(size=rays * OUT * 4, usage=S.MAP_READ | S.COPY_DST)
    bg = dev.create_bind_group(layout=pipe.get_bind_group_layout(0), entries=[
        {'binding': i, 'resource': {'buffer': b, 'offset': 0, 'size': b.size}} for i, b in enumerate((b0, b1, b2))])
    enc = dev.create_command_encoder()
    cp = enc.begin_compute_pass(); cp.set_pipeline(pipe); cp.set_bind_group(0, bg); cp.dispatch_workgroups((rays + 63) // 64); cp.end()
    enc.copy_buffer_to_buffer(b2, 0, rb, 0, rb.size)
    dev.queue.submit([enc.finish()])
    rb.map_sync(wgpu.MapMode.READ)
    o = np.frombuffer(rb.read_mapped(), np.float32).reshape(rays, OUT).copy()
    rb.unmap()
    for b in (b0, b1, b2, rb):
        b.destroy()
    return o


def renderer(dtype):
    """A drop-in for the C fr (same ctypes arguments), or None without a usable GPU."""
    if _device() is None:
        return None
    addr = lambda p: ct.cast(p, ct.c_void_p).value
    def fr(A, n, w, h, pvx, pvy, sc, r, u, f, L, hit, t, li, nc, nw, ids):
        view = lambda k: np.ctypeslib.as_array((ct.c_char * (dtype.itemsize * k)).from_address(addr(A))).view(dtype)
        src = view(n)
        # Cut prims (Mantis) are stored after the n main prims; carry them along.
        end = int((src['cut0'] + src['ncut'])[src['ncut'] > 0].max()) if n and (src['ncut'] > 0).any() else n
        if end > n:
            src = view(end)
        v3 = lambda p: np.ctypeslib.as_array((ct.c_double * 3).from_address(addr(p)))
        o = run(src, w, h, (pvx.value, pvy.value), sc.value, v3(r), v3(u), v3(f), v3(L), n)
        N = w * h * 4
        arr = lambda p, typ, k=1: np.ctypeslib.as_array((typ * (N * k)).from_address(addr(p)))
        arr(hit, ct.c_uint8)[:] = o[:, 0].astype(np.uint8); arr(t, ct.c_double)[:] = o[:, 1]; arr(li, ct.c_double)[:] = o[:, 2]
        arr(nc, ct.c_double, 3)[:] = o[:, 3:6].ravel(); arr(nw, ct.c_double, 3)[:] = o[:, 6:9].ravel()
        arr(ids, ct.c_int32)[:] = o[:, 9].astype(np.int32)
    return fr

