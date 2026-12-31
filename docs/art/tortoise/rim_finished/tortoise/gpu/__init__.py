"""GPU version of core/raymarch.c tr() (tr.comp, a GLSL compute shader), run with wgpu.

    tr = gpu.renderer()   # None without wgpu or a real GPU (TEMPLE_GPU=any allows a software one)
    tr(...)               # the same ctypes arguments as the C tr, fills the same arrays
"""
import ctypes as ct, os, sys, time
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PS, OUT, SHELL = 36, 18, 3297
_state = {}


LABEL, SHADER, LIMITS = 'Tortoise GPU renderer', 'tr.comp', {'max_storage_buffers_per_shader_stage': 4}
CHUNK = 1 << 18      # most rays per dispatch: keeps buffers under WebGPU's 128 MB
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
            doubles = 'shader-f64' in ad.features     # merge.comp needs them; without, NumPy merges
            dev = ad.request_device_sync(required_limits=LIMITS, required_features=['shader-f64'] if doubles else [])
            code = open(os.path.join(HERE, SHADER)).read()
            mod = dev.create_shader_module(label=SHADER, code=code)
            pipe = dev.create_compute_pipeline(layout='auto', compute={'module': mod, 'entry_point': 'main'})
            _state.update(dev=dev, pipe=pipe, name='%s, %s' % (ad.info.get('device', '?'), ad.info.get('backend_type', '?')))
            _check_ball()
            _state['merge'] = _merger(dev) if doubles else None
            return dev
        except Exception as e:
            _state['dev'] = None
            print('%s: %s did not work (%s)' % (LABEL, ad.info.get('device', '?'), type(e).__name__), file=sys.stderr, flush=True)
    return None


def _merger(dev):
    """The pipeline that makes each pixel from its four rays on the card, or None."""
    if os.environ.get('TEMPLE_GPU_MERGE') == '0' or SHADER != 'tr.comp':
        return None
    try:
        code = open(os.path.join(HERE, 'merge.comp')).read()
        mod = dev.create_shader_module(label='%s merge compute' % LABEL, code=code)
        return dev.create_compute_pipeline(layout='auto', compute={'module': mod, 'entry_point': 'main'})
    except Exception as e:
        print('%s: merging stays on the processor (%s)' % (LABEL, type(e).__name__), file=sys.stderr, flush=True)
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
    ball = np.zeros((1, PS), np.float32)
    ball[0, 6] = ball[0, 7] = 5.0               # a capsule with both ends at the middle
    ball[0, 32] = 1
    params = np.array([1, 1, 16, 16, 0, 8, 8, 1, 1, 0, 0, 0, 1, 0, 0, 0, -1, 0, 0, 1, 0, 0], np.float32)
    _looks_like_a_ball(run(ball, np.zeros(SHELL, np.float32), params, 16 * 16 * 4, (0, 0, 16, 16)))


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


def by_group(pr, n):
    """The shader blends a group as one run of prims, so they are sent sorted by group, in their own
    order within each. Returns where each sent prim came from."""
    order = np.argsort(pr[:n, 33], kind='stable')
    pr[:n] = pr[order]
    return order


def reach(pr, n, shell, useshell, w, h, pivot, scale, right, up):
    """(x0, y0, width, height) of the pixels whose rays can touch anything, by the same bounds the
    shader culls with. Every other pixel is a miss, so it needn't be sent to the card."""
    r_, u_ = np.asarray(right, np.float64), np.asarray(up, np.float64)
    lo, hi = [np.inf, np.inf], [-np.inf, -np.inf]
    def add(points, radius):
        for q in points:
            at = q @ r_, q @ u_
            for k in (0, 1):
                lo[k], hi[k] = min(lo[k], np.min(at[k] - radius)), max(hi[k], np.max(at[k] + radius))
    if n:
        p = pr[:n].astype(np.float64)
        a, b, kind = p[:, 0:3], p[:, 3:6], p[:, 32].astype(int)
        radius = np.where(kind == 1, np.maximum(p[:, 6], p[:, 7]), b.max(1))
        radius = np.where(kind >= 2, np.linalg.norm(b, axis=1) + np.where(kind == 3, p[:, 6], 1.0), radius)
        add((a, np.where((kind == 1)[:, None], b, a)), radius + 1.2 + p[:, 8].max())
    if useshell:
        add((np.asarray(shell[9:12], np.float64),),
            max(shell[13], shell[14], shell[12]) * (1 + shell[21]) + shell[15] * .6 + 10 + shell[46] + shell[47])
    if not np.isfinite(lo[0]):
        return 0, 0, 0, 0
    x0 = max(0, int(np.floor(lo[0] * scale + pivot[0])) - 2)
    x1 = min(w, int(np.ceil(hi[0] * scale + pivot[0])) + 2)
    y0 = max(0, int(np.floor(pivot[1] - hi[1] * scale)) - 2)
    y1 = min(h, int(np.ceil(pivot[1] - lo[1] * scale)) + 2)
    return x0, y0, max(0, x1 - x0), max(0, y1 - y0)


