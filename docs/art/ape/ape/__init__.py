"""Great Ape: modular base. Uses the Mantis engine and material library unmodified."""
import os, sys

_MANTIS = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'mantis', 'restored'))
if _MANTIS not in sys.path:
    sys.path.insert(0, _MANTIS)
import mantis  # noqa: E402,F401  (puts its core/ and legacy/ folders on the path)
