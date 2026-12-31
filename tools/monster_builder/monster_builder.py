"""Temple Life Sim: Monster Builder.

A small local app: run it and your browser opens the builder. It renders monsters with the real
art generators (animals.py) and can send them to the game, which loads them as Great Beasts.

    python monster_builder.py            (or double-click "Monster Builder.bat" in the Windows build)
    python monster_builder.py --no-browser --port 8765

Nothing leaves your computer: the server only listens on 127.0.0.1.
"""
import argparse, base64, io, json, os, random, re, select, socket, sys, threading, time, traceback, uuid, webbrowser
from collections import OrderedDict
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)


def _install_prebuilt_engines():
    """The Windows build ships the generators' C renderers precompiled in dll/ (no compiler needed).
    The engines look for them in the temp folder under a name tied to their source, so copy them there."""
    import shutil, tempfile
    d = os.path.join(HERE, 'dll')
    if not sys.platform.startswith('win') or not os.path.isdir(d):
        return
    for f in os.listdir(d):
        dst = os.path.join(tempfile.gettempdir(), f)
        if not os.path.exists(dst) or os.path.getsize(dst) != os.path.getsize(os.path.join(d, f)):
            shutil.copyfile(os.path.join(d, f), dst)


_install_prebuilt_engines()
import animals as AN
import chimera as CH
import season_beasts as SB
import toy as TOY
import fastpool as POOL

LIBRARY = os.path.join(HERE, 'my_monsters')
GAME_NAME = 'Temple Life Sim'
_lock = threading.Lock()          # the generators are not thread-safe; one render at a time
_jobs = {}                        # job id -> {progress, done, error, path}


def game_user_dir():
    """Where Godot keeps the game's user:// folder on this computer."""
    if os.environ.get('TEMPLE_USER_DIR'):
        return os.environ['TEMPLE_USER_DIR']
    if sys.platform.startswith('win'):
        base = os.environ.get('APPDATA', os.path.expanduser('~'))
        return os.path.join(base, 'Godot', 'app_userdata', GAME_NAME)
    if sys.platform == 'darwin':
        return os.path.expanduser('~/Library/Application Support/Godot/app_userdata/' + GAME_NAME)
    return os.path.join(os.environ.get('XDG_DATA_HOME', os.path.expanduser('~/.local/share')), 'godot', 'app_userdata', GAME_NAME)


def game_data():
    p = os.path.join(HERE, 'game_data.json')
    return json.load(open(p)) if os.path.exists(p) else {}


def png_b64(rgba):
    buf = io.BytesIO()
    Image.fromarray(np.ascontiguousarray(rgba)).save(buf, 'PNG')
    return base64.b64encode(buf.getvalue()).decode()


def slug(name):
    s = re.sub(r'[^a-z0-9]+', '_', str(name).lower()).strip('_')
    return s[:40] or 'monster'


# ------------------------------------------------------------------ rendering