def run(prims, shell, params, rays, box, merge=None):
    """18 floats a ray; or with merge, per pixel (9 doubles of sums, 10 floats of the nearest ray)."""
    import wgpu
    dev, pipe = _device(), _state['pipe']
    U = wgpu.BufferUsage
    bufs = [dev.create_buffer_with_data(data=a.tobytes(), usage=U.STORAGE) for a in (prims, shell)]
    size = max(1, min(rays, CHUNK))
    pbuf = dev.create_buffer(size=(params.size + 5) * 4, usage=U.STORAGE | U.COPY_DST)
    out = dev.create_buffer(size=size * OUT * 4, usage=U.STORAGE | U.COPY_SRC)
    rb = dev.create_buffer(size=out.size, usage=U.MAP_READ | U.COPY_DST)
    bg = dev.create_bind_group(layout=pipe.get_bind_group_layout(0), entries=[
        {'binding': i, 'resource': {'buffer': b, 'offset': 0, 'size': b.size}} for i, b in enumerate(bufs + [pbuf, out])])
    o = None if merge else np.empty((rays, OUT), np.float32)
    if merge:
        sums, picked = np.empty((rays // 4, 9), np.float64), np.empty((rays // 4, 10), np.float32)
        nbuf = dev.create_buffer(size=4, usage=U.STORAGE | U.COPY_DST)
        dbuf = dev.create_buffer(size=size // 4 * 72, usage=U.STORAGE | U.COPY_SRC)
        fbuf = dev.create_buffer(size=size // 4 * 40, usage=U.STORAGE | U.COPY_SRC)
        mrb = dev.create_buffer(size=size // 4 * 112, usage=U.MAP_READ | U.COPY_DST)
        mbg = dev.create_bind_group(layout=merge.get_bind_group_layout(0), entries=[
            {'binding': i, 'resource': {'buffer': b, 'offset': 0, 'size': b.size}} for i, b in enumerate([out, nbuf, dbuf, fbuf])])

    def one(first, count):
        dev.queue.write_buffer(pbuf, 0, np.concatenate([params, np.asarray([first, *box], np.float32)]).tobytes())
        enc = dev.create_command_encoder()
        cp = enc.begin_compute_pass(); cp.set_pipeline(pipe); cp.set_bind_group(0, bg); cp.dispatch_workgroups((count + 63) // 64); cp.end()
        if merge:
            n = count // 4
            dev.queue.write_buffer(nbuf, 0, np.uint32([n]).tobytes())
            cp = enc.begin_compute_pass(); cp.set_pipeline(merge); cp.set_bind_group(0, mbg); cp.dispatch_workgroups((n + 63) // 64); cp.end()
            enc.copy_buffer_to_buffer(dbuf, 0, mrb, 0, n * 72)
            enc.copy_buffer_to_buffer(fbuf, 0, mrb, n * 72, n * 40)
            dev.queue.submit([enc.finish()])
            mrb.map_sync(wgpu.MapMode.READ, 0, n * 112)
            data = mrb.read_mapped(0, n * 112)
            at = first // 4
            sums[at:at + n] = np.frombuffer(data, np.float64, n * 9).reshape(n, 9)
            picked[at:at + n] = np.frombuffer(data, np.float32, n * 10, n * 72).reshape(n, 10)
            mrb.unmap()
            return
        enc.copy_buffer_to_buffer(out, 0, rb, 0, count * OUT * 4)
        dev.queue.submit([enc.finish()])
        rb.map_sync(wgpu.MapMode.READ, 0, count * OUT * 4)
        o[first:first + count] = np.frombuffer(rb.read_mapped(0, count * OUT * 4), np.float32).reshape(count, OUT)
        rb.unmap()

    pieces(rays, one)
    for b in bufs + [pbuf, out, rb] + ([nbuf, dbuf, fbuf, mrb] if merge else []):
        b.destroy()
    return (sums, picked) if merge else o


def renderer(dtype, cpu=None):
    if _device() is None:
        return None
    addr = lambda p: ct.cast(p, ct.c_void_p).value
    def setup(A, n, ng, shell_ref, useshell, w, h, pvx, pvy, sc, r, u, f, L, aok):
        src = np.ctypeslib.as_array((ct.c_char * (dtype.itemsize * max(n, 1))).from_address(addr(A))).view(dtype)[:n]
        v3 = lambda p: np.ctypeslib.as_array((ct.c_double * 3).from_address(addr(p)))
        params = np.array([n, ng, w, h, useshell, pvx.value, pvy.value, sc.value, *v3(r), *v3(u), *v3(f), *v3(L), aok.value, 0], np.float32)
        pr, sh = pack_prims(src), pack_shell(shell_ref._obj)
        order = by_group(pr, n)
        box = reach(pr, n, sh, useshell, w, h, (pvx.value, pvy.value), sc.value, v3(r), v3(u))
        return pr, sh, params, box, order

    def tr(A, n, ng, shell_ref, useshell, w, h, pvx, pvy, sc, r, u, f, L, aok, hit, tt, li, nc, aoo, grp, ids, loc, scv):
        pr, sh, params, box, order = setup(A, n, ng, shell_ref, useshell, w, h, pvx, pvy, sc, r, u, f, L, aok)
        x0, y0, bw, bh = box
        rays = w * h * 4
        o = np.zeros((h, w, 4, OUT), np.float32)
        o[..., 1] = 800.0                       # a miss, as the marcher leaves it
        if bw and bh:
            o[y0:y0 + bh, x0:x0 + bw] = run(pr, sh, params, bw * bh * 4, box).reshape(bh, bw, 4, OUT)
        o = o.reshape(rays, OUT)
        i = o[:, 8].astype(np.int32)
        hit_prim = (o[:, 0] > 0) & (i >= 0)             # back to the caller's numbering
        o[hit_prim, 8] = order[i[hit_prim]]
        arr = lambda p, typ, k=1: np.ctypeslib.as_array((typ * (rays * k)).from_address(addr(p)))
        arr(hit, ct.c_uint8)[:] = o[:, 0].astype(np.uint8); arr(tt, ct.c_double)[:] = o[:, 1]; arr(li, ct.c_double)[:] = o[:, 2]
        arr(nc, ct.c_double, 3)[:] = o[:, 3:6].ravel(); arr(aoo, ct.c_double)[:] = o[:, 6]
        arr(grp, ct.c_int32)[:] = o[:, 7].astype(np.int32); arr(ids, ct.c_int32)[:] = o[:, 8].astype(np.int32)
        arr(loc, ct.c_double, 3)[:] = o[:, 9:12].ravel(); arr(scv, ct.c_double, 6)[:] = o[:, 12:18].ravel()
    def merged(*args):
        """What engine.capture makes of the rays, done on the card: per pixel (h, w), the sums and
        the nearest ray's values. None if this card or this picture can't, and tr() is used."""
        if _state.get('dev') is None or not _state.get('merge'):
            return None
        try:
            pr, sh, params, (x0, y0, bw, bh), order = setup(*args)
            w, h = args[5], args[6]
            sums, picked = np.zeros((h, w, 9)), np.zeros((h, w, 10), np.float32)
            sums[..., 1] = 1.0                      # outside the box: no ray hits
            if bw and bh:
                s, p = run(pr, sh, params, bw * bh * 4, (x0, y0, bw, bh), _state['merge'])
                sums[y0:y0 + bh, x0:x0 + bw] = s.reshape(bh, bw, 9)
                picked[y0:y0 + bh, x0:x0 + bw] = p.reshape(bh, bw, 10)
        except Exception as e:
            _state['merge'] = None
            print('%s: merging on the card failed (%s); NumPy merges from now on' % (LABEL, e), file=sys.stderr, flush=True)
            return None
        ids = picked[..., 1].astype(np.int32)
        own = (sums[..., 0] > 0) & (ids >= 0)       # back to the caller's numbering
        ids[own] = order[ids[own]]
        return sums, picked, ids

    march = safe(tr, cpu)
    march.merged = merged
    return march
