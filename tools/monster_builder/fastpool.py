"""One set of render processes that stays running, so pictures and animation frames are drawn side
by side. Starting processes (and setting the graphics card up in each) for every picture would cost
more than it saves, so they are started once, when the Builder opens."""
import multiprocessing as mp
import os, sys, threading
from concurrent.futures import ProcessPoolExecutor, as_completed
from concurrent.futures.process import BrokenProcessPool

import animals as AN

MOST = 4            # each holds the engines in memory and its own hold on the graphics card
inside = False      # true in a render process, which must not start more of its own
_pool, _guard = None, threading.Lock()


def size():
    """How many to run: MB_WORKERS if set, else one per core but one, and with a graphics card
    at most MOST."""
    try:
        return max(1, int(os.environ['MB_WORKERS']))
    except (KeyError, ValueError):
        n = max(1, (os.cpu_count() or 1) - 1)
        return min(MOST, n) if AN.gpu_name() is not None else n


def _init():
    global inside
    inside = True
    AN._quiet_worker()
    AN.animals()


def _get():
    global _pool
    with _guard:
        if _pool is None:
            _pool = ProcessPoolExecutor(max_workers=size(), mp_context=mp.get_context('spawn'), initializer=_init)
        return _pool


def _drop():
    global _pool
    with _guard:
        if _pool is not None:
            _pool.shutdown(wait=False, cancel_futures=True)
        _pool = None


def helps():
    """Side by side pays when the graphics card does the marching, leaving Python's painting to
    share out. On the processor the marcher already uses every core, and more processes only get
    in each other's way (measured: five views got slower)."""
    return size() > 1 and AN.gpu_name() is not None


def _ready():
    return True


def warm():
    """Start the processes before they are first wanted."""
    if helps():
        for _ in range(size()):
            _get().submit(_ready)


def run(fn, jobs, side_by_side=None):
    """Yields (index, fn(jobs[index])) as each is done. If a render process dies (a graphics driver
    reset, say), what is left is drawn here instead, one at a time."""
    left = set(range(len(jobs)))
    if side_by_side is None:
        side_by_side = helps()
    if len(jobs) > 1 and side_by_side and size() > 1 and not inside:
        try:
            pool = _get()
            futures = {pool.submit(fn, jobs[i]): i for i in left}
            for f in as_completed(futures):
                result = f.result()
                left.discard(futures[f])
                yield futures[f], result
        except BrokenProcessPool:
            print('A render process stopped; carrying on without it.', file=sys.stderr, flush=True)
            _drop()
    for i in sorted(left):
        yield i, fn(jobs[i])