def trim(img):
    """The big cells are mostly air: cut a preview to the beast, keeping it centred and not blown up."""
    ys, xs = np.nonzero(img[..., 3])
    if not len(xs):
        return img
    h, w = img.shape[:2]
    half = max(120, int(max(w / 2 - xs.min(), xs.max() + 1 - w / 2)) + 4)
    y0, y1 = max(0, int(ys.min()) - 4), min(h, int(ys.max()) + 5)
    y0 = max(0, min(y0, y1 - 192))
    return img[y0:y1, max(0, w // 2 - half):w // 2 + half]


PITCH_RANGE = (0, 85)       # level with the ground up to nearly straight down


def camera_frames(m, yaw, pitch, anim='idle', still=False):
    """One animation from any angle, for the look-around view: (frames, (x, y), names, fps). The
    frames share one canvas whose top left is (x, y) from the beast's feet, so it doesn't jitter.
    Every beast goes through the chimera renderer, which takes a camera; a plain animal is a
    chimera of nothing but itself."""
    if not m.get('chimera'):
        if not AN.animals()[m['animal']].options().get('parts'):
            return None          # beta animals have no generated art
        m = {'chimera': {'body': m['animal'], 'head': m['animal']}, 'specs': {m['animal']: m.get('spec', {})}}
    yaw = (int(round(float(yaw))) + 180) % 360 - 180
    pitch = int(round(min(PITCH_RANGE[1], max(PITCH_RANGE[0], float(pitch)))))
    anims = CH._anims(CH._cfg(m)[0])
    anim = anim if anim in anims else 'idle'
    count, fps = anims[anim]
    if still:
        count = 1                # only the standing picture is wanted: don't draw the rest
    try:
        frames = CH._frames(m, [(anim, i, '@%d' % yaw, pitch) for i in range(count)])
    finally:
        for k in [k for k in CH._CACHE if '"@' in k]:       # there are too many angles to keep
            del CH._CACHE[k]
    boxes = []
    for rgba, _, (x, y) in frames:
        ys, xs = np.nonzero(rgba[..., 3])
        if len(xs):
            boxes.append((x + xs.min(), y + ys.min(), x + xs.max() + 1, y + ys.max() + 1))
    if not boxes:
        return None
    x0, y0 = min(b[0] for b in boxes), min(b[1] for b in boxes)
    size = (int(max(b[2] for b in boxes) - x0), int(max(b[3] for b in boxes) - y0))
    placed = [CH._place(f, size, (-x0, -y0))[0] for f in frames]
    return placed, (int(x0), int(y0)), [a for a, (n, _) in anims.items() if n > 1], fps      # one frame is no animation


def camera_view(m, yaw, pitch):
    """The standing picture alone."""
    got = camera_frames(m, yaw, pitch, still=True)
    return got[0][0] if got else None


# ------------------------------------------------------------------ finished pictures, kept

KEPT_BYTES = 200_000_000
_kept, _kept_size, _kept_guard = OrderedDict(), [0], threading.Lock()


def _picture_key(m, view):
    """Everything that changes the picture: the look, and where it is seen from. Not its name."""
    return json.dumps([m.get('animal'), m.get('chimera'), m.get('spec'), m.get('specs'), view], sort_keys=True)


def _recall(key):
    with _kept_guard:
        if key in _kept:
            _kept.move_to_end(key)
            return _kept[key][0]
    return None


def _keep(key, result):
    size = len(result.get('png') or '') + sum(len(f) for f in result.get('frames', []))
    with _kept_guard:
        if key not in _kept:
            _kept[key] = (result, size)
            _kept_size[0] += size
        while _kept_size[0] > KEPT_BYTES and len(_kept) > 1:
            _kept_size[0] -= _kept.popitem(last=False)[1][1]
    return result


def _still(m, facing):
    """One standing picture from one of the game's five angles, as the page wants it."""
    if m.get('chimera'):
        img = CH.render(m, facing)
    else:
        img = AN.animals()[m['animal']].render(m.get('spec', {}), facing)
    return _picture(m, img)


def _picture(m, img):
    if img is None:
        return {'png': None}
    if m.get('chimera') or m.get('animal') == 'crane':
        img = trim(img)
    return {'png': png_b64(img), 'w': int(img.shape[1]), 'h': int(img.shape[0])}


def _still_job(args):
    return _still(*args)


def views(m, gone=lambda: False):
    """All five standing pictures, drawn side by side."""
    out = {f: _recall(_picture_key(m, f)) for f in AN.FACINGS}
    todo = [f for f in AN.FACINGS if out[f] is None]
    if todo:
        with _lock:
            if gone():
                return {'views': {}}
            if m.get('animal') == 'serpent' and not m.get('chimera'):
                imgs = AN.animals()['serpent'].renders(m.get('spec', {}), todo)
                drawn = enumerate({'png': png_b64(i), 'w': int(i.shape[1]), 'h': int(i.shape[0])} for i in imgs)
            elif m.get('chimera'):
                # every view's parts are handed out together
                drawn = enumerate(_picture(m, img) for img in CH.render_views(m, todo))
            else:
                drawn = POOL.run(_still_job, [(m, f) for f in todo])
            for n, result in drawn:
                out[todo[n]] = _keep(_picture_key(m, todo[n]), result)
    return {'views': out}


def preview(req, gone=lambda: False):
    """gone() says the page has stopped waiting (reloaded or closed): renders queued for it are
    dropped, so they don't hold up the page that is there now."""
    m = req['monster']
    cam = req.get('camera')
    key = _picture_key(m, cam or req.get('facing', 'left'))
    kept = _recall(key)
    if kept:
        return kept
    if cam:
        with _lock:
            if gone():
                return {'png': None}
            got = camera_frames(m, cam.get('yaw', 0), cam.get('pitch', 24), cam.get('anim') or 'idle',
                                still=not cam.get('anim'))
        if got is None:
            return {'png': None}
        frames, (x, y), anims, fps = got
        return _keep(key, {'png': png_b64(frames[0]), 'frames': [png_b64(f) for f in frames], 'x': x, 'y': y,
                           'w': int(frames[0].shape[1]), 'h': int(frames[0].shape[0]), 'anims': anims, 'fps': fps})
    facing = req.get('facing', 'left')
    with _lock:
        if gone():
            return {'png': None}
        return _keep(key, _still(m, facing))


def build_sheet(m, progress):
    if m.get('chimera'):
        return CH.sheet(m, progress)
    a = AN.animals()[m['animal']]
    return a.sheet(m.get('spec', {}), progress), a.cell, a.pivot


def write_game_monster(m, job):
    """Render every frame and write monsters/<id>/ into the game's user folder:
    monster.json (what the game plays), sheet.png (rows: anim x facing, columns: frames), sheet.json."""
    mid = m.get('id') or slug(m.get('name', 'monster')) + '_' + uuid.uuid4().hex[:6]
    m['id'] = mid
    out = os.path.join(game_user_dir(), 'monsters', mid)
    prog = lambda f: job.__setitem__('progress', round(f, 3))
    with _lock:
        built = build_sheet(m, prog)
    sheet, cell, pivot = built
    os.makedirs(out, exist_ok=True)  # only once the render worked, so a failed send leaves nothing behind
    info = {'cell': list(cell), 'pivot': list(pivot), 'rows': [], 'cols': 0}
    if sheet is not None:
        rows = []
        for anim, by_facing in sheet['anims'].items():
            for fc in AN.FACINGS:
                frames = by_facing.get(fc) or by_facing.get('left')
                rows.append((anim, fc, frames))
        cols = max(len(r[2]) for r in rows)
        w, h = cell
        atlas = np.zeros((h * len(rows), w * cols, 4), np.uint8)
        for ri, (anim, fc, frames) in enumerate(rows):
            for ci, fr in enumerate(frames):
                fh, fw = fr.shape[:2]
                atlas[ri * h:ri * h + min(h, fh), ci * w:ci * w + min(w, fw)] = fr[:h, :w]
            info['rows'].append({'anim': anim, 'facing': fc, 'frames': len(frames), 'fps': float(sheet['fps'].get(anim, 6))})
        info['cols'] = cols
        Image.fromarray(atlas).save(os.path.join(out, 'sheet.png'))
        json.dump(info, open(os.path.join(out, 'sheet.json'), 'w'), indent=1)
    game = dict(m.get('game', {}))
    a = AN.animals().get(m.get('animal'))
    game['base'] = game.get('base') or (CH.game_base(m) if m.get('chimera') else (a.game_base if a else 'serpent'))
    game['name'] = m.get('name', '')
    game['seed'] = int(game.get('seed') or (abs(hash(mid)) % 2000000000 + 1))
    game['art'] = 'monsters/%s' % mid if sheet is not None else ''
    game['id'] = mid
    game['come'] = bool(m.get('come', True))
    json.dump({'game': game, 'builder': m}, open(os.path.join(out, 'monster.json'), 'w'), indent=1)
    if sheet is not None:
        try:      # the battle view's depth frames; without them the beast fights as a flat sprite
            import add_battle_depth
            add_battle_depth.add_depth(out)
        except Exception:
            traceback.print_exc()
    return out


def start_job(m):
    jid = uuid.uuid4().hex[:10]
    job = {'progress': 0.0, 'done': False, 'error': '', 'path': ''}
    _jobs[jid] = job

    def run():
        try:
            job['path'] = write_game_monster(m, job)
            save_library(m)
        except Exception as e:
            job['error'] = '%s: %s' % (type(e).__name__, e)
            traceback.print_exc()
        job['done'] = True
    threading.Thread(target=run, daemon=True).start()
    return {'job': jid}


# ------------------------------------------------------------------ library (the builder's own saves)

def library_path(mid, ext='json'):
    if not (isinstance(mid, str) and TOY.ID.fullmatch(mid)):
        raise ValueError('no such monster')
    return os.path.join(LIBRARY, mid + '.' + ext)


def save_library(m):
    os.makedirs(LIBRARY, exist_ok=True)
    if not m.get('id'):
        m['id'] = slug(m.get('name', 'monster')) + '_' + uuid.uuid4().hex[:6]
    with open(library_path(m['id']), 'w') as f:
        json.dump(m, f, indent=1)
    thumb = library_path(m['id'], 'png')
    if os.path.exists(thumb):          # the look may have changed: draw it again when asked
        os.remove(thumb)
    return {'id': m['id']}


def load_saved(mid):
    with open(library_path(mid)) as f:
        return json.load(f)


def favourite(mid, on):
    m = load_saved(mid)
    m['favourite'] = bool(on)
    with open(library_path(mid), 'w') as f:
        json.dump(m, f, indent=1)
    return {'ok': True}


def thumbnail(mid, gone=lambda: False):
    """The bestiary's picture of a saved monster, drawn once and kept beside it."""
    path = library_path(mid, 'png')
    if not os.path.exists(path):
        r = preview({'monster': load_saved(mid), 'facing': 'battle'}, gone)
        if not r['png']:
            return None
        with open(path, 'wb') as f:
            f.write(base64.b64decode(r['png']))
    with open(path, 'rb') as f:
        return f.read()


def list_library():
    out = []
    if os.path.isdir(LIBRARY):
        for f in sorted(os.listdir(LIBRARY)):
            if f.endswith('.json'):
                try:
                    out.append(json.load(open(os.path.join(LIBRARY, f))))
                except ValueError:
                    pass
    sent = set(os.listdir(os.path.join(game_user_dir(), 'monsters'))) if os.path.isdir(os.path.join(game_user_dir(), 'monsters')) else set()
    for m in out:
        m['in_game'] = m.get('id') in sent
    return out


def delete(mid, from_game):
    for ext in ('json', 'png'):
        p = library_path(mid, ext)
        if os.path.exists(p):
            os.remove(p)
    if from_game:
        d = os.path.join(game_user_dir(), 'monsters', mid)
        if os.path.isdir(d):
            for f in os.listdir(d):
                os.remove(os.path.join(d, f))
            os.rmdir(d)
    return {'ok': True}


def catalog():
    out = []
    for a in AN.animals().values():
        out.append({'id': a.id, 'name': a.name, 'status': a.status, 'options': a.options()})
    return {'animals': out, 'game': game_data(), 'chimera': CH.options(), 'game_dir': game_user_dir()}


def roll(kind, per_part, keep=None):
    """A random look. Engines with their own roller use it; the others are rolled from their lists,
    again if the engine refuses the combination (a face accessory on an old tortoise head, say).
    keep: locked genes, which every roll carries over unchanged."""
    animal, r = AN.animals()[kind], random.Random()
    keep = keep if isinstance(keep, dict) else {}
    for attempt in range(40):
        if hasattr(animal, 'random_spec'):
            spec = animal.random_spec(r)
        else:
            spec = SB.random_spec(r, animal.options(), per_part)
        spec.update(keep)
        try:
            if kind == 'tortoise':
                with _lock:
                    animal.model(spec)
            return spec
        except ValueError:
            if attempt == 39:
                raise ValueError('No roll fits the locked parts together. Unlock one and try again.')


def open_exports():
    folder = TOY.export_dir()
    os.makedirs(folder, exist_ok=True)
    if sys.platform.startswith('win'):
        os.startfile(folder)
    else:
        import subprocess
        subprocess.Popen(['open' if sys.platform == 'darwin' else 'xdg-open', folder])
    return {'ok': True}


# ------------------------------------------------------------------ HTTP

STATIC = {'/toy.js': 'text/javascript; charset=utf-8', '/person.png': 'image/png'}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def _send(self, code, body, ctype='application/json'):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        try:
            self.send_response(code)
            self.send_header('Content-Type', ctype)
            self.send_header('Content-Length', str(len(data)))
            self.send_header('Cache-Control', 'no-store')
            self.end_headers()
            self.wfile.write(data)
        except ConnectionError:         # the page was reloaded or closed: nobody is waiting
            self.close_connection = True

    def _gone(self):
        try:
            return bool(select.select([self.connection], [], [], 0)[0]) and not self.connection.recv(1, socket.MSG_PEEK)
        except OSError:
            return True

    def do_GET(self):
        try:
            if self.path in ('/', '/index.html'):
                return self._send(200, open(os.path.join(HERE, 'ui.html'), 'rb').read(), 'text/html; charset=utf-8')
            if self.path in STATIC:
                with open(os.path.join(HERE, self.path[1:]), 'rb') as f:
                    return self._send(200, f.read(), STATIC[self.path])
            if self.path.startswith('/api/thumb/'):
                png = thumbnail(self.path.split('/')[3].split('?')[0], self._gone)
                if png is None:
                    return self._send(404, {'error': 'no picture'})
                return self._send(200, png, 'image/png')
            if self.path == '/api/checklist':
                return self._send(200, TOY.checklist(list_library()))
            if self.path == '/api/catalog':
                return self._send(200, catalog())
            if self.path == '/api/library':
                return self._send(200, list_library())
            if self.path.startswith('/api/job/'):
                return self._send(200, _jobs.get(self.path.rsplit('/', 1)[1], {'error': 'no such job', 'done': True}))
            self._send(404, {'error': 'not found'})
        except Exception as e:
            traceback.print_exc()
            self._send(500, {'error': str(e)})

    def do_POST(self):
        try:
            n = int(self.headers.get('Content-Length', 0))
            if n > 64_000_000:
                return self._send(413, {'error': 'too big'})
            # only this app's own page may ask for things: not some other web page you have open
            origin = self.headers.get('Origin')
            if origin and origin != 'http://%s' % self.headers.get('Host'):
                return self._send(403, {'error': 'not allowed'})
            req = json.loads(self.rfile.read(n) or b'{}')
            if self.path == '/api/random':
                return self._send(200, {'spec': roll(req['animal'], bool(req.get('per_part')), req.get('keep'))})
            if self.path == '/api/breed':
                return self._send(200, {'litter': TOY.breed(req['a'], req['b'], req.get('count', 4))})
            if self.path == '/api/code':
                return self._send(200, {'code': TOY.encode(req['monster'])})
            if self.path == '/api/decode':
                return self._send(200, {'monster': TOY.decode(req['code'])})
            if self.path == '/api/export':
                return self._send(200, TOY.export(req))
            if self.path == '/api/open-exports':
                return self._send(200, open_exports())
            if self.path == '/api/favourite':
                return self._send(200, favourite(req['id'], req.get('on')))
            if self.path == '/api/preview':
                return self._send(200, preview(req, self._gone))
            if self.path == '/api/views':
                return self._send(200, views(req['monster'], self._gone))
            if self.path == '/api/save':
                return self._send(200, save_library(req['monster']))
            if self.path == '/api/send':
                return self._send(200, start_job(req['monster']))
            if self.path == '/api/delete':
                return self._send(200, delete(req['id'], bool(req.get('from_game'))))
            self._send(404, {'error': 'not found'})
        except ValueError as e:       # something wrong with what was asked for: say so plainly
            self._send(400, {'error': str(e)})
        except Exception as e:
            traceback.print_exc()
            self._send(500, {'error': '%s: %s' % (type(e).__name__, e)})


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--port', type=int, default=8765)
    ap.add_argument('--no-browser', action='store_true')
    a = ap.parse_args()
    print('Loading the art generators...')
    AN.animals()
    card = AN.gpu_name()
    print('Drawing beasts on the graphics card: %s' % card if card else 'No usable graphics card: drawing beasts on the processor.')
    srv = None
    for port in range(a.port, a.port + 20):
        try:
            srv = ThreadingHTTPServer(('127.0.0.1', port), Handler)
            break
        except OSError:
            continue
    POOL.warm()
    url = 'http://127.0.0.1:%d/' % srv.server_address[1]
    print('Monster Builder is running at', url)
    print('Monsters sent to the game go to', os.path.join(game_user_dir(), 'monsters'))
    print('Close this window to stop it.')
    if not a.no_browser:
        threading.Timer(0.6, lambda: webbrowser.open(url)).start()
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == '__main__':
    main()

