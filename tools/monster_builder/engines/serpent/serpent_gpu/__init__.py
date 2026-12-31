"""GPU version of reference/raymarch.c fr() (raymarch.comp, a GLSL compute shader), run with wgpu.

Same algorithm as the C renderer, one GPU thread per sub-pixel ray, in 32-bit floats. Checked
against the C renderer on a GTX 1660 Ti and on lavapipe: 0 differing pixels in the painted frames.

    fr = gpu.renderer()   # None when there is no wgpu or no real GPU; callers keep the C one
    fr(...)               # the same arguments as the C fr (ctypes pointers), fills the same arrays

TEMPLE_GPU=0 turns it off; TEMPLE_GPU=any also accepts a software (CPU) adapter, for tests.
"""
import ctypes as ct, os, sys, time
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PS = 25           # floats per prim in the shader's buffer
OUT = 10          # floats per ray: hit t li nc3 nw3 id
_state = {}


LABEL, SHADER, LIMITS, CHUNK = 'GPU renderer', 'raymarch.comp', {}, 1 << 18
BACKENDS = ('Vulkan', 'D3D12', 'Metal', 'OpenGL')
SOFTWARE = ('llvmpipe', 'swiftshader', 'basic render', 'softpipe')     # the processor posing as a card


def adapters(wgpu):
    """Every graphics card and driver on this PC worth trying, best first: a separate card before
    one built into the processor, then by driver. TEMPLE_GPU_BACKEND=D3D12 (etc.) picks a driver."""
    software_too = os.environ.get('TEMPLE_GPU') == 'any'
    only = os.environ.get('TEMPLE_GPU_BACKEND', '').lower()
    out = []
    for a in wgpu.gpu.enumerate_adapters_sync():
        info = a.info
        soft = info.get('adapter_type') == 'CPU' or any(s in info.get('device', '').lower() for s in SOFTWARE)
        if (soft and not software_too) or (only and info.get('backend_type', '').lower() != only):
            continue
        back = info.get('backend_type')
        out.append(((3 if soft else {'DiscreteGPU': 0, 'IntegratedGPU': 1}.get(info.get('adapter_type'), 2),
                     BACKENDS.index(back) if back in BACKENDS else len(BACKENDS), len(out)), a))
    return [a for _, a in sorted(out, key=lambda x: x[0])]


def pieces(rays, one):
    """Calls one(first, count) until all the rays are done. The pieces grow on a fast card and
    shrink on a slow one: Windows resets a driver that is busy with one piece for two seconds."""
    first = 0
    while first < rays:
        size = _state.get('piece', 1 << 15)
        count = min(size, rays - first)
        start = time.perf_counter()
        one(first, count)
        took = time.perf_counter() - start
        if took < .1 and count == size:
            _state['piece'] = min(size * 2, CHUNK)
        elif took > .4:
            _state['piece'] = max(size // 2, 1 << 12)
        first += count


def _device():
    if 'dev' in _state:
        return _state['dev']
    _state['dev'] = None
    if os.environ.get('TEMPLE_GPU', '1') == '0':
        return None
    try:
        import wgpu
        found = adapters(wgpu)
    except Exception as e:          # no wgpu, or no driver at all: the C renderer carries on
        print('%s unavailable (%s); using the CPU' % (LABEL, type(e).__name__), file=sys.stderr, flush=True)
        return None
    for ad in found:
        # A card only counts if it builds the shader and then draws a ball correctly.
        try:
            dev = ad.request_device_sync(required_limits=LIMITS)
            code = open(os.path.join(HERE, SHADER)).read()
            mod = dev.create_shader_module(label=SHADER, code=code)
            pipe = dev.create_compute_pipeline(layout='auto', compute={'module': mod, 'entry_point': 'main'})
            _state.update(dev=dev, pipe=pipe, name='%s, %s' % (ad.info.get('device', '?'), ad.info.get('backend_type', '?')))
            _check_ball()
            return dev
        except Exception as e:
            _state['dev'] = None
            print('%s: %s did not work (%s)' % (LABEL, ad.info.get('device', '?'), type(e).__name__), file=sys.stderr, flush=True)
    return None


def name():
    return _state.get('name') if _device() else None


def safe(gpu, cpu):
    """gpu(), but if the card ever fails mid-picture, say so once and draw on the processor."""
    def march(*args):
        if _state.get('dev') is not None:
            try:
                return gpu(*args)
            except Exception as e:
                _state['dev'] = None
                print('%s failed (%s); using the CPU from now on' % (LABEL, e), file=sys.stderr, flush=True)
        return cpu(*args)
    return march if cpu else gpu


def _looks_like_a_ball(o):
    """16x16 pixels, 4 rays each, looking straight at a ball of radius 5, from 400 away."""
    share, near = o[:, 0].mean(), o[o[:, 0] > 0, 1].min() if (o[:, 0] > 0).any() else 0.0
    if not (abs(share - np.pi * 25 / 256) < .04 and abs(near - 395.0) < .5):
        raise RuntimeError('wrong picture')


def _check_ball():
    ball = np.zeros(1, [('kind', 'i4'), ('a', 'f8', 3), ('b', 'f8', 3), ('r1', 'f8'), ('r2', 'f8'), ('blend', 'f8'),
                        ('hasx', 'i4'), ('X', 'f8', 9), ('c', 'f8', 3), ('cut0', 'i4'), ('ncut', 'i4')])
    ball['b'] = 5.0
    _looks_like_a_ball(run(ball, 16, 16, (8.0, 8.0), 1.0, (1, 0, 0), (0, 1, 0), (0, 0, -1), (0, 0, 1)))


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
    params = np.array([n, w, h, pivot[0], pivot[1], scale, *right, *up, *fwd, *light, 0], np.float32)
    S = wgpu.BufferUsage
    size = min(rays, CHUNK)
    b0 = dev.create_buffer_with_data(data=pack(prims, len(prims)).tobytes(), usage=S.STORAGE)
    b1 = dev.create_buffer(size=params.size * 4, usage=S.STORAGE | S.COPY_DST)
    b2 = dev.create_buffer(size=size * OUT * 4, usage=S.STORAGE | S.COPY_SRC)
    rb = dev.create_buffer(size=size * OUT * 4, usage=S.MAP_READ | S.COPY_DST)
    bg = dev.create_bind_group(layout=pipe.get_bind_group_layout(0), entries=[
        {'binding': i, 'resource': {'buffer': b, 'offset': 0, 'size': b.size}} for i, b in enumerate((b0, b1, b2))])
    o = np.empty((rays, OUT), np.float32)

    def one(first, count):
        params[-1] = first
        dev.queue.write_buffer(b1, 0, params.tobytes())
        enc = dev.create_command_encoder()
        cp = enc.begin_compute_pass(); cp.set_pipeline(pipe); cp.set_bind_group(0, bg); cp.dispatch_workgroups((count + 63) // 64); cp.end()
        enc.copy_buffer_to_buffer(b2, 0, rb, 0, count * OUT * 4)
        dev.queue.submit([enc.finish()])
        rb.map_sync(wgpu.MapMode.READ, 0, count * OUT * 4)
        o[first:first + count] = np.frombuffer(rb.read_mapped(0, count * OUT * 4), np.float32).reshape(count, OUT)
        rb.unmap()

    pieces(rays, one)
    for b in (b0, b1, b2, rb):
        b.destroy()
    return o


def renderer(dtype, cpu=None):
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
    return safe(fr, cpu)
