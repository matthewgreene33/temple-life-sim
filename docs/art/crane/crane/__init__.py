"""Sacred Crane, on the Great Tortoise / Ape renderer. Imports the Ape and cat packages and changes nothing in them."""
import os, sys

_ART = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
for _p in ('ape', 'tiger'):
    _d = os.path.join(_ART, *_p.split('/'))
    if _d not in sys.path:
        sys.path.append(_d)
import ape  # noqa: E402,F401  (puts the Tortoise renderer on the path)
