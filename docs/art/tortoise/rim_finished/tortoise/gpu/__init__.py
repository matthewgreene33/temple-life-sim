"""GPU version of core/raymarch.c tr() (tr.comp, a GLSL compute shader), run with wgpu.

    tr = gpu.renderer()   # None without wgpu or a real GPU (TEMPLE_GPU=any allows a software one)
    tr(...)               # the same ctypes arguments as the C tr, fills the same arrays
"""
import ctypes as ct, os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PS, OUT, SHELL = 36, 18, 3297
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
        dev = ad.request_device_sync(required_limits={'max_storage_buffers_per_shader_stage': 4})
        mod = dev.create_shader_module(label='tortoise tr comp', code=open(os.path.join(HERE, 'tr.comp')).read())
        _state.update(dev=dev, pipe=dev.create_compute_pipeline(layout='auto', compute={'module': mod, 'entry_point': 'main'}),
                      name=info.get('device', '?'))
    except Exception as e:
        print('Tortoise GPU renderer unavailable (%s); using the CPU' % type(e).__name__, file=sys.stderr, flush=True)
        _state['dev'] = None
    return _state['dev']


def _flat(obj, out):
    """A ctypes struct/array as floats, in field order (ints as floats)."""
    if isinstance(obj, ct.Structure):
        for name, _ in obj._fields_:
            _flat(getattr(obj, name), out)
    elif isinstance(obj, ct.Array):
        for v in obj:
            _flat(v, out)
    else:
        out.append(float(obj))
    return out


def pack_shell(S):
    a = np.asarray(_flat(S, []), np.float32)
    assert a.size == SHELL, a.size
    return a


def pack_prims(src):
    n = len(src)
    pr = np.zeros((max(n, 1), PS), np.float32)
    if n:
        pr[:n, 0:3] = src['a']; pr[:n, 3:6] = src['b']; pr[:n, 6] = src['r1']; pr[:n, 7] = src['r2']; pr[:n, 8] = src['blend']
        pr[:n, 9:18] = src['E']; pr[:n, 18:27] = src['R']; pr[:n, 27:30] = src['o']; pr[:n, 30] = src['pamp']; pr[:n, 31] = src['psize']
        pr[:n, 32] = src['kind']; pr[:n, 33] = src['grp']; pr[:n, 34] = src['pat']
    return pr


CHUNK = 1 << 18      # rays per dispatch: keeps buffers under WebGPU's 128 MB and dispatches short


def run(prims, shell, params, rays):
    import wgpu
    dev, pipe = _device(), _state['pipe']
    U = wgpu.BufferUsage
    bufs = [dev.create_buffer_with_data(data=a.tobytes(), usage=U.STORAGE) for a in (prims, shell)]
    size = min(rays, CHUNK)
    pbuf = dev.create_buffer(size=(params.size + 1) * 4, usage=U.STORAGE | U.COPY_DST)
    out = dev.create_buffer(size=size * OUT * 4, usage=U.STORAGE | U.COPY_SRC)
    rb = dev.create_buffer(size=out.size, usage=U.MAP_READ | U.COPY_DST)
    bg = dev.create_bind_group(layout=pipe.get_bind_group_layout(0), entries=[
        {'binding': i, 'resource': {'buffer': b, 'offset': 0, 'size': b.size}} for i, b in enumerate(bufs + [pbuf, out])])
    o = np.empty((rays, OUT), np.float32)
    for first in range(0, rays, size):
        count = min(size, rays - first)
        dev.queue.write_buffer(pbuf, 0, np.append(params, np.float32(first)).tobytes())
        enc = dev.create_command_encoder()
        cp = enc.begin_compute_pass(); cp.set_pipeline(pipe); cp.set_bind_group(0, bg); cp.dispatch_workgroups((count + 63) // 64); cp.end()
        enc.copy_buffer_to_buffer(out, 0, rb, 0, count * OUT * 4)
        dev.queue.submit([enc.finish()])
        rb.map_sync(wgpu.MapMode.READ, 0, count * OUT * 4)
        o[first:first + count] = np.frombuffer(rb.read_mapped(0, count * OUT * 4), np.float32).reshape(count, OUT)
        rb.unmap()
    for b in bufs + [pbuf, out, rb]:
        b.destroy()
    return o


def renderer(dtype):
    if _device() is None:
        return None
    addr = lambda p: ct.cast(p, ct.c_void_p).value
    def tr(A, n, ng, shell_ref, useshell, w, h, pvx, pvy, sc, r, u, f, L, aok, hit, tt, li, nc, aoo, grp, ids, loc, scv):
        src = np.ctypeslib.as_array((ct.c_char * (dtype.itemsize * max(n, 1))).from_address(addr(A))).view(dtype)[:n]
        v3 = lambda p: np.ctypeslib.as_array((ct.c_double * 3).from_address(addr(p)))
        params = np.array([n, ng, w, h, useshell, pvx.value, pvy.value, sc.value, *v3(r), *v3(u), *v3(f), *v3(L), aok.value, 0], np.float32)
        rays = w * h * 4
        o = run(pack_prims(src), pack_shell(shell_ref._obj), params, rays)
        arr = lambda p, typ, k=1: np.ctypeslib.as_array((typ * (rays * k)).from_address(addr(p)))
        arr(hit, ct.c_uint8)[:] = o[:, 0].astype(np.uint8); arr(tt, ct.c_double)[:] = o[:, 1]; arr(li, ct.c_double)[:] = o[:, 2]
        arr(nc, ct.c_double, 3)[:] = o[:, 3:6].ravel(); arr(aoo, ct.c_double)[:] = o[:, 6]
        arr(grp, ct.c_int32)[:] = o[:, 7].astype(np.int32); arr(ids, ct.c_int32)[:] = o[:, 8].astype(np.int32)
        arr(loc, ct.c_double, 3)[:] = o[:, 9:12].ravel(); arr(scv, ct.c_double, 6)[:] = o[:, 12:18].ravel()
    return tr
